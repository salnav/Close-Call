//
//  RTPHeader.swift
//  Close Call
//
//  Created by Salman Navroz on 11/29/25.
//

import Foundation

struct RTPHeader {
    static let payloadOffset = 12

    let version: UInt8 = 2
    let padding: Bool
    let payloadType: RTPPayloadType
    let sequenceNumber: UInt16
    let timestamp: UInt32
    let ssrc: UInt32

    init(payloadType: RTPPayloadType,
         sequenceNumber: UInt16 = 0,
         timestamp: UInt32 = 0,
         ssrc: UInt32 = 12345,
         padding: Bool = false
    ) {
        self.payloadType = payloadType
        self.sequenceNumber = sequenceNumber
        self.timestamp = timestamp
        self.ssrc = ssrc
        self.padding = padding
    }

    func encode() -> Data {
        var data = Data()
        // Byte 0: V(2), P(1), X(1), CC(4)
        let byte0: UInt8 = (version << 6) | (padding ? 0x20 : 0)
        data.append(byte0)
        // Byte 1: M(1), PT(7)
        data.append(payloadType.rawValue & 0x7F)
        // Bytes 2-3: Sequence number
        data.append(UInt8(sequenceNumber >> 8))
        data.append(UInt8(sequenceNumber & 0xFF))
        // Bytes 4-7: Timestamp
        data.append(UInt8(timestamp >> 24))
        data.append(UInt8((timestamp >> 16) & 0xFF))
        data.append(UInt8((timestamp >> 8) & 0xFF))
        data.append(UInt8(timestamp & 0xFF))
        // Bytes 8-11: SSRC
        data.append(UInt8(ssrc >> 24))
        data.append(UInt8((ssrc >> 16) & 0xFF))
        data.append(UInt8((ssrc >> 8) & 0xFF))
        data.append(UInt8(ssrc & 0xFF))
        return data
    }

    static func decode(from data: Data) -> RTPHeader? {
        guard data.count >= RTPHeader.payloadOffset else { return nil }

        let version = (data[0] >> 6) & 0x03
        guard version == 2 else { return nil }

        let padding = (data[0] & 0x20) != 0
        guard let payloadType = RTPPayloadType(rawValue: data[1] & 0x7F) else { return nil }
        let sequenceNumber = UInt16(data[2]) << 8 | UInt16(data[3])
        let timestamp = UInt32(data[4]) << 24 | UInt32(data[5]) << 16 | UInt32(data[6]) << 8 | UInt32(data[7])
        let ssrc = UInt32(data[8]) << 24 | UInt32(data[9]) << 16 | UInt32(data[10]) << 8 | UInt32(data[11])

        let header = RTPHeader(
            payloadType: payloadType,
            sequenceNumber: sequenceNumber,
            timestamp: timestamp,
            ssrc: ssrc,
            padding: padding
        )
        return header
    }
}
