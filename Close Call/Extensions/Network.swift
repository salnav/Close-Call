//
//  Network.swift
//  Close Call
//
//  Created by Salman Navroz on 4/5/26.
//

import Network
import WiFiAware

extension UDPConnection.State: @retroactive CustomStringConvertible {
    public var description: String {
        switch self {
        case .cancelled:
            return "cancelled"
        case .failed:
            return "failed"
        case .ready:
            return "ready"
        case .preparing:
            return "preparing"
        case .setup:
            return "setup"
        case .waiting:
            return "waiting"
        @unknown default:
            return "unknown"
        }
    }
}

extension NetworkListener.State: @retroactive CustomStringConvertible
    where ApplicationProtocol: NetworkProtocolOptions {
    public var description: String {
        switch self {
        case .ready:
            return "ready"
        case .failed(let error):
            if let wifiAwareError = error.wifiAware {
                if case .publisherTimeout(let details) = wifiAwareError {
                    return "failed error: \(wifiAwareError) (publisher timeout: \(details))"
                }
                return "failed error: \(wifiAwareError)"
            }
            return "failed error: \(error)"
        case .setup:
            return "setup"
        case .cancelled:
            return "cancelled"
        case .waiting(let error):
            return "waiting error: \(error)"
        @unknown default:
            return "Unknown"
        }
    }
}
