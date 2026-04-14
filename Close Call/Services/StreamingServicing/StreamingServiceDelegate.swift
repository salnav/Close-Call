//
//  StreamingServiceDelegate.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVKit

protocol StreamingServiceDelegate: AnyObject {
    func videoFrameReady(_ videoFrame: VideoFrame)
    func audioFrameReady(_ audioFrame: AudioFrame)
    @MainActor func captureSessionReady(_ session: AVCaptureSession)
    @MainActor func remoteVideoStateChanged(to isOn: Bool)
    @MainActor func streamDidStart()
    @MainActor func streamDidEnd()
}
