//
//  RTPPayloadType.swift
//  Close Call
//
//  Created by Salman Navroz on 2/18/26.
//

enum RTPPayloadType: UInt8 {
    case video = 96
    case audio = 97
    case heartbeat = 98
    case handshake = 99
    case probe = 100
}
