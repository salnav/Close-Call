//
//  RTPCoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/29/25.
//

import Foundation
import Network

// MARK: - RTP Packet Message Type

struct RTPPacket: Codable, Equatable {
    let data: Data

    init(data: Data) {
        self.data = data
    }

    // Codable implementation
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.data = try container.decode(Data.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(data)
    }
}

// MARK: - RTP Coder

struct RTPCoder: NetworkCoder {
    private enum RTPCoderError: Error {
        case castError
        case unexpectedType
        case typeConversionError
    }

    struct Encoder: NetworkEncoder {
        func encode<T>(_ message: T) throws -> Data where T: Encodable {
            guard let rtpPacket = message as? RTPPacket else {
                throw RTPCoderError.castError
            }
            return rtpPacket.data
        }
    }

    struct Decoder: NetworkDecoder {
        func decode<T>(_ type: T.Type, from data: Data) throws -> T where T: Decodable {
            guard type == RTPPacket.self else {
                throw RTPCoderError.unexpectedType
            }
            let packet = RTPPacket(data: data)
            guard let result = packet as? T else {
                throw RTPCoderError.typeConversionError
            }
            return result
        }
    }

    func makeEncoder() -> Encoder {
        Encoder()
    }

    func makeDecoder() -> Decoder {
        Decoder()
    }
}
