//
//  RemoteVideoRepresentable.swift
//  Close Call
//
//  Created by Salman Navroz on 11/7/25.
//

import SwiftUI
import AVKit
import OSLog

struct RemoteVideoRepresentable: UIViewRepresentable {
    let viewModel: RemoteVideoViewModel

    func makeUIView(context: Context) -> SampleBufferDisplayView {
        let view = SampleBufferDisplayView()
        context.coordinator.setup(in: view, mode: viewModel.mode)

        viewModel.setAudioEnqueue { [weak coordinator = context.coordinator] audioFrame in
            coordinator?.enqueueAudio(audioFrame)
        }

        viewModel.setVideoEnqueue { [weak coordinator = context.coordinator] videoFrame in
            coordinator?.enqueueVideo(videoFrame)
        }
        return view
    }

    func updateUIView(_ uiView: SampleBufferDisplayView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator: NSObject {
        private let mediaSynchronizer: MediaSynchronizing = MediaSynchronizer()
        private let pipManager = PictureInPictureManager()

        private var mainDisplayLayer: AVSampleBufferDisplayLayer?
        private var lastSenderOrientation: UIDeviceOrientation?
        private var lastReceiverOrientation: UIDeviceOrientation?

        func setup(in view: SampleBufferDisplayView, mode: StreamingMode) {
            mediaSynchronizer.addAudioRenderer()
            guard case .video = mode else { return }

            let layer = view.sampleBufferDisplayLayer
            layer.videoGravity = .resizeAspectFill
            mainDisplayLayer = layer

            mediaSynchronizer.addRenderer(layer)
            pipManager.setup(sourceView: view)

            if let pipLayer = pipManager.pipDisplayLayer {
                mediaSynchronizer.addRenderer(pipLayer)
            }
        }

        func enqueueAudio(_ audioFrame: AudioFrame) {
            mediaSynchronizer.enqueueAudio(audioFrame.buffer, rtpTimestamp: audioFrame.timestamp)
        }

        func enqueueVideo(_ videoFrame: VideoFrame) {
            Task { @MainActor in
                updateVideoGravity(senderOrientation: videoFrame.orientation)
            }

            let targetLayer = pipManager.isPipActive
            ? pipManager.pipDisplayLayer
            : mainDisplayLayer

            guard let targetLayer else { return }
            mediaSynchronizer.enqueueVideo(videoFrame.pixelBuffer, rtpTimestamp: videoFrame.timestamp, to: targetLayer)
        }

        @MainActor
        private func updateVideoGravity(senderOrientation: UIDeviceOrientation) {
            let receiverOrientation = Constants.Video.isIPad ? UIDevice.current.orientation : .portrait

            guard senderOrientation != lastSenderOrientation || receiverOrientation != lastReceiverOrientation else {
                return
            }
            lastSenderOrientation = senderOrientation
            lastReceiverOrientation = receiverOrientation

            let senderIsPortrait = senderOrientation.isPortrait
            let receiverIsPortrait = receiverOrientation.isPortrait

            let gravity: AVLayerVideoGravity = (senderIsPortrait == receiverIsPortrait)
                ? .resizeAspectFill
                : .resizeAspect

            let transform = CGAffineTransform(rotationAngle: senderOrientation.rotationAngle)

            mainDisplayLayer?.setAffineTransform(transform)
            mainDisplayLayer?.videoGravity = gravity

            pipManager.updateOrientation(with: senderOrientation)
        }
    }
}
