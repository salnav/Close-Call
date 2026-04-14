//
//  VideoData.swift
//  Close Call
//
//  Created by Salman Navroz on 12/31/25.
//

import AVKit

struct VideoData {
    let nalData: Data
    let timestamp: CMTime
    let sequenceNumber: UInt16
    let orientation: UIDeviceOrientation
}
