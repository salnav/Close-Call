//
//  VideoEncoding.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVFoundation

protocol VideoEncoding: Actor {
    func setup() throws
    func encode(_ videoFrame: VideoFrame) async -> (nalUnits: [Data], timestamp: CMTime)?
    func stop()
}
