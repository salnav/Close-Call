//
//  HandshakeServicing.swift
//  Close Call
//
//  Created by Salman Navroz on 1/30/26.
//

import WiFiAware

protocol HandshakeServicing {
    func initiateHandshake(with peer: WAPairedDevice, mode: StreamingMode) async throws -> EstablishedConnection
    func awaitHandshake(on connection: UDPConnection) async throws -> EstablishedConnection
}
