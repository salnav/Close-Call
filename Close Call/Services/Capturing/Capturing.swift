//
//  Capturing.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVFoundation

typealias VideoStream = AsyncStream<VideoFrame>
typealias AudioStream = AsyncStream<AudioFrame>

protocol Capturing: AnyObject {
    func setupCapture(mode: StreamingMode) async throws
    func startCapture() throws -> (videoStream: VideoStream?, audioStream: AudioStream)
    func audioMuteToggled(to muted: Bool) throws
    func videoOffToggled(to off: Bool) throws
    func videoActionToggled() throws
    func stopCapture()
    func getCaptureSession() -> AVCaptureSession?
}
