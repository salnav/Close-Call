//
//  MicrophoneCapture.swift
//  Close Call
//
//  Created by Salman Navroz on 11/29/25.
//

import AVFoundation
import OSLog

class MicrophoneCapture: NSObject {
    // MARK: - Errors

    private enum MicrophoneCaptureError: Error {
        case audioNotAuthorized
        case noAudioDeviceAvailable
        case audioAddFailed
        case unexpectedAudioState
        case connectionNil
        case muteToggleFailed
    }

    // MARK: - State

    private enum MicrophoneCaptureState {
        case off
        case setup(AVCaptureConnection)
        case running(AudioStream.Continuation, AVCaptureConnection)
    }
    private var state: MicrophoneCaptureState = .off
}

// MARK: - Public API

extension MicrophoneCapture {
    func setUpMicrophoneCapture(for session: AVCaptureSession) async throws {
        try await handleAuthorization()
        let audioConnection = try addAudioIO(to: session)
        state = .setup(audioConnection)
    }

    func startMicrophoneCapture(continuation: AudioStream.Continuation) throws {
        guard case let .setup(connection) = state else {
            throw MicrophoneCaptureError.unexpectedAudioState
        }
        state = .running(continuation, connection)
    }

    func muteMicrophoneToggled(to muted: Bool) throws {
        guard case let .running(_, connection) = state else {
            throw MicrophoneCaptureError.muteToggleFailed
        }
        connection.isEnabled = !muted
    }

    func stopMicrophoneCapture() {
        guard case let .running(audioContinuation, connection) = state else {
            return
        }
        audioContinuation.finish()
        connection.isEnabled = false
        state = .off
    }
}

// MARK: - Authorization

extension MicrophoneCapture {
    private func handleAuthorization() async throws {
        let audioAuthStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        guard audioAuthStatus != .authorized else { return }
        let authorized = await requestAuthorization()
        guard authorized else { throw MicrophoneCaptureError.audioNotAuthorized }
    }

    private func requestAuthorization() async -> Bool {
        return await AVCaptureDevice.requestAccess(for: .audio)
    }
}

// MARK: - Microphone IO

extension MicrophoneCapture {
    private func addAudioIO(to session: AVCaptureSession) throws -> AVCaptureConnection {
        try addAudioInput(to: session)
        let connection = try addAudioOutput(to: session)
        return connection
    }

    private func addAudioInput(to session: AVCaptureSession) throws {
        guard let audioDevice = AVCaptureDevice.default(for: .audio) else {
            throw MicrophoneCaptureError.noAudioDeviceAvailable
        }

        let audioInput = try AVCaptureDeviceInput(device: audioDevice)
        guard session.canAddInput(audioInput) else {
            throw MicrophoneCaptureError.audioAddFailed
        }
        session.addInput(audioInput)
    }

    private func addAudioOutput(to session: AVCaptureSession) throws -> AVCaptureConnection {
        let audioOutput = AVCaptureAudioDataOutput()
        guard session.canAddOutput(audioOutput) else {
            throw MicrophoneCaptureError.audioAddFailed
        }
        session.addOutput(audioOutput)

        guard let connection = audioOutput.connection(with: .audio) else {
            throw MicrophoneCaptureError.connectionNil
        }

        let audioQueue = DispatchQueue(label: "com.closecall.audio.capture", qos: .userInitiated)
        audioOutput.setSampleBufferDelegate(self, queue: audioQueue)

        return connection
    }
}

// MARK: - AVCaptureAudioDataOutputSampleBufferDelegate

extension MicrophoneCapture: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard case let .running(continuation, _) = state else {
            Logger.capture.warning("Audio captured in unexpected state")
            return
        }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        let audioFrame = AudioFrame(
            buffer: sampleBuffer,
            timestamp: timestamp
        )
        continuation.yield(audioFrame)
    }
}
