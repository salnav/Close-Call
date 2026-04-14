//
//  Packetizing.swift
//  Close Call
//
//  Created by Salman Navroz on 11/29/25.
//

import AVKit

protocol Packetizing {
    func packetize(
        _ data: Data,
        timestamp: CMTime,
        payloadType: RTPPayloadType,
        orientation: UIDeviceOrientation?
    ) async -> [Data]
}
