//
//  CameraCapture.swift
//  Close Call
//
//  Created by Salman Navroz on 11/29/25.
//

import AVKit
import OSLog

class CameraCapture: NSObject {
    // MARK: - Errors

    private enum CameraCaptureError: Error {
        case cameraNotAuthorized
        case noCameraDeviceAvailable
        case cameraAddFailed
        case unexpectedCameraState
    }

    // MARK: - State

    private enum CameraCaptureState {
        case off
        case setup(AVCaptureSession, AVCaptureDeviceInput, AVCaptureVideoDataOutput)
        case running(VideoStream.Continuation, AVCaptureSession, AVCaptureDeviceInput, AVCaptureVideoDataOutput)
    }
    private var state: CameraCaptureState = .off
}

// MARK: - Public API

extension CameraCapture {
    func setUpCameraCapture(for session: AVCaptureSession) async throws {
        try await handleAuthorization()
        let (cameraInput, videoOutput) = try addCameraIO(to: session)
        state = .setup(session, cameraInput, videoOutput)
    }

    func startCameraCapture(continuation: VideoStream.Continuation) throws {
        guard case let .setup(session, cameraInput, videoOutput) = state else {
            throw CameraCaptureError.unexpectedCameraState
        }
        state = .running(continuation, session, cameraInput, videoOutput)
    }

    func cameraToggled(to off: Bool) throws {
        guard case let .running(_, _, _, videoOutput) = state else {
            throw CameraCaptureError.unexpectedCameraState
        }
        guard let connection = videoOutput.connection(with: .video) else {
            throw CameraCaptureError.unexpectedCameraState
        }
        connection.isEnabled = !off
    }

    func flipCamera() throws {
        guard case let .running(continuation, session, cameraInput, videoOutput) = state else {
            throw CameraCaptureError.unexpectedCameraState
        }
        let newPosition = flippedCameraPosition(from: cameraInput)

        session.beginConfiguration()

        defer { session.commitConfiguration() }
        session.removeInput(cameraInput)
        let newInput = try addCameraInput(to: session, position: newPosition)
        if let connection = videoOutput.connection(with: .video) {
            connection.isVideoMirrored = (newPosition == .front)
            connection.videoOrientation = Constants.Video.captureOrientation
        }

        state = .running(continuation, session, newInput, videoOutput)
    }

    func stopCameraCapture() {
        guard case let .running(videoContinuation, _, _, _) = state else {
            return
        }
        videoContinuation.finish()
        state = .off
    }
}

// MARK: - Authorization

extension CameraCapture {
    private func handleAuthorization() async throws {
        let cameraAuthStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if cameraAuthStatus != .authorized {
            let authorized = await requestAuthorization()
            guard authorized else {
                throw CameraCaptureError.cameraNotAuthorized
            }
        }
    }

    private func requestAuthorization() async -> Bool {
        return await AVCaptureDevice.requestAccess(for: .video)
    }
}

// MARK: Camera IO

extension CameraCapture {
    private func addCameraIO(
        to session: AVCaptureSession
    ) throws -> (cameraInput: AVCaptureDeviceInput, videoOutput: AVCaptureVideoDataOutput) {
        let cameraInput = try addCameraInput(to: session)
        let videoOutput = try addCameraOutput(to: session)
        return (cameraInput, videoOutput)
    }

    private func addCameraInput(
        to session: AVCaptureSession,
        position: AVCaptureDevice.Position = .front
    ) throws -> AVCaptureDeviceInput {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            throw CameraCaptureError.noCameraDeviceAvailable
        }

        let input = try AVCaptureDeviceInput(device: camera)
        guard session.canAddInput(input) else {
            throw CameraCaptureError.cameraAddFailed
        }
        session.addInput(input)

        try configureInputSettings(for: camera)
        return input
    }

    private func addCameraOutput(to session: AVCaptureSession) throws -> AVCaptureVideoDataOutput {
        let videoOutput = AVCaptureVideoDataOutput()
        try configureOutputSettings(for: videoOutput)

        guard session.canAddOutput(videoOutput) else {
            throw CameraCaptureError.cameraAddFailed
        }
        session.addOutput(videoOutput)

        if let connection = videoOutput.connection(with: .video) {
            connection.isVideoMirrored = true
            session.isMultitaskingCameraAccessEnabled = session.isMultitaskingCameraAccessSupported
            connection.videoOrientation = Constants.Video.captureOrientation
        }

        let videoQueue = DispatchQueue(label: "com.closecall.video.capture", qos: .userInitiated)
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        return videoOutput
    }
}

// MARK: Camera Settings
extension CameraCapture {
    private func configureInputSettings(for camera: AVCaptureDevice) throws {
        try camera.lockForConfiguration()

        if let format = camera.formats.first(where: { format in
            let desc = format.formatDescription
            let dims = CMVideoFormatDescriptionGetDimensions(desc)
            return dims.width == Constants.Video.formatWidth && dims.height == Constants.Video.formatHeight
        }) {
            camera.activeFormat = format
        }

        camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: Constants.Video.frameRateTimescale)
        camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: Constants.Video.frameRateTimescale)
        camera.unlockForConfiguration()
    }

    private func configureOutputSettings(for videoOutput: AVCaptureVideoDataOutput) throws {
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
    }
}

// MARK: - Flip Camera Helpers

extension CameraCapture {
    private func flippedCameraPosition(from cameraInput: AVCaptureDeviceInput) -> AVCaptureDevice.Position {
        return cameraInput.device.position == .front ? .back : .front
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraCapture: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard case let .running(videoContinuation, _, _, _) = state else {
            Logger.capture.warning("Video captured in unexpected state")
            return
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            Logger.capture.error("No pixel buffer from video sample buffer")
            return
        }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let orientation = UIDevice.current.orientation

        let videoFrame = VideoFrame(
            pixelBuffer: pixelBuffer,
            timestamp: timestamp,
            orientation: orientation
        )
        videoContinuation.yield(videoFrame)
    }
}
