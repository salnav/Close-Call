//
//  HandshakeService.swift
//  Close Call
//
//  Created by Salman Navroz on 1/30/26.
//

import WiFiAware
import Network
import OSLog

class HandshakeService {
    // MARK: - Errors

    private enum HandshakeError: Error {
        case notReady
        case noAcknowledgmentReceived
        case noReadySignalReceived
    }

    // MARK: - Role

    private enum Role {
        case browser
        case listener
    }

    // MARK: - State

    private enum HandshakeState: CustomStringConvertible {
        case idle
        case connecting(UDPConnection, CheckedContinuation<Void, Error>)
        case connected(UDPConnection)
        case waitingForReadySignal(UDPConnection, CheckedContinuation<Void, Error>)
        case waitingForAcknowledgment(UDPConnection, CheckedContinuation<StreamingMode, Error>)

        var description: String {
            switch self {
            case .idle:
                return "idle"
            case .connecting:
                return "connecting"
            case .connected:
                return "connected"
            case .waitingForReadySignal:
                return "waitingForReadySignal"
            case .waitingForAcknowledgment:
                return "waitingForAcknowledgment"
            }
        }
    }

    // MARK: - Properties

    private var state: HandshakeState = .idle
    private var role: Role = .listener
    private var taskPool = TaskPool<Void, Never>()
    private var mode: StreamingMode?
    private let encryptionSession = EncryptionSession()

    private let readyString = "READY_TO_STREAM"
    private static let probePacket: RTPPacket = {
        let header = RTPHeader(payloadType: .probe)
        var data = header.encode()
        data.append(0xCC)
        return RTPPacket(data: data)
    }()
}

// MARK: - Public API

extension HandshakeService: HandshakeServicing {
    func initiateHandshake(with peer: WAPairedDevice, mode: StreamingMode) async throws -> EstablishedConnection {
        try await withTaskCancellationHandler {
            self.mode = mode
            let browser = BrowserService()
            let endpoint = try await browser.browse(for: peer)
            role = .browser
            let connection = try await startConnection(with: endpoint)
            try await performCallerHandshake(on: connection)
            return EstablishedConnection(
                connection: connection,
                mode: mode,
                encryptionSession: encryptionSession
            )
        } onCancel: {
            cleanup()
        }
    }

    func awaitHandshake(on connection: UDPConnection) async throws -> EstablishedConnection {
        try await withTaskCancellationHandler {
            defer { cleanup() }
            role = .listener
            try await setupConnection(connection)
            let resolvedMode = try await performReceiverHandshake(on: connection)
            return EstablishedConnection(
                connection: connection,
                mode: resolvedMode,
                encryptionSession: encryptionSession
            )
        } onCancel: {
            cleanup()
        }
    }
}

// MARK: - Connection Setup

extension HandshakeService {
    private func startConnection(with endpoint: WASubscriberBrowser.Endpoint) async throws -> UDPConnection {
        let parameters: NWParametersBuilder<Coder<RTPPacket, RTPPacket, RTPCoder>> =
            .parameters {
                Coder(receiving: RTPPacket.self, sending: RTPPacket.self, using: RTPCoder()) {
                    UDP()
                }
            }
            .wifiAware { $0.performanceMode = .realtime }
            .serviceClass(.interactiveVideo)

        let connection = NetworkConnection(to: endpoint, using: parameters)
        try await setupConnection(connection)
        return connection
    }

    private func setupConnection(_ connection: UDPConnection) async throws {
        try await withCheckedThrowingContinuation { continuation in
            state = .connecting(connection, continuation)
            guard connection.state != .ready else {
                state = .connected(connection)
                continuation.resume()
                return
            }
            connection.onStateUpdate { [weak self] _, state in
                guard let self else { return }
                switch state {
                case .ready:
                    guard case .connecting = self.state else { return }
                    self.state = .connected(connection)
                    continuation.resume()
                case .failed, .cancelled:
                    Logger.network.error("Connection cancelled or failed")
                    cleanup()
                default:
                    break
                }
            }

            let activationTask = Task { await activateConnection(connection)
                if role == .browser {
                    startProbing(on: connection)
                }
            }
            taskPool.add(activationTask)
        }
        self.state = .connected(connection)
        if role == .browser {
            startProbing(on: connection)
        }
        startReceiving(on: connection)
    }

    private func activateConnection(_ connection: UDPConnection) async {
        for _ in 0..<5 {
            do {
                let report = try await connection.establishmentReport()
                Logger.network.info("Browser: Establishment report: \(report.debugDescription)")
            } catch {
                Logger.network.error("Failed to activate connection: \(error)")
            }
        }
    }

