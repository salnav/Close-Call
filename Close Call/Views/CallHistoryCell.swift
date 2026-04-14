//
//  CallHistoryCell.swift
//  Close Call
//
//  Created by Salman Navroz on 2/2/26.
//

import SwiftUI

struct CallRecordCell: View {
    let callRecord: CallRecord

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading) {
                callDirection
                duration
            }
            Spacer()
            date
        }
    }

    @ViewBuilder
    private var callDirection: Text {
        Text(callRecord.isOutgoing ? "Outgoing Call" : "Incoming Call")
            .foregroundStyle(.white)
    }

    @ViewBuilder
    private var duration: Text {
        let durationString = durationString()
        Text(durationString)
            .foregroundStyle(.gray)
    }

    @ViewBuilder
    private var date: Text {
        let formattedDate = formattedDate(callRecord.startTime)
        Text(formattedDate)
            .foregroundStyle(.gray)
    }

    private func formattedDuration(_ duration: TimeInterval) -> String? {
        DateComponentsFormatter.callDuration.string(from: duration)
    }

    private func durationString() -> String {
        if callRecord.wasMissed {
            return "Missed"
        } else if let duration = callRecord.duration, let formattedDuration = formattedDuration(duration) {
            return formattedDuration
        } else {
            return ""
        }
    }

    private func formattedDate(_ date: Date) -> String {
        DateFormatter.callTimestamp.string(from: date)
    }
}

extension DateFormatter {
    fileprivate static let callTimestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d/yy • h:mm a"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()
}

extension DateComponentsFormatter {
    fileprivate static let callDuration: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .full
        return formatter
    }()
}
