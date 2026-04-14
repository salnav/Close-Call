//
//  ConnectionServicing.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import WiFiAware
import AVKit

protocol ConnectionServicing: AnyObject {
    var delegate: ConnectionServiceDelegate? { get set }

    func startStreaming(on connection: UDPConnection, encryptionSession: EncryptionSession)
    func disconnect()
    func sendVideo(_ data: Data, timestamp: CMTime, orientation: UIDeviceOrientation) async throws
    func sendAudio(_ audioData: AudioData) async throws
    func startHeartbeat()
    func stopHeartbeat()
}