    private func startProbing(on connection: UDPConnection) {
        let probeTask = Task {
            let transferReport = try? await connection.dataTransferReport()
            Logger.network.info("Data transfer report: \(transferReport.debugDescription)")
            for _ in 0..<75 {
                switch state {
                case .connecting, .waitingForReadySignal:
                    await sendProbe(on: connection)
                    try? await Task.sleep(for: .milliseconds(200))
                default:
                    break
                }
            }
        }
        taskPool.add(probeTask)
    }

    private func sendProbe(on connection: UDPConnection) async {
        do {
            try await connection.send(Self.probePacket)
        } catch {
            Logger.network.error("Failed to send probe packet: \(error)")
        }
    }
}

// MARK: - Performing Handshake

extension HandshakeService {
    private func performCallerHandshake(on connection: UDPConnection) async throws {
        try await withCheckedThrowingContinuation { continuation in
            state = .waitingForReadySignal(connection, continuation)
        }
    }

    private func performReceiverHandshake(on connection: UDPConnection) async throws -> StreamingMode {
        var handshakeData = Data(readyString.utf8)
        handshakeData.append(encryptionSession.publicKeyData)
        await sendHandshakeData(handshakeData, on: connection)
        return try await withCheckedThrowingContinuation { continuation in
            state = .waitingForAcknowledgment(connection, continuation)
        }
    }

    private func startReceiving(on connection: UDPConnection) {
        let receiveTask = Task {
            while !Task.isCancelled {
                do {
                    let (packet, _) = try await connection.receive()
                    await processHandshakeMessage(packet.data, on: connection)
                } catch {
                    Logger.network.error("Handshake receive error: \(error)")
                }
            }
        }
        taskPool.add(receiveTask)
    }

    private func processHandshakeMessage(_ data: Data, on connection: UDPConnection) async {
        switch state {
        case .waitingForReadySignal(_, let continuation):
            await handleReadySignal(data: data, on: connection, continuation: continuation)
        case .waitingForAcknowledgment(_, let continuation):
            handleModeAcknowledgment(data: data, continuation: continuation)
        default:
            break
        }
    }

    private func handleReadySignal(
        data: Data,
        on connection: UDPConnection,
        continuation: CheckedContinuation<Void, Error>
    ) async {
        guard RTPHeader.decode(from: data)?.payloadType == .handshake else { return }
        let payload = data.subdata(in: RTPHeader.payloadOffset..<data.count)

        let readyBytes = Data(readyString.utf8)
        guard payload.count > readyBytes.count, payload.prefix(readyBytes.count) == readyBytes else { return }

        let peerKey = payload.suffix(from: readyBytes.count)
        do {
            try encryptionSession.deriveKey(from: peerKey)
        } catch {
            Logger.network.error("Failed to derive key from peer: \(error)")
            state = .idle
            cleanup()
            continuation.resume(throwing: error)
            return
        }

        if let mode {
            var handshakeData = Data([mode.rawValue])
            handshakeData.append(encryptionSession.publicKeyData)
            await sendHandshakeData(handshakeData, on: connection)
        }
        state = .idle
        cleanup()
        continuation.resume()
    }

    private func handleModeAcknowledgment(
        data: Data,
        continuation: CheckedContinuation<StreamingMode, Error>
    ) {
        guard RTPHeader.decode(from: data)?.payloadType == .handshake else { return }
        let payload = data.subdata(in: RTPHeader.payloadOffset..<data.count)
        guard let modeByte = payload.first, let mode = StreamingMode(rawValue: modeByte) else { return }

        let peerKey = payload.suffix(from: 1)
        do {
            try encryptionSession.deriveKey(from: peerKey)
        } catch {
            Logger.network.error("Failed to derive key from peer: \(error)")
            state = .idle
            cleanup()
            continuation.resume(throwing: error)
            return
        }

        state = .idle
        cleanup()
        continuation.resume(returning: mode)
    }

    private func cleanup() {
        taskPool.cancelAll()
        resumeContinuations()
    }

    private func resumeContinuations() {
        let stateToCheck = self.state
        self.state = .idle

        switch stateToCheck {
        case .connecting(_, let continuation):
            continuation.resume(throwing: HandshakeError.notReady)
        case .waitingForReadySignal(_, let continuation):
            continuation.resume(throwing: HandshakeError.noReadySignalReceived)
        case .waitingForAcknowledgment(_, let continuation):
            continuation.resume(throwing: HandshakeError.noAcknowledgmentReceived)
        default:
            break
        }
    }
}

// MARK: - Send

extension HandshakeService {
    private func sendHandshakeData(_ data: Data, on connection: UDPConnection) async {
        let header = RTPHeader(payloadType: .handshake)
        var packetData = header.encode()
        packetData.append(data)
        try? await connection.send(RTPPacket(data: packetData))
    }
}
