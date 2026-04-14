//
//  CallView.swift
//  Close Call
//
//  Created by Salman Navroz on 12/5/25.
//

import SwiftUI
import AVFoundation

struct CallView: View {
    @Environment(CallCoordinator.self) private var callCoordinator: CallCoordinator
    @State private var viewModel: CallViewModel

    init(with role: CallRole) {
        let connectionService: ConnectionServicing = ConnectionService()
        let captureService: Capturing = MediaCapture()

        let videoEncoder: VideoEncoding = H264Encoder()
        let audioEncoder: AudioEncoding = AACEncoder()
        let videoDecoder: VideoDecoding = H264Decoder()
        let audioDecoder: AudioDecoding = AACDecoder()

        let encoder: Encoding = MediaEncoder(videoEncoder: videoEncoder, audioEncoder: audioEncoder)
        let decoder: Decoding = MediaDecoder(videoDecoder: videoDecoder, audioDecoder: audioDecoder)

        let streamingService = StreamingService(
            connectionService: connectionService,
            captureService: captureService,
            encoder: encoder,
            decoder: decoder
        )

        let remoteVideoViewModel = RemoteVideoViewModel(mode: role.mode, isCaller: role.isCaller)
        let localVideoViewModel = LocalVideoViewModel()
        self.viewModel = CallViewModel(
            callRole: role,
            streamingService: streamingService,
            remoteVideoViewModel: remoteVideoViewModel,
            localVideoViewModel: localVideoViewModel
        )
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RemoteVideoView(
                    viewModel: viewModel.remoteVideoViewModel,
                    size: geo.size
                )
                VStack(alignment: .leading, spacing: 0) {
                    if viewModel.mode == .video {
                        LocalVideoPreview(
                            viewModel: viewModel.localVideoViewModel,
                            iconsShowing: viewModel.iconsShowing,
                            containerSize: geo.size
                        )
                    }
                    if viewModel.iconsShowing {
                        iconBar(width: geo.size.width)
                    }
                }
                .animation(.default, value: viewModel.iconsShowing)
                .animation(.default, value: viewModel.localVideoViewModel.cameraOff)
                .zIndex(1)
            }
        }
        .ignoresSafeArea()
        .onTapGesture { viewModel.toggleIcons() }
        .onChange(of: viewModel.remoteVideoViewModel.callStarted) {
            callCoordinator.markOutgoingCallConnected()
        }
        .onChange(of: viewModel.callEnded) { callCoordinator.setCallIdle() }
        .task { await viewModel.startCall() }
        .onDisappear { viewModel.endCall() }
    }

    // MARK: - Icon Bar

    @ViewBuilder
    private func iconBar(width: CGFloat) -> some View {
        HStack {
            if viewModel.remoteVideoViewModel.callStarted {
                if viewModel.mode == .video {
                    cameraButtons()
                    Spacer()
                }
                muteButton()
                Spacer()
            }
            endCallButton()
        }
        .frame(
            maxWidth: UIDevice.current.userInterfaceIdiom == .pad
                ? width * 0.45
                : .infinity,
            alignment: UIDevice.current.userInterfaceIdiom == .pad
                ? .leading : .center
        )
        .padding([.leading, .bottom, .trailing], 50)
        .transition(.opacity)
    }

    @ViewBuilder
    private func cameraButtons() -> some View {
        if !viewModel.localVideoViewModel.cameraOff {
            cameraFlipButton()
            Spacer()
        }
        cameraButton()
    }

    @ViewBuilder
    private func cameraFlipButton() -> some View {
        CallIconButton(
            color: .gray,
            symbol: "arrow.trianglehead.2.clockwise.rotate.90.camera.fill",
            name: "Flip",
            action: { viewModel.flipCamera() }
        )
    }

    @ViewBuilder
    private func cameraButton() -> some View {
        CallIconButton(
            color: viewModel.localVideoViewModel.cameraOff ? .gray : .green,
            symbol: viewModel.localVideoViewModel.cameraOff ? "video.slash.fill" : "video.fill",
            name: "Camera",
            action: { viewModel.toggleCamera() }
        )
    }

    @ViewBuilder
    private func muteButton() -> some View {
        CallIconButton(
            color: viewModel.isAudioMuted ? .black : .gray,
            symbol: viewModel.isAudioMuted ? "microphone.slash.fill" : "microphone.fill",
            name: viewModel.isAudioMuted ? "Unmute" : "Mute",
            action: { viewModel.muteButtonToggled() }
        )
    }

    @ViewBuilder
    private func endCallButton() -> some View {
        CallIconButton(
            color: .red,
            symbol: "phone.down.fill",
            name: "End",
            action: { viewModel.endCallButtonTapped() }
        )
    }
}
