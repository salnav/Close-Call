//
//  RemoteVideoViewModel.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import AVKit
import OSLog

@Observable
class RemoteVideoViewModel {
    let mode: StreamingMode
    let isCaller: Bool
    @MainActor var callStarted: Bool = false
    @MainActor var peerCameraOff: Bool = false
    @MainActor var peerName: String?

    private var handleVideoFrame: ((VideoFrame) -> Void)?
    private var handleAudioFrame: ((AudioFrame) -> Void)?

    init(mode: StreamingMode, isCaller: Bool) {
        self.mode = mode
        self.isCaller = isCaller
    }

    func setVideoEnqueue(_ closure: @escaping (VideoFrame) -> Void) {
        handleVideoFrame = closure
    }

    func setAudioEnqueue(_ closure: @escaping (AudioFrame) -> Void) {
        handleAudioFrame = closure
    }

    func renderVideoFrame(_ videoFrame: VideoFrame) {
        handleVideoFrame?(videoFrame)
    }

    func renderAudioFrame(_ audioFrame: AudioFrame) {
       handleAudioFrame?(audioFrame)
    }
}
