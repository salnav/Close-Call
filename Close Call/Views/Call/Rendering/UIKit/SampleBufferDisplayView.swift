//
//  SampleBufferDisplayView.swift
//  Close Call
//
//  Created by Salman Navroz on 12/29/25.
//

import AVKit
import OSLog

class SampleBufferDisplayView: UIView {
    override class var layerClass: AnyClass {
        AVSampleBufferDisplayLayer.self
    }

    var sampleBufferDisplayLayer: AVSampleBufferDisplayLayer {
        guard let layer = layer as? AVSampleBufferDisplayLayer else {
            Logger.view.error("(Impossible) Failed to cast layer as AVSampleBufferDisplayLayer")
            return AVSampleBufferDisplayLayer()
        }
        return layer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
    }

    required init?(coder: NSCoder) { nil }
}
