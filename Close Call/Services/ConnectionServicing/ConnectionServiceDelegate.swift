//
//  ConnectionServiceDelegate.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVKit

protocol ConnectionServiceDelegate: AnyObject {
    func didReceiveVideoData(videoData: VideoData) async
    func didReceiveAudioData(audioData: AudioData) async
    func didReceiveHeartbeat(_ heartbeat: Heartbeat) async
    func connectionDidTimeout() async
}
