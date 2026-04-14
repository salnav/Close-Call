//
//  CallViewModel.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import AudioToolbox
import AVFoundation
import WiFiAware
import OSLog
import SwiftUI
import AsyncQueue

@MainActor
@Observable
class CallViewModel {
    // MARK: - Child ViewModels

    nonisolated let remoteVideoViewModel: RemoteVideoViewModel
    let localVideoViewModel: LocalVideoViewModel

    // MARK: - Dependencies

    private let streamingService: StreamingServicing
    private let callRole: CallRole

    // MARK: - Observed State

    var mode: StreamingMode {
        callRole.mode
    }

    private(set) var callEnded = false
    private(set) var iconsShowing = true
    private(set) var isAudioMuted = false

    // MARK: - Task

    private var iconsTask: Task<Void, Never>?
    private let queue = AsyncQueue()

    // MARK: - Init

    init(
        callRole: CallRole,
        streamingService: StreamingServicing,
        remoteVideoViewModel: RemoteVideoViewModel,
        localVideoViewModel: LocalVideoViewModel
    ) {
        self.callRole = callRole
        self.streamingService = streamingService
        self.remoteVideoViewModel = remoteVideoViewModel
        self.localVideoViewModel = localVideoViewModel
        self.streamingService.delegate = self
        startAVAudioSession()
    }

    // MARK: - Public API

    func startCall() async {
        do {
            switch callRole {
            case let .caller(peerDevice, name, mode):
                try await makeCall(to: peerDevice, with: name, mode: mode)
            case let .receiver(call):
                try await handleIncomingCall(call)
            }
        } catch {
            setCallEnded()
            Logger.view.error("There was an error with starting call \(error)")
        }
    }

    func endCall() {
        Task {
            await streamingService.stopStreaming()
            provideSuccessHaptic()
            iconsTask?.cancel()
            iconsTask = nil
        }
    }

    func setCallEnded() {
        AudioServicesPlaySystemSound(Constants.Sounds.callEnded)
        callEnded = true
    }
}

// MARK: - Call Helpers

extension CallViewModel {
    private func makeCall(to peer: WAPairedDevice, with name: String, mode: StreamingMode) async throws {
        remoteVideoViewModel.peerName = name
        if case .audio = mode {
            remoteVideoViewModel.peerCameraOff = true
        }
        try await streamingService.startStreaming(to: peer, mode: mode)
    }

    private func handleIncomingCall(_ call: EstablishedConnection) async throws {
        let peerName = await extractPeerName(from: call.connection)
        remoteVideoViewModel.peerName = peerName
        if case .audio = mode {
            remoteVideoViewModel.peerCameraOff = true
        }
        try await streamingService.handleIncomingConnection(call)
    }

    private func extractPeerName(from connection: UDPConnection) async -> String {
        let device = try? await connection.currentPath?.wifiAware?.endpoint.device
        let deviceId = device?.id
        var name: String

        if let deviceId, let customName = await fetchCallerName(for: deviceId) {
            name = customName
        } else if let deviceName = device?.name {
            name = deviceName
        } else {
            name = "Unknown"
        }
        return name
    }

    private func fetchCallerName(for id: UInt64) async -> String? {
        ContactDataManager.shared.getContactData(for: id)?.customName
    }

    private func startAVAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playAndRecord,
                mode: .videoChat,
                options: [.defaultToSpeaker]
            )
            try session.setMode(.voiceChat)
            try session.setPreferredSampleRate(Constants.Audio.sampleRate)
            try session.setPreferredIOBufferDuration(Constants.Audio.ioBufferDuration)
            try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)
        } catch {
            Logger.view.error("Audio session error: \(error)")
        }
    }
}

// MARK: - Button Handling

extension CallViewModel {
    func muteButtonToggled() {
        let previousState = isAudioMuted
        isAudioMuted.toggle()
        resetIconsTimer()
        do {
            try streamingService.toggleLocalAudio(to: isAudioMuted)
            provideSuccessHaptic()
        } catch {
            isAudioMuted = previousState
            provideErrorHaptic()
        }
    }

    func toggleCamera() {
        let previousState = localVideoViewModel.cameraOff
        localVideoViewModel.cameraToggled()
        resetIconsTimer()
        do {
            try streamingService.toggleLocalVideo(to: localVideoViewModel.cameraOff)
            provideSuccessHaptic()
        } catch {
            localVideoViewModel.cameraOff = previousState
            provideErrorHaptic()
        }

    }

    func flipCamera() {
        resetIconsTimer()
        do {
            try streamingService.toggleVideoAction()
            provideSuccessHaptic()
        } catch {
            provideErrorHaptic()
        }
    }

    func endCallButtonTapped() {
        setCallEnded()
    }

    func toggleIcons() {
        iconsShowing.toggle()
        resetIconsTimer()
    }

    private func resetIconsTimer() {
        iconsTask?.cancel()
        guard iconsShowing else { return }
        iconsTask = Task {
            guard (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            iconsShowing = false
        }
    }

    private func provideSuccessHaptic() {
        let feedbackGenerator = UIImpactFeedbackGenerator(style: .light)
        feedbackGenerator.impactOccurred()
    }

    private func provideErrorHaptic() {
        let feedbackGenerator = UIImpactFeedbackGenerator(style: .heavy)
        feedbackGenerator.impactOccurred()
    }
}

// MARK: - StreamingServiceDelegate

extension CallViewModel: StreamingServiceDelegate {
    nonisolated func videoFrameReady(_ videoFrame: VideoFrame) {
        remoteVideoViewModel.renderVideoFrame(videoFrame)
        queue.enqueue { [remoteVideoViewModel] in
            await MainActor.run {
                guard remoteVideoViewModel.peerCameraOff else { return }
                remoteVideoViewModel.peerCameraOff = false
            }
        }
    }

    nonisolated func audioFrameReady(_ audioFrame: AudioFrame) {
        remoteVideoViewModel.renderAudioFrame(audioFrame)
    }

    func captureSessionReady(_ session: AVCaptureSession) {
        localVideoViewModel.captureSession = session
    }

    func remoteVideoStateChanged(to isOn: Bool) {
        remoteVideoViewModel.peerCameraOff = !isOn
    }

    func streamDidStart() {
        guard !remoteVideoViewModel.callStarted else { return }
        AudioServicesPlaySystemSound(Constants.Sounds.callStarted)
        remoteVideoViewModel.callStarted = true
    }

    func streamDidEnd() {
        guard !callEnded else { return }
        setCallEnded()
    }
}
