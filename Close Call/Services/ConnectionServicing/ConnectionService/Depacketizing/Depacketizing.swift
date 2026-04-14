//
//  Depacketizing.swift
//  Close Call
//
//  Created by Salman Navroz on 12/1/25.
//

import AVKit

protocol Depacketizing: AnyObject {
    var delegate: DepacketizingDelegate? { get set }
    func depacketize(_ packet: Data)
    func stopDepacketizing()
}

protocol DepacketizingDelegate: AnyObject {
    func didDepacketizeVideo(videoData: VideoData) async
    func didDepacketizeAudio(audioData: AudioData) async
    func didReceiveHeartbeat(_ heartbeat: Heartbeat) async
}
