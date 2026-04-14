//
//  RTPSequenceNumberGenerator.swift
//  Close Call
//
//  Created by Salman Navroz on 11/29/25.
//

import Foundation

actor RTPSequenceNumberGenerator {
    private var sequenceNumber: UInt16 = UInt16.random(in: 0...UInt16.max)

    func next() -> UInt16 {
        let current = sequenceNumber
        sequenceNumber = sequenceNumber &+ 1
        return current
    }
}
