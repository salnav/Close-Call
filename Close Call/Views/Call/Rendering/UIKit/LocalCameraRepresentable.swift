//
//  LocalCameraRepresentable.swift
//  Close Call
//
//  Created by Salman Navroz on 11/7/25.
//

import SwiftUI
import AVKit
import OSLog

struct LocalCameraRepresentable: UIViewRepresentable {
    var captureSession: AVCaptureSession

    func makeUIView(context: UIViewRepresentableContext<LocalCameraRepresentable>) -> CameraPreviewLayerView {
        CameraPreviewLayerView(session: captureSession)
    }

    func updateUIView(_ uiView: CameraPreviewLayerView, context: UIViewRepresentableContext<LocalCameraRepresentable>) {
        uiView.updateOrientation()
    }

    static func dismantleUIView(_ uiView: CameraPreviewLayerView, coordinator: ()) {
        uiView.cancelOrientationTask()
    }
    typealias UIViewType = CameraPreviewLayerView
}

class CameraPreviewLayerView: UIView {
    private var orientationTask: Task<Void, Never>?

    init(session: AVCaptureSession) {
        super.init(frame: .zero)
        self.videoPreviewLayer.session = session
        self.videoPreviewLayer.videoGravity = .resizeAspectFill

        guard Constants.Video.isIPad else { return }
        updateOrientation()
        orientationTask = Task {
            for await _ in NotificationCenter.default.notifications(named: UIDevice.orientationDidChangeNotification) {
                await MainActor.run {
                    updateOrientation()
                }
            }
        }
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        orientationTask?.cancel()
        orientationTask = nil
    }

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        guard let layer = layer as? AVCaptureVideoPreviewLayer else {
            Logger.view.error("(Impossible) Failed to cast layer as AVCaptureVideoPreviewLayer")
            return AVCaptureVideoPreviewLayer()
        }
        return layer
    }

    func cancelOrientationTask() {
        orientationTask?.cancel()
        orientationTask = nil
    }

    func updateOrientation() {
        guard let connection = videoPreviewLayer.connection,
              connection.isVideoOrientationSupported else {
            return
        }
        let previewOrientation = getPreviewOrientation()
        connection.videoOrientation = previewOrientation
    }

    private func getPreviewOrientation() -> AVCaptureVideoOrientation {
        let orientation = UIDevice.current.orientation
        switch orientation {
        case .portrait:
            return .portrait
        case .portraitUpsideDown:
            return .portraitUpsideDown
        case .landscapeLeft:
            return .landscapeRight
        case .landscapeRight:
            return .landscapeLeft
        case .faceUp, .faceDown, .unknown:
            return .portrait
        @unknown default:
            return .portrait
        }
    }
}
