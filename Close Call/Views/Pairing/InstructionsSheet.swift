//
//  InstructionsSheet.swift
//  Close Call
//
//  Created by Salman Navroz on 1/27/26.
//

import SwiftUI

struct InstructionsSheet: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How to Pair")
                            .font(.title.bold())
                        Text("Follow these simple steps to connect two devices")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    InstructionStep(
                        number: "1",
                        title: "Person 1 Taps Top Button",
                        description: "Tap the blue 'Waiting for peers' button to become discoverable",
                        icon: "antenna.radiowaves.left.and.right"
                    )

                    InstructionStep(
                        number: "2",
                        title: "Person 2 Taps Bottom Button",
                        description: "Tap the purple 'Find Nearby Peer' button to discover Person 1",
                        icon: "plus.circle.fill"
                    )

                    InstructionStep(
                        number: "3",
                        title: "Select to Pair",
                        description: "Person 2 picks Person 1's device from the list that appears",
                        icon: "checkmark.circle.fill"
                    )
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct InstructionStep: View {
    let number: String
    let title: String
    let description: String
    let icon: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle()
                    .fill(.blue.opacity(0.15))
                    .frame(width: 40, height: 40)
                Text(number)
                    .font(.headline.bold())
                    .foregroundStyle(.blue)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.subheadline.bold())
                    Image(systemName: icon)
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
