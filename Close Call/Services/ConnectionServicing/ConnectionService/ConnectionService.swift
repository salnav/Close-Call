//
//  ConnectionService.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import WiFiAware
import AVKit
import OSLog

class ConnectionService {
    // MARK: - Errors

    private enum ConnectionError: Error {
        case invalidMessageLength
        case noActiveConnection
    }

    // MARK: - State

    private enum ConnectionState: CustomStringConvertible {
        case disconnected
        case streaming(UDPConnection, RTPPacketizer, RTPDepacketizer, EncryptionSession)

        var connection: UDPConnection? {
            if case .streaming(let conn, _, _, _) = self { return conn }
            return nil
        }

        var description: String {
            switch self {
            case .disconnected:
                return "Disconnected"
            case .streaming:
                return "Streaming"
            }
        }
    }

    // MARK: - Properties
    private var lastPacketTime: ContinuousClock.Instant?

    private var receiveTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?

    private var state: ConnectionState = .disconnected

    weak var delegate: ConnectionServiceDelegate?
}

// MARK: - Public API

extension ConnectionService: ConnectionServicing {
    func startStreaming(on connection: UDPConnection, encryptionSession: EncryptionSession) {
        let packetizer = RTPPacketizer()
        let depacketizer = RTPDepacketizer()
        depacketizer.delegate = self
        state = .streaming(connection, packetizer, depacketizer, encryptionSession)
        observeConnectionFailure(connection)
        startReceiving()
    }

    func disconnect() {
        stopReceiving()
        stopHeartbeat()
        stopWatchdog()
        state = .disconnected
    }

    func sendVideo(_ data: Data, timestamp: CMTime, orientation: UIDeviceOrientation) async throws {
        guard case let .streaming(connection, packetizer, _, encryptionSession) = state else {
            throw ConnectionError.noActiveConnection
        }

        let packets = await packetizer.packetize(
            data,
            timestamp: timestamp,
            payloadType: .video,
            orientation: orientation
        )
        for packetData in packets {
            do {
                let encryptedPacketData = try encryptionSession.encrypt(packetData)
                let rtpPacket = RTPPacket(data: encryptedPacketData)
                try await connection.send(rtpPacket)
            } catch {
                Logger.network.error("Failed to send RTP Video packet: \(error)")
            }
        }
    }

    func sendAudio(_ data: AudioData) async throws {
        guard case let .streaming(connection, packetizer, _, encryptionSession) = state else {
            throw ConnectionError.noActiveConnection
        }

        let packets = await packetizer.packetize(data.data, timestamp: data.timestamp, payloadType: .audio)
        for packetData in packets {
            do {
                let encryptedPacketData = try encryptionSession.encrypt(packetData)
                let rtpPacket = RTPPacket(data: encryptedPacketData)
                try await connection.send(rtpPacket)
            } catch {
                Logger.network.error("Failed to send RTP Audio packet: \(error)")
            }
        }
    }

    func startHeartbeat() {
        heartbeatTask = Task {
            while !Task.isCancelled {
                await sendHeartbeat()
                try? await Task.sleep(for: .seconds(Constants.Timing.heartbeatRedundancyDelay))
                await sendHeartbeat()
                try? await Task.sleep(for: .seconds(Constants.Timing.heartbeatInterval))
            }
        }
    }

    func stopHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
    }
}

// MARK: - Connection State

extension ConnectionService {
    private func observeConnectionFailure(_ connection: UDPConnection) {
        connection.onStateUpdate { [weak self] _, state in
            switch state {
            case .failed, .cancelled:
                Logger.network.warning("Connection ended")
                Task { await self?.delegate?.connectionDidTimeout() }
            default:
                break
            }
        }
    }
}

// MARK: - Receiving

extension ConnectionService {
    private func startReceiving() {
        guard let connection = state.connection else {
            Logger.network.error("Cannot start receiving: no connection in state")
            return
        }
        receiveTask = Task.detached {
            await self.receiveLoop(for: connection)
        }
    }

    private func receiveLoop(for connection: UDPConnection) async {
        while true {
            do {
                guard case let .streaming(_, _, depacketizer, encryptionSession) = self.state else {
                    break
                }
                let (packet, _) = try await connection.receive()
                logPacketReceived()
                let decryptedPacketData = try encryptionSession.decrypt(packet.data)
                depacketizer.depacketize(decryptedPacketData)
            } catch ConnectionError.invalidMessageLength {
                Logger.network.warning("Skipping corrupted packet, continuing to receive...")
                continue
            } catch {
                Logger.network.error("Receive failed: \(error)")
                continue
            }
        }
    }

    private func stopReceiving() {
        receiveTask?.cancel()
        receiveTask = nil
        stopDepacketizer()
    }

    private func stopDepacketizer() {
        guard case let .streaming(_, _, depacketizer, _) = state else { return }
        depacketizer.stopDepacketizing()
    }
}

// MARK: - Heartbeat/Watchdog

extension ConnectionService {
    private func sendHeartbeat() async {
        guard case let .streaming(connection, _, _, encryptionSession) = state else { return }

        let heartbeat = Heartbeat(senderTime: Date().timeIntervalSince1970)
        let rtpHeader = RTPHeader(payloadType: .heartbeat)

        var packetData = rtpHeader.encode()
        packetData.append(heartbeat.encode())

        do {
            let encryptedPacketData = try encryptionSession.encrypt(packetData)
            let rtpPacket = RTPPacket(data: encryptedPacketData)
            try await connection.send(rtpPacket)
        } catch {
            Logger.network.error("Failed to send heartbeat: \(error)")
        }
    }

    func startWatchdog() {
        watchdogTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Constants.Timing.watchdogCheckInterval))
                if let lastPacketTime, .now - lastPacketTime > .seconds(Constants.Timing.connectionTimeout) {
                    Logger.network.warning("Call timeout - no packets for 5 seconds")
                    await delegate?.connectionDidTimeout()
                    break
                }
            }
        }
    }

    func logPacketReceived() {
        lastPacketTime = .now
        guard watchdogTask == nil else { return }
        startWatchdog()
    }

    private func stopWatchdog() {
        watchdogTask?.cancel()
        watchdogTask = nil
    }
}

// MARK: - DepacketizingDelegate

extension ConnectionService: DepacketizingDelegate {
    func didDepacketizeVideo(videoData: VideoData) async {
        await delegate?.didReceiveVideoData(videoData: videoData)
    }

    func didDepacketizeAudio(audioData: AudioData) async {
        await delegate?.didReceiveAudioData(audioData: audioData)
    }

    func didReceiveHeartbeat(_ heartbeat: Heartbeat) async {
        await delegate?.didReceiveHeartbeat(heartbeat)
    }
}
