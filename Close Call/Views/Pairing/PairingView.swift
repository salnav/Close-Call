//
//  PairingView.swift
//  Close Call
//
//  Created by Salman Navroz on 11/10/25.
//

import SwiftUI
import DeviceDiscoveryUI
import WiFiAware

struct PairingView: View {
    @Environment(\.colorScheme) var colorScheme

    @State private var showInstructions = false
    @State private var wifiAwareAvailable = true
    private let unavailableMessage =
            """
            Wi-Fi Aware is not available on your device. \
            Please try again later or update to the newest version of iOS.
            """

    var body: some View {
        ZStack {
            background()
            if wifiAwareAvailable {
                pairingView()
            } else {
                errorView
            }
        }
    }

    @ViewBuilder
    private func background() -> some View {
        if colorScheme == .dark {
            LinearGradient(
                colors: [
                    Color(.systemBackground),
                    Color(.secondarySystemBackground)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            .ignoresSafeArea()
        } else {
            Color.gray.opacity(0.1)
                .ignoresSafeArea()
        }
    }

    var errorView: some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.orange)
            Text("Wi-Fi Aware Unavailable")
                .font(.title.bold())
            Text(unavailableMessage)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    @ViewBuilder
    private func pairingView() -> some View {
        VStack(spacing: 32) {
            header()
            VStack(spacing: 24) {
                firstPersonPairingButton()
                HStack {
                    divider()
                    Text("OR")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                    divider()
                }
                .padding(.horizontal)
                secondPersonPairingButton()
            }
            Spacer()
        }
        .padding(.bottom, 40)
        .sheet(isPresented: $showInstructions) {
            InstructionsSheet()
        }
    }

    @ViewBuilder
    private func divider() -> some View {
        Rectangle()
            .fill(.secondary.opacity(0.3))
            .frame(height: 1)
    }

    @ViewBuilder
    private func header() -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wave.3.right.circle.fill")
                .font(.system(size: 60))
                .foregroundStyle(.blue)
            Text("Pair Devices")
                .font(.largeTitle)
                .bold()
            Text("Connect with a nearby peer")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            instructionsButton()
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private func instructionsButton() -> some View {
        Button {
            showInstructions = true
        } label: {
            Label("How to Pair", systemImage: "questionmark.circle")
                .font(.subheadline)
                .foregroundStyle(.blue)
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func firstPersonPairingButton() -> some View {
        VStack(spacing: 16) {
            DevicePairingView(listenerProvider) {
                firstPersonPairingLabel()
            } fallback: {
                Task {
                    await MainActor.run {
                        wifiAwareAvailable = false
                    }
                }
                return AnyView(EmptyView())
            }
        }
        .padding(20)
        .padding(.horizontal)
    }

    private var listenerProvider: ListenerProvider {
        .wifiAware(
            .connecting(
                to: .closeCallService,
                from: .userSpecifiedDevices
            )
        )
    }

    @ViewBuilder
    private func firstPersonPairingLabel() -> some View {
        personButtonLabel(
            iconName: "antenna.radiowaves.left.and.right",
            iconColor: .blue,
            text: "Person 1: Tap This Button"
        )
    }

    @ViewBuilder
    private func secondPersonPairingButton() -> some View {
        VStack(spacing: 16) {
            DevicePicker(browserProvider) { _ in
            } label: {
                secondPersonPairingLabel()
            } fallback: {
                wifiAwareAvailable = false
                return AnyView(EmptyView())
            }
        }
        .padding(20)
        .padding(.horizontal)
    }

    private var browserProvider: WASubscriberBrowser {
        .wifiAware(
            .connecting(
                to: .userSpecifiedDevices,
                from: .closeCallService
            )
        )
    }

    @ViewBuilder
    private func secondPersonPairingLabel() -> some View {
        personButtonLabel(
            iconName: "plus.circle.fill",
            iconColor: .purple,
            text: "Person 2: Tap This Button"
        )
    }

    @ViewBuilder
    private func personButtonLabel(iconName: String, iconColor: Color, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: iconName)
                .font(.system(size: 32))
                .foregroundStyle(iconColor)
            Text(text)
                .font(.headline)
                .foregroundStyle(iconColor)
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(iconColor)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .glassEffect(.regular.tint(iconColor.opacity(0.1)), in: .rect(cornerRadius: 12))
    }
}

#Preview {
    PairingView()
}
