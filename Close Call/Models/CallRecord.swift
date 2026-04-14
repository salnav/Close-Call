//
//  CallRecord.swift
//  Close Call
//
//  Created by Salman Navroz on 2/2/26.
//

import Foundation

struct CallRecord: Identifiable, Hashable {
    let id: UUID
    let isOutgoing: Bool
    let startTime: Date
    let duration: TimeInterval?
    let wasMissed: Bool

    init(_ callData: CallRecordData) {
        self.id = callData.id
        self.isOutgoing = callData.isOutgoing
        self.startTime = callData.startTime
        self.wasMissed = callData.connectedTime == nil
        guard let connectedTime = callData.connectedTime,
                let endTime = callData.endTime else {
            self.duration = nil
            return
        }
        self.duration = endTime.timeIntervalSince(connectedTime)
    }
}
