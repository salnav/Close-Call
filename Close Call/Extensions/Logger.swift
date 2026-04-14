//
//  Logger.swift
//  Close Call
//
//  Created by Salman Navroz on 11/7/25.
//

import OSLog

extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.salmannavroz.CloseCall"

    static let network = Logger(subsystem: subsystem, category: "Network")
    static let capture = Logger(subsystem: subsystem, category: "Capture")
    static let general = Logger(subsystem: subsystem, category: "General")
    static let streaming = Logger(subsystem: subsystem, category: "Streaming")
    static let view = Logger(subsystem: subsystem, category: "View")
    static let data = Logger(subsystem: subsystem, category: "Data")
    static let rtp = Logger(subsystem: subsystem, category: "RTP")
    static let decoder = Logger(subsystem: subsystem, category: "Decoder")
    static let encoder = Logger(subsystem: subsystem, category: "Encoder")
    static let sync = Logger(subsystem: subsystem, category: "Sync")
}
