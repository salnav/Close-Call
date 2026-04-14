//
//  EstablishedConnection.swift
//  Close Call
//
//  Created by Salman Navroz on 4/9/26.
//

import Network

struct EstablishedConnection: Equatable {
    let connection: UDPConnection
    let mode: StreamingMode
    let encryptionSession: EncryptionSession

    static func == (lhs: EstablishedConnection, rhs: EstablishedConnection) -> Bool {
        return lhs.connection.id == rhs.connection.id && lhs.mode == rhs.mode
    }
}
