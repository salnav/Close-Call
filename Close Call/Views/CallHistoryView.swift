//
//  CallHistoryView.swift
//  Close Call
//
//  Created by Salman Navroz on 2/2/26.
//

import SwiftUI

struct CallHistoryView: View {
    let contact: Contact
    var body: some View {
        ZStack {
            Color(white: 0.06).ignoresSafeArea()
            if contact.callRecords.isEmpty {
                ContentUnavailableView(
                    "No Calls Yet",
                    systemImage: "phone.badge.plus",
                    description: Text("Your call history with \(contact.name) will appear here")
                )
            } else {
                List(contact.callRecords, id: \.id) { record in
                    CallRecordCell(callRecord: record)
                        .listRowBackground(Color(white: 0.11))
                        .listRowSeparatorTint(.gray)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(contact.name)
        .navigationSubtitle("Call History")
    }
}
