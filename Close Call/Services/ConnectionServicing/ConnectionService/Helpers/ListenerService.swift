//
//  ListenerService.swift
//  Close Call
//
//  Created by Salman Navroz on 11/3/25.
//

import WiFiAware
import Network
import OSLog

typealias ConnectionStream = AsyncStream<UDPConnection>

class ListenerService {
    func startListening() -> ConnectionStream {
        let (stream, continuation) = AsyncStream<UDPConnection>.makeStream()
        do {
            let listener = try createNetworkListener()
            runListener(listener: listener, with: continuation)
        } catch let error as NWError {
            continuation.finish()
            Logger.network.error("Listener failed with error: \(error.wifiAware)")
        } catch {
            continuation.finish()
            Logger.network.error("Listener failed with error: \(error)")
        }
        return stream
    }

    private func runListener(
        listener: NetworkListener<Coder<RTPPacket, RTPPacket, RTPCoder>>,
        with continuation: ConnectionStream.Continuation
    ) {
        Task {
            do {
                try await listener.run {
                    let connectionReport = try await $0.establishmentReport()
                    Logger.network.info("New connection report: \(connectionReport.debugDescription) ")
                    continuation.yield($0)
                }
                continuation.finish()
            } catch {
                Logger.network.error("Error in listener.run: \(error)")
                continuation.finish()
            }
        }
    }

    private func createNetworkListener() throws -> NetworkListener<Coder<RTPPacket, RTPPacket, RTPCoder>> {
        try NetworkListener(
            for: createListenerProvider(),
            using: createParameters()
        )
        .newConnectionLimit(NWListener.InfiniteConnectionLimit)
        .onStateUpdate { _, state in
            Logger.network.info("Listener state changed to: \(state)")
        }
    }

    private func createListenerProvider() -> ListenerProvider {
        .wifiAware(
            .connecting(
                to: .closeCallService,
                from: .allPairedDevices
            )
        )
    }

    private func createParameters() -> NWParametersBuilder<Coder<RTPPacket, RTPPacket, RTPCoder>> {
        .parameters {
            Coder(receiving: RTPPacket.self, sending: RTPPacket.self, using: RTPCoder()) {
                UDP()
            }
        }
        .localEndpointReuseAllowed(true)
        .wifiAware { $0.performanceMode = .realtime }
        .serviceClass(.interactiveVideo)
    }
}
