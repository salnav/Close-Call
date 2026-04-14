//
//  PiPVideoLayoutContainer.swift
//  Close Call
//
//  Created by Salman Navroz on 4/11/26.
//

import AVKit

class PiPVideoLayoutContainer: UIView {
    private let videoView = SampleBufferDisplayView()
    private var layoutOrientation: UIDeviceOrientation = .landscapeRight

    var pendingSenderOrientation: UIDeviceOrientation? {
        didSet {
            if pendingSenderOrientation != nil {
                setNeedsLayout()
            }
        }
    }

    var videoDisplayLayer: AVSampleBufferDisplayLayer {
        videoView.sampleBufferDisplayLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = .black
        videoView.sampleBufferDisplayLayer.videoGravity = .resizeAspectFill
        videoView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(videoView)
    }

    required init?(coder: NSCoder) { nil }

    func pinToSuperview() {
        guard let superview else { return }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: superview.topAnchor),
            bottomAnchor.constraint(equalTo: superview.bottomAnchor),
            leadingAnchor.constraint(equalTo: superview.leadingAnchor),
            trailingAnchor.constraint(equalTo: superview.trailingAnchor)
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        if let pendingOrientation = pendingSenderOrientation.take() {
            layoutOrientation = pendingOrientation
        }

        guard bounds.width > 0, bounds.height > 0 else { return }

        let videoSize = CGSize(
            width: CGFloat(Constants.Video.encoderWidth),
            height: CGFloat(Constants.Video.encoderHeight)
        )
        let apparentSize = layoutOrientation.isPortrait
        ? CGSize(width: videoSize.height, height: videoSize.width)
        : videoSize
        let fittedRect = AVMakeRect(aspectRatio: apparentSize, insideRect: bounds)

        videoView.transform = .identity
        videoView.bounds = layoutOrientation.isPortrait
        ? CGRect(origin: .zero, size: CGSize(width: fittedRect.height, height: fittedRect.width))
        : CGRect(origin: .zero, size: fittedRect.size)
        videoView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        videoView.transform = CGAffineTransform(rotationAngle: layoutOrientation.rotationAngle)
    }
}
