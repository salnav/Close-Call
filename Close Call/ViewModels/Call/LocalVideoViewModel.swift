//
//  LocalVideoViewModel.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

import AVFoundation
import OSLog

@MainActor
@Observable
class LocalVideoViewModel {
    var captureSession: AVCaptureSession?
    var cameraOff = false

    func cameraToggled() {
        cameraOff.toggle()
    }
}
