//
//  WiFiAware.swift
//  Close Call
//
//  Created by Salman Navroz on 11/3/25.
//

import WiFiAware

private let simulationServiceName = "_vid-call._udp"

extension WAPublishableService {
    public static var closeCallService: WAPublishableService {
        guard let service = allServices[simulationServiceName] else {
            fatalError("WiFi Aware service '\(simulationServiceName)' not found. ")
        }
        return service
    }
}

extension WASubscribableService {
    public static var closeCallService: WASubscribableService {
        guard let service = allServices[simulationServiceName] else {
            fatalError("WiFi Aware service '\(simulationServiceName)' not found.")
        }
        return service
    }
}

extension WAPairedDevice {
    var presentableName: String {
        name ?? pairingInfo?.pairingName ?? pairingInfo?.modelName ?? "Unknown"
    }
}
