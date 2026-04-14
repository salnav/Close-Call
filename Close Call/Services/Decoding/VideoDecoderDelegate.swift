//
//  VideoDecoderDelegate.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVKit

protocol VideoDecoderDelegate: AnyObject {
    func didDecodeFrame(_ videoFrame: VideoFrame)
}
