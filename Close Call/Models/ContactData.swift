//
//  ContactData.swift
//  Close Call
//
//  Created by Salman Navroz on 1/26/26.
//

import Foundation
import SwiftData
import WiFiAware

@Model
final class ContactData {
    var id: UInt64
    var customName: String?
    var avatarColorIndex: Int

    @Relationship(deleteRule: .cascade, inverse: \CallRecordData.contact)
    var callRecords: [CallRecordData] = []

    init(id: UInt64, customName: String? = nil, avatarColorIndex: Int) {
        self.id = id
        self.customName = customName
        self.avatarColorIndex = avatarColorIndex
    }
}
