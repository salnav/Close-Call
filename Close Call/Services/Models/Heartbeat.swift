//
//  Heartbeat.swift
//  Close Call
//
//  Created by Salman Navroz on 12/25/25.
//

import Foundation

struct Heartbeat {
    /// 8 bytes (TimeInterval) + 1 byte (cameraOn)
    private static let encodedSize = MemoryLayout<TimeInterval>.size + 1

    let senderTime: TimeInterval
    let cameraOn: Bool

    init(senderTime: TimeInterval, cameraOn: Bool = false) {
        self.senderTime = senderTime
        self.cameraOn = cameraOn
    }

    func encode() -> Data {
        var data = Data()
        var time = senderTime
        withUnsafeBytes(of: &time) { data.append(contentsOf: $0) }
        data.append(cameraOn ? 1 : 0)
        return data
    }

    static func decode(from data: Data) -> Heartbeat? {
        guard data.count >= encodedSize else { return nil }
        let time = data.withUnsafeBytes { $0.load(as: TimeInterval.self) }
        let cameraOn = data[MemoryLayout<TimeInterval>.size] == 1
        return Heartbeat(senderTime: time, cameraOn: cameraOn)
    }
}
