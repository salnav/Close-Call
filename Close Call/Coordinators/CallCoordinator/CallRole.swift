//
//  CallRole.swift
//  Close Call
//
//  Created by Salman Navroz on 1/26/26.
//

import WiFiAware

enum CallRole: Equatable {
    case caller(peerDevice: WAPairedDevice, peerName: String, mode: StreamingMode)
    case receiver(EstablishedConnection)

    var isCaller: Bool {
        if case .caller = self { return true }
        return false
    }

    var mode: StreamingMode {
        switch self {
        case .caller(_, _, let mode):
            return mode
        case .receiver(let connection):
            return connection.mode
        }
    }
}
