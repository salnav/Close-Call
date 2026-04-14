//
//  Constants.swift
//  Close Call
//
//  Created by Salman Navroz on 12/29/25.
//

import AVKit
import SwiftUI

enum Constants {
    // MARK: - Video/Audio Configuration

    enum Video {
        static let formatWidth: Int32 = 1440
        static let formatHeight: Int32 = 1080
        static let fps: Int32 = 30
        static let bitrate: Int = 3_500_000
        static let frameRateTimescale: Int32 = 30

        static var isIPad: Bool {
            UIDevice.current.userInterfaceIdiom == .pad
        }

        static let encoderWidth: Int32 = 1440
        static let encoderHeight: Int32 = 1080

        static let captureOrientation: AVCaptureVideoOrientation = .landscapeRight
    }

    enum Audio {
        static let sampleRate: Double = 48000
        static let ioBufferDuration: TimeInterval = 0.02
    }

    // MARK: - UI Constants

    enum Call {
        static let iconSize: CGFloat = 55
        static let iconSpacing: CGFloat = 2.5
        static let iconOpacity: Double = 0.5
        static let buttonPadding: CGFloat = 50
        static let smallPadding: CGFloat = 25
        static let placeholderOffset: CGFloat = -50
        static let localVideoScale: CGFloat = 0.2
        static let fontSize: CGFloat = 12.5
        static let largeFontSize: CGFloat = 20
    }

    enum Contacts {
        static let avatarColors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .mint, .cyan, .red]
    }

    // MARK: - Timeouts & Delays

    enum Timing {
        static let heartbeatInterval: TimeInterval = 2.0
        static let heartbeatRedundancyDelay: TimeInterval = 0.05
        static let watchdogCheckInterval: TimeInterval = 1.0
        static let connectionTimeout: TimeInterval = 5.0
        static let iconsAutoHideDelay: TimeInterval = 5.0
        static let wifiAwarePollInterval: TimeInterval = 0.4
        static let wifiAwarePollLimit: Int = 5
    }

    // MARK: - Strings

    enum Strings {
        static let unknownUser = "Unknown User"
        static let unknownDevice = "Unknown device"
        static let connectingPrefix = "Connecting to"
        static let localUserName = "Me"
    }

    // MARK: - Sounds

    enum Sounds {
        static let callStarted: SystemSoundID = 1150
        static let callEnded: SystemSoundID = 1152
    }

    // MARK: - Network

    enum Network {
        static let rtpTimescale: Int64 = 1_000_000_000
        static let rtpTimescale32: Int32 = 1_000_000_000
        static let rtpTimescaleDouble: Double = 1_000_000_000
        static let minPacketSize: Int = 50
    }
}
