//
//  Decoding.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVKit

protocol Decoding: AnyObject {
    func setup(mode: StreamingMode) async throws
    var decodedVideoStream: AsyncStream<(VideoFrame)> { get }
    func decodeVideo(_ videoData: VideoData) async
    func decodeAudio(_ audioData: AudioData) async -> AudioFrame?
    func stop()
}
