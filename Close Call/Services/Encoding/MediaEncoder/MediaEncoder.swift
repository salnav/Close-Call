//
//  MediaEncoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVFoundation
import OSLog

class MediaEncoder {
    private let videoEncoder: VideoEncoding
    private let audioEncoder: AudioEncoding

    init(videoEncoder: VideoEncoding, audioEncoder: AudioEncoding) {
        self.videoEncoder = videoEncoder
        self.audioEncoder = audioEncoder
    }
}

// MARK: - Public API

extension MediaEncoder: Encoding {
    func setup(mode: StreamingMode) async throws {
        if mode == .video {
            async let videoTask: Void = videoEncoder.setup()
            async let audioTask: Void = audioEncoder.setup()
            try await videoTask
            try await audioTask
        } else {
            try await audioEncoder.setup()
        }
    }

    func encodeVideo(_ videoFrame: VideoFrame) async -> (nalUnits: [Data], timestamp: CMTime)? {
        return await videoEncoder.encode(videoFrame)
    }

    func encodeAudio(_ audioFrame: AudioFrame) async -> AudioData? {
        return await audioEncoder.encode(audioFrame)
    }

    func stop() async {
        async let stopEncoderTask: Void = videoEncoder.stop()
        async let stopAudioEncoderTask: Void = audioEncoder.stop()
        await stopEncoderTask
        await stopAudioEncoderTask
    }
}
