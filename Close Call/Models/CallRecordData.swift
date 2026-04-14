//
//  CallRecordData.swift
//  Close Call
//
//  Created by Salman Navroz on 2/2/26.
//

import Foundation
import SwiftData

@Model
final class CallRecordData {
    var id: UUID
    var isOutgoing: Bool
    var startTime: Date
    var connectedTime: Date?
    var endTime: Date?
    var contact: ContactData?

    init(id: UUID, isOutgoing: Bool, startTime: Date) {
        self.id = id
        self.isOutgoing = isOutgoing
        self.startTime = startTime
    }
}
