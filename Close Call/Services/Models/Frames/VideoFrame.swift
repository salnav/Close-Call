//
//  VideoFrame.swift
//  Close Call
//
//  Created by Salman Navroz on 12/31/25.
//

import AVKit

struct VideoFrame {
    let pixelBuffer: CVPixelBuffer
    let timestamp: CMTime
    let orientation: UIDeviceOrientation
}
