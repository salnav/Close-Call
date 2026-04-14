//
//  MediaCapture.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import AVFoundation
import OSLog

class MediaCapture: NSObject {
    // MARK: - Errors

    private enum MediaCaptureError: Error {
        case redundantSetup
        case startCaptureError
        case unexpectedState(MediaCaptureState)
    }

    // MARK: - State

    private enum MediaCaptureState: CustomStringConvertible {
        case off
        case settingUp(StreamingMode)
        case sessionInitialized(AVCaptureSession, CameraCapture?, MicrophoneCapture)
        case captureRunning(AVCaptureSession, CameraCapture?, MicrophoneCapture)

        var description: String {
            switch self {
            case .off:
                return "off"
            case .settingUp:
                return "settingUp"
            case .sessionInitialized:
                return "sessionInitialized"
            case .captureRunning:
                return "captureRunning"
            }
        }
    }

    // MARK: - Properties

    private var state: MediaCaptureState = .off
    private let sessionQueue = DispatchQueue(label: "com.closecall.mediacapture.session", qos: .userInitiated)
}

// MARK: - Public API

extension MediaCapture: Capturing {
    func setupCapture(mode: StreamingMode) async throws {
        guard case .off = state else {
            throw MediaCaptureError.redundantSetup
        }
        state = .settingUp(mode)

        let session = sessionQueue.sync { configureSession() }

        defer { sessionQueue.sync { session.commitConfiguration() } }
        var cameraCapture: CameraCapture?

        if mode == .video {
            cameraCapture = CameraCapture()
            try await cameraCapture?.setUpCameraCapture(for: session)
        }

        let microphoneCapture = MicrophoneCapture()
        try await microphoneCapture.setUpMicrophoneCapture(for: session)

        state = .sessionInitialized(session, cameraCapture, microphoneCapture)
    }

    func startCapture() throws -> (videoStream: VideoStream?, audioStream: AudioStream) {
        guard case let .sessionInitialized(session, cameraCapture, microphoneCapture) = state else {
            throw MediaCaptureError.startCaptureError
        }

        var videoStream: VideoStream?
        if let cameraCapture {
            let (stream, videoContinuation) = VideoStream.makeStream()
            videoStream = stream
            try cameraCapture.startCameraCapture(continuation: videoContinuation)
        }

        let (audioStream, audioContinuation) = AudioStream.makeStream()
        try microphoneCapture.startMicrophoneCapture(continuation: audioContinuation)

        sessionQueue.async { session.startRunning() }
        state = .captureRunning(session, cameraCapture, microphoneCapture)
        return (videoStream: videoStream, audioStream: audioStream)
    }

    func audioMuteToggled(to muted: Bool) throws {
        guard case let .captureRunning(_, _, microphoneCapture) = state else {
            throw MediaCaptureError.unexpectedState(state)
        }
        try microphoneCapture.muteMicrophoneToggled(to: muted)
    }

    func videoOffToggled(to off: Bool) throws {
        guard case let .captureRunning(_, videoCapture, _) = state else {
            throw MediaCaptureError.unexpectedState(state)
        }
        try videoCapture?.cameraToggled(to: off)
    }

    func videoActionToggled() throws {
        guard case let .captureRunning(_, videoCapture, _) = state else {
            throw MediaCaptureError.unexpectedState(state)
        }
        try sessionQueue.sync { try videoCapture?.flipCamera() }
    }

    func stopCapture() {
        guard case let .captureRunning(session, cameraCapture, microphoneCapture) = state else {
            return
        }
        sessionQueue.sync { session.stopRunning() }

        cameraCapture?.stopCameraCapture()
        microphoneCapture.stopMicrophoneCapture()

        state = .off
    }

    func getCaptureSession() -> AVCaptureSession? {
        guard case let .captureRunning(captureSession, _, _) = state else {
            return nil
        }
        return captureSession
    }
}

// MARK: - Session Configuration

extension MediaCapture {
    private func configureSession() -> AVCaptureSession {
        let session = AVCaptureSession()
        session.beginConfiguration()
        session.sessionPreset = .inputPriority
        return session
    }
}
