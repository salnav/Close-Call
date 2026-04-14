//
//  Contact.swift
//  Close Call
//
//  Created by Salman Navroz on 1/26/26.
//

import WiFiAware
import Foundation

struct Contact: Identifiable, Hashable {
    let device: WAPairedDevice
    var name: String
    var avatarColorIndex: Int
    let callRecords: [CallRecord]

    var id: UInt64 { device.id }
    var lastCall: CallRecord? { callRecords.first }

    init(device: WAPairedDevice, contactData: ContactData? = nil) {
        self.device = device
        self.name = contactData?.customName ?? device.presentableName
        self.avatarColorIndex = contactData?.avatarColorIndex ?? 0
        self.callRecords = contactData?.callRecords
            .sorted { $0.startTime > $1.startTime }
            .map { CallRecord($0) } ?? []
    }
}
