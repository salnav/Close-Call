//
//  PictureInPictureManager.swift
//  Close Call
//
//  Created by Salman Navroz on 12/29/25.
//

import AVFoundation
import AVKit
import OSLog

class PictureInPictureManager: NSObject {
    private var pipController: AVPictureInPictureController?
    private var pipViewController: AVPictureInPictureVideoCallViewController?
    private var pipLayoutContainer: PiPVideoLayoutContainer?

    private(set) var pipDisplayLayer: AVSampleBufferDisplayLayer?
    private(set) var isPipActive = false

    func setup(sourceView: SampleBufferDisplayView) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            return
        }

        let pipViewController = createPipViewController()
        self.pipViewController = pipViewController
        pipDisplayLayer = setupPipContentView(in: pipViewController)

        let contentSource = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: sourceView,
            contentViewController: pipViewController
        )

        pipController = createPipController(contentSource: contentSource)
        observeAppLifecycle()
    }

    func startPictureInPicture() {
        guard let pipController,
              pipController.isPictureInPicturePossible,
              !pipController.isPictureInPictureActive else {
            return
        }

        pipController.startPictureInPicture()
    }

    func updateOrientation(with newOrientation: UIDeviceOrientation) {
        let videoWidth = CGFloat(Constants.Video.encoderWidth)
        let videoHeight = CGFloat(Constants.Video.encoderHeight)

        let size: CGSize = newOrientation.isPortrait
            ? CGSize(width: videoHeight, height: videoWidth)
            : CGSize(width: videoWidth, height: videoHeight)

        pipViewController?.preferredContentSize = size
        pipLayoutContainer?.pendingSenderOrientation = newOrientation
        pipViewController?.view.setNeedsLayout()
        pipViewController?.view.layoutIfNeeded()
    }

    private func createPipViewController() -> AVPictureInPictureVideoCallViewController {
        let pipVideoCallVC = AVPictureInPictureVideoCallViewController()
        let videoWidth = CGFloat(Constants.Video.encoderWidth)
        let videoHeight = CGFloat(Constants.Video.encoderHeight)
        pipVideoCallVC.preferredContentSize = CGSize(width: videoWidth, height: videoHeight)
        return pipVideoCallVC
    }

    private func setupPipContentView(
        in viewController: AVPictureInPictureVideoCallViewController
    ) -> AVSampleBufferDisplayLayer {
        let container = PiPVideoLayoutContainer()
        viewController.view.addSubview(container)
        container.pinToSuperview()
        pipLayoutContainer = container
        return container.videoDisplayLayer
    }

    private func createPipController(
        contentSource: AVPictureInPictureController.ContentSource
    ) -> AVPictureInPictureController {
        let pipController = AVPictureInPictureController(contentSource: contentSource)
        pipController.canStartPictureInPictureAutomaticallyFromInline = true
        pipController.delegate = self
        return pipController
    }

    private func observeAppLifecycle() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.startPictureInPicture()
        }
    }

    deinit {
        pipController?.contentSource = nil
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension PictureInPictureManager: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(
        _ pictureInPictureController: AVPictureInPictureController
    ) {
        isPipActive = true
    }

    func pictureInPictureControllerDidStopPictureInPicture(
        _ pictureInPictureController: AVPictureInPictureController
    ) {
        isPipActive = false
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        Logger.general.error("PiP failed to start: \(error.localizedDescription)")
    }
}
