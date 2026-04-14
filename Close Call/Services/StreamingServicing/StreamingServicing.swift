//
//  StreamingServicing.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import WiFiAware

protocol StreamingServicing: AnyObject {
    var delegate: StreamingServiceDelegate? { get set }

    func setupStreamingSession(mode: StreamingMode) async throws
    func startStreaming(to peer: WAPairedDevice, mode: StreamingMode) async throws
    func handleIncomingConnection(_ connection: EstablishedConnection) async throws
    func stopStreaming() async
    func toggleLocalAudio(to muted: Bool) throws
    func toggleLocalVideo(to off: Bool) throws
    func toggleVideoAction() throws
}
