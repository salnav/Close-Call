//
//  StreamingService.swift
//  Close Call
//
//  Created by Salman Navroz on 11/7/25.
//

import AVKit
import WiFiAware
import OSLog

class StreamingService {
    // MARK: - State

    private enum StreamingState {
        case idle
        case streaming(mode: StreamingMode, hasReceivedMedia: Bool)

        var mode: StreamingMode? {
            switch self {
            case .idle:
                return nil
            case .streaming(let mode, _):
                return mode
            }
        }
    }

    // MARK: - Dependencies

    private let connectionService: ConnectionServicing
    private let captureService: Capturing
    private let encoder: Encoding
    private let decoder: Decoding

    // MARK: - Properties

    private var state: StreamingState = .idle
    weak var delegate: StreamingServiceDelegate?

    // MARK: - Init

    init(
        connectionService: ConnectionServicing,
        captureService: Capturing,
        encoder: Encoding,
        decoder: Decoding
    ) {
        self.connectionService = connectionService
        self.captureService = captureService
        self.encoder = encoder
        self.decoder = decoder
        connectionService.delegate = self
    }
}

// MARK: - Public API

extension StreamingService: StreamingServicing {
    func setupStreamingSession(mode: StreamingMode) async throws {
        state = .streaming(mode: mode, hasReceivedMedia: false)
        setupVideoStream()
        try await captureService.setupCapture(mode: mode)
        try await setupEncoder(mode: mode)
        try await setupDecoder(mode: mode)
    }

    func startStreaming(to peer: WAPairedDevice, mode: StreamingMode = .video) async throws {
        try await setupStreamingSession(mode: mode)
        let handshakeService: HandshakeServicing = HandshakeService()
        let establishedConnection = try await handshakeService.initiateHandshake(with: peer, mode: mode)
        try await beginStreaming(on: establishedConnection)
    }

    func handleIncomingConnection(_ establishedConnection: EstablishedConnection) async throws {
        try await setupStreamingSession(mode: establishedConnection.mode)
        try await beginStreaming(on: establishedConnection)
    }

    func toggleLocalAudio(to muted: Bool) throws {
        try captureService.audioMuteToggled(to: muted)

        guard case .audio = state.mode else { return }
        if muted {
            connectionService.startHeartbeat()
        } else {
            connectionService.stopHeartbeat()
        }
    }

    func toggleLocalVideo(to off: Bool) throws {
        try captureService.videoOffToggled(to: off)
        if off {
            connectionService.startHeartbeat()
        } else {
            connectionService.stopHeartbeat()
        }
    }

    func toggleVideoAction() throws {
        try captureService.videoActionToggled()
    }

    func stopStreaming() async {
        connectionService.disconnect()
        captureService.stopCapture()
        await encoder.stop()
        decoder.stop()
        state = .idle
    }
}

// MARK: - Capture & Encoder Setup

extension StreamingService {
    private func beginStreaming(on establishedConnection: EstablishedConnection) async throws {
        connectionService.startStreaming(
            on: establishedConnection.connection,
            encryptionSession: establishedConnection.encryptionSession
        )
        try await startCapturing()
        if let captureSession = captureService.getCaptureSession() {
            await delegate?.captureSessionReady(captureSession)
        }
    }

    private func setupEncoder(mode: StreamingMode) async throws {
        try await encoder.setup(mode: mode)
    }

    private func setupDecoder(mode: StreamingMode) async throws {
        try await decoder.setup(mode: mode)
    }

    private func startCapturing() async throws {
        let (videoStream, audioStream) = try captureService.startCapture()
        Task { try await handleCapturedVideoStream(videoStream) }
        Task { try await handleCapturedAudioStream(audioStream) }
    }

    private func handleCapturedVideoStream(_ stream: VideoStream?) async throws {
        guard let stream else { return }
        for await videoFrame in stream {
            guard let (nalUnits, encodedTimestamp) = await encoder.encodeVideo(videoFrame) else {
                Logger.streaming.warning("Failed to encode video")
                continue
            }
            for nalUnit in nalUnits {
                try await connectionService.sendVideo(
                    nalUnit,
                    timestamp: encodedTimestamp,
                    orientation: videoFrame.orientation
                )
            }
        }
    }

    private func handleCapturedAudioStream(_ stream: AudioStream) async throws {
        for await audioFrame in stream {
            guard let audioData = await encoder.encodeAudio(audioFrame) else {
                continue
            }
            try await connectionService.sendAudio(audioData)
        }
    }
}

// MARK: - Decoded Frame Forwarding

extension StreamingService {
    private func setupVideoStream() {
        guard case .video = state.mode else { return }
        let videoStream = decoder.decodedVideoStream
        Task {
            for await videoFrame in videoStream {
                forwardDecodedVideoFrame(videoFrame)
            }
        }
    }

    private func forwardDecodedAudioFrame(_ audioFrame: AudioFrame) {
        delegate?.audioFrameReady(audioFrame)
    }

    private func forwardDecodedVideoFrame(_ videoFrame: VideoFrame) {
        delegate?.videoFrameReady(videoFrame)
    }
}

// MARK: - ConnectionServiceDelegate

extension StreamingService: ConnectionServiceDelegate {
    func didReceiveVideoData(videoData: VideoData) async {
        guard case let .streaming(mode, hasReceivedMedia) = state else { return }
        if !hasReceivedMedia {
            state = .streaming(mode: mode, hasReceivedMedia: true)
            await delegate?.streamDidStart()
        }
        await decoder.decodeVideo(videoData)
    }

    func didReceiveAudioData(audioData: AudioData) async {
        guard case let .streaming(mode, hasReceivedMedia) = state else { return }
        if !hasReceivedMedia {
            state = .streaming(mode: mode, hasReceivedMedia: true)
            await delegate?.streamDidStart()
            return
        }
        guard let audioFrame = await decoder.decodeAudio(audioData) else {
            Logger.streaming.error("Failed to decode audio")
            return
        }
        forwardDecodedAudioFrame(audioFrame)
    }

    func didReceiveHeartbeat(_ heartbeat: Heartbeat) async {
        guard case .video = state.mode else { return }
        await delegate?.remoteVideoStateChanged(to: heartbeat.cameraOn)
    }

    func connectionDidTimeout() async {
        await stopStreaming()
        await delegate?.streamDidEnd()
    }
}
