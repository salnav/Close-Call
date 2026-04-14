//
//  MediaDecoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVKit
import OSLog

class MediaDecoder {
    private let videoDecoder: VideoDecoding
    private let audioDecoder: AudioDecoding

    private(set) var decodedVideoStream: AsyncStream<(VideoFrame)>
    private let videoContinuation: AsyncStream<(VideoFrame)>.Continuation

    init(videoDecoder: VideoDecoding, audioDecoder: AudioDecoding) {
        (self.decodedVideoStream, self.videoContinuation) = AsyncStream.makeStream(of: VideoFrame.self)
        self.videoDecoder = videoDecoder
        self.audioDecoder = audioDecoder
    }
}

// MARK: - Public API

extension MediaDecoder: Decoding {
    func setup(mode: StreamingMode) async throws {
        if mode == .video {
            await videoDecoder.setDelegate(self)
            async let videoTask: Void = videoDecoder.setup()
            async let audioTask: Void = audioDecoder.setup()
            try await videoTask
            try await audioTask
        } else {
            try await audioDecoder.setup()
        }
    }

    func decodeVideo(_ videoData: VideoData) async {
        await videoDecoder.decode(videoData)
    }

    func decodeAudio(_ audioData: AudioData) async -> AudioFrame? {
        return await audioDecoder.decode(audioData)
    }

    func stop() {
        videoContinuation.finish()
    }
}

// MARK: - VideoDecoderDelegate

extension MediaDecoder: VideoDecoderDelegate {
    func didDecodeFrame(_ videoFrame: VideoFrame) {
        videoContinuation.yield(videoFrame)
    }
}
