//
//  Encoding.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVFoundation

protocol Encoding: AnyObject {
    func setup(mode: StreamingMode) async throws
    func encodeVideo(_ videoFrame: VideoFrame) async -> (nalUnits: [Data], timestamp: CMTime)?
    func encodeAudio(_ audioFrame: AudioFrame) async -> AudioData?
    func stop() async
}
