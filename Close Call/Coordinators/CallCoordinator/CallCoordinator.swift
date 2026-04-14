//
//  CallCoordinator.swift
//  Close Call
//
//  Created by Salman Navroz on 1/24/26.
//

import WiFiAware
import Network
import OSLog
import CallKit

@Observable
class CallCoordinator: NSObject {
    // MARK: - Dependencies

    @MainActor private let connectionsManager = ConnectionsManager()
    private let listener = ListenerService()
    private let callController = CXCallController()
    private let callProvider: CXProvider

    // MARK: - State

    @MainActor private(set) var callState: CallState = .idle

    // MARK: - Init

    @MainActor
    override init() {
        callProvider = Self.makeCallProvider()
        super.init()
        callProvider.setDelegate(self, queue: .main)
        connectionsManager.setDelegate(self)
        startListening()
    }

    private static func makeCallProvider() -> CXProvider {
        let config = CXProviderConfiguration()
        config.supportsVideo = true
        config.supportedHandleTypes = [.generic]
        return CXProvider(configuration: config)
    }

    // MARK: - Public API

    func startListening() {
        Task(priority: .background) {
            while true {
                Logger.general.info("Rebooting listener")
                let connectionStream = listener.startListening()
                for await connection in connectionStream {
                    do {
                        let handshakeService: HandshakeServicing = HandshakeService()
                        let call = try await handshakeService.awaitHandshake(on: connection)
                        try await showIncomingCallNotification(for: call)
                    } catch {
                        Logger.network.error("Failed to process incoming connection: \(error)")
                    }
                }
                try? await Task.sleep(for: .seconds(2.5))
            }
        }
    }

    @MainActor
    func startOutgoingCall(to peer: WAPairedDevice, peerName: String, mode: StreamingMode) {
        let role = CallRole.caller(peerDevice: peer, peerName: peerName, mode: mode)
        let callID = UUID()
        callState = .started(role, callID: callID)
        reportOutgoingCall(
            peer: peer,
            peerName: peerName,
            callID: callID,
            mode: mode
        )
    }

    @MainActor
    func acceptIncomingCall(with callID: UUID) {
        guard let call = connectionsManager.removeConnection(with: callID) else { return }
        let role = CallRole.receiver(call)
        ContactDataManager.shared.markCallConnected(callID: callID)
        callState = .started(role, callID: callID)
    }

    @MainActor
    func markOutgoingCallConnected() {
        guard case let .started(role, callID) = callState,
              case .caller = role else { return }
        callProvider.reportOutgoingCall(with: callID, connectedAt: Date())
        ContactDataManager.shared.markCallConnected(callID: callID)
    }

    @MainActor
    func setCallIdle() {
        guard case .started(_, let callID) = callState else {
            return
        }
        ContactDataManager.shared.endCallRecord(callID: callID)
        callState = .idle
        callProvider.reportCall(with: callID, endedAt: Date(), reason: .remoteEnded)
    }
}

// MARK: - CallKit

extension CallCoordinator {
    private func showIncomingCallNotification(for call: EstablishedConnection) async throws {
        let (callerName, callerID) = await extractCallerInfo(from: call.connection)
        let connectionID = await connectionsManager.add(call)

        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: callerName)
        update.localizedCallerName = callerName
        update.hasVideo = (call.mode == .video)

        try await callProvider.reportNewIncomingCall(with: connectionID, update: update)

        if let callerID {
            await saveCallRecord(callId: connectionID, deviceId: callerID, isOutgoing: false)
        }
    }

    @MainActor
    private func reportOutgoingCall(
        peer: WAPairedDevice,
        peerName: String,
        callID: UUID,
        mode: StreamingMode
    ) {
        saveCallRecord(callId: callID, deviceId: peer.id, isOutgoing: true)

        let cxHandle = CXHandle(type: .generic, value: peerName)
        let startAction = CXStartCallAction(call: callID, handle: cxHandle)
        startAction.isVideo = (mode == .video)

        let transaction = CXTransaction(action: startAction)

        Task {
            do {
                try await callController.request(transaction)
            } catch {
                Logger.general.error("Unable to show callkit ui for call: \(error)")
            }
        }
    }

    private func extractCallerInfo(from connection: UDPConnection) async -> (String, UInt64?) {
        var wifiAwareDevice: WAEndpoint?
        var pollCount = 0
        while wifiAwareDevice == nil, pollCount < Constants.Timing.wifiAwarePollLimit {
            try? await Task.sleep(for: .seconds(Constants.Timing.wifiAwarePollInterval))
            wifiAwareDevice = try? await connection.currentPath?.wifiAware?.endpoint
            pollCount += 1
        }
        let deviceId = wifiAwareDevice?.device.id
        var name: String

        if let deviceId, let customName = await fetchCallerName(for: deviceId) {
            name = customName
        } else if let deviceName = wifiAwareDevice?.device.presentableName {
            name = deviceName
        } else {
            name = "Unknown"
        }
        return (name, deviceId)
    }

    @MainActor
    private func fetchCallerName(for id: UInt64) async -> String? {
        ContactDataManager.shared.getContactData(for: id)?.customName
    }

    @MainActor
    private func saveCallRecord(callId: UUID, deviceId: UInt64, isOutgoing: Bool) {
        ContactDataManager.shared.saveCallRecord(
            callID: callId,
            deviceId: deviceId,
            isOutgoing: isOutgoing
        )
    }
}

// MARK: - CXProviderDelegate

extension CallCoordinator: CXProviderDelegate {
    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        MainActor.assumeIsolated {
            setCallIdle()
            action.fulfill()
            acceptIncomingCall(with: action.callUUID)
        }
    }

    func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        MainActor.assumeIsolated {
            guard case let .started(_, callID) = callState else {
                action.fail()
                return
            }
            action.fulfill()
            provider.reportOutgoingCall(
                with: callID,
                startedConnectingAt: Date()
            )
        }
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        MainActor.assumeIsolated {
            let connectionID = action.callUUID
            connectionsManager.removeConnection(with: connectionID)
            setCallIdle()
            action.fulfill()
        }
    }

    // Required by CXProviderDelegate (unused)
    func providerDidReset(_ provider: CXProvider) {}
}

// MARK: - ConnectionsManagerDelegate

extension CallCoordinator: ConnectionsManagerDelegate {
    func connectionDidFail(id: UUID) {
        callProvider.reportCall(with: id, endedAt: Date(), reason: .failed)
    }
}
