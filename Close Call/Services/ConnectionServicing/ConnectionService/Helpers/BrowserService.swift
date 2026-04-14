//
//  BrowserService.swift
//  Close Call
//
//  Created by Salman Navroz on 11/3/25.
//

import WiFiAware
import Network

class BrowserService {
    @concurrent func browse(for peer: WAPairedDevice) async throws -> WASubscriberBrowser.Endpoint {
        let browser = createNetworkBrowser(for: peer)
        let endpoint = try await runBrowser(browser)
        return endpoint
    }

    private func runBrowser(
        _ browser: NetworkBrowser<WASubscriberBrowser>
    ) async throws -> WASubscriberBrowser.Endpoint {
        try await browser.run { waEndpoints in
            guard let firstEndpoint = waEndpoints.first else { return .continue }
            return .finish(firstEndpoint)
        }
    }

    private func createNetworkBrowser(for peer: WAPairedDevice) -> NetworkBrowser<WASubscriberBrowser> {
        NetworkBrowser(
            for: createBrowserProvider(for: peer)
        )
    }

    private func createBrowserProvider(for peer: WAPairedDevice) -> WASubscriberBrowser {
        let peer = CollectionOfOne(peer)
        let device = WASubscriberBrowser.Devices.selected(peer)
        return .wifiAware(
            .connecting(
                to: device,
                from: .closeCallService
            )
        )
    }
}
