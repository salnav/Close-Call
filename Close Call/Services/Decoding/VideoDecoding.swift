//
//  VideoDecoding.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVKit

protocol VideoDecoding: Actor {
    func setup() throws
    func setDelegate(_ delegate: VideoDecoderDelegate?)
    func decode(_ videoData: VideoData) async
}
