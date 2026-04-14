//
//  AudioEncoding.swift
//  Close Call
//
//  Created by Salman Navroz on 11/11/25.
//

import AVFoundation

protocol AudioEncoding: Actor {
    func setup() throws
    func encode(_ audioFrame: AudioFrame) async -> AudioData?
    func stop()
}
