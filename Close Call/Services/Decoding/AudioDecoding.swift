//
//  AudioDecoding.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVFoundation

protocol AudioDecoding: Actor {
    func setup() throws
    func decode(_ data: AudioData) async -> AudioFrame?
}
