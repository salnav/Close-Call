//
//  MediaSynchronizing.swift
//  Close Call
//
//  Created by Salman Navroz on 12/29/25.
//

import AVFoundation

protocol MediaSynchronizing: AnyObject {
    func addRenderer(_ layer: AVSampleBufferDisplayLayer)
    func addAudioRenderer()
    func enqueueAudio(_ sample: CMSampleBuffer, rtpTimestamp: CMTime)
    func enqueueVideo(_ pixelBuffer: CVPixelBuffer, rtpTimestamp: CMTime, to layer: AVSampleBufferDisplayLayer)
}
