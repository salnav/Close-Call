//
//  ContactsView.swift
//  Close Call
//
//  Created by Salman Navroz on 12/21/25.
//

import SwiftUI

struct ContactsView: View {
    @Environment(CallCoordinator.self) private var callCoordinator: CallCoordinator
    @Environment(\.colorScheme) var colorScheme

    @State private var viewModel = ContactsViewModel()

    var body: some View {
        NavigationStack {
            ZStack {
                background()
                contactsView()
            }
            .navigationTitle("Contacts")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: Contact.self, destination: { contact in
                CallHistoryView(contact: contact)
            })
            .toolbar { pairingToolbarItem() }
            .task { await viewModel.fetchContacts() }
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

    @ViewBuilder
    private func contactsView() -> some View {
        ScrollView {
            Group {
                if Constants.Video.isIPad {
                    iPadContactsView()
                } else {
                    iPhoneContactsView()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
    }

    @ViewBuilder
    private func iPadContactsView() -> some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ], spacing: 16) {
            contactsListView()
        }
    }

    @ViewBuilder
    private func iPhoneContactsView() -> some View {
        LazyVStack(spacing: 16) {
            contactsListView()
        }
    }

    @ViewBuilder
    private func contactsListView() -> some View {
        if viewModel.isLoading {
            ProgressView()
        } else if viewModel.contacts.isEmpty {
            emptyStateView()
        } else {
            ForEach($viewModel.contacts, id: \.id) { $contact in
                NavigationLink(value: contact) {
                    contactCard(contact: $contact)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func emptyStateView() -> some View {
        VStack(spacing: 20) {
            Image(systemName: "person.2.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.blue)
            VStack(spacing: 8) {
                Text("No Contacts Yet")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text("Tap the + button to pair with a device")
                    .font(.system(size: 16, weight: .regular, design: .rounded))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func contactCard(contact: Binding<Contact>) -> some View {
        HStack(spacing: 18) {
            avatarIcon(contact)
            contactInfoView(contact)
            Spacer()
            callButton(contact)
        }
        .padding(.leading, 10)
        .padding([.trailing, .bottom, .top], 20)
        .clipShape(.rect(cornerRadius: 24))
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    @ViewBuilder
    private func avatarIcon(_ contact: Binding<Contact>) -> some View {
        let name = contact.name.wrappedValue
        ZStack {
            Circle()
                .fill(color(for: contact.wrappedValue))
                .frame(width: 60, height: 60)
            Text(initials(from: name))
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
    }

    @ViewBuilder
    private func contactInfoView(_ contact: Binding<Contact>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Name", text: contact.name)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundColor(.primary)
                .submitLabel(.done)
                .onChange(of: contact.name.wrappedValue) {
                    let name = contact.name.wrappedValue
                    if name.count > 50 {
                        contact.name.wrappedValue = String(name.prefix(50))
                    }
                }
                .onSubmit {
                    viewModel.saveName(contact.name.wrappedValue, for: contact.wrappedValue.id)
                }
            HStack(spacing: 4) {
                if let lastCall = contact.wrappedValue.lastCall {
                    TimelineView(.everyMinute) { _ in
                        Text(formatLastCalledTime(from: lastCall))
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func callButton(_ contact: Binding<Contact>) -> some View {
        Menu {
            videoCallMenuButton(contact: contact)
            audioCallMenuButton(contact: contact)
        } label: {
            ZStack {
                Circle()
                    .fill(.blue)
                    .frame(width: 50, height: 50)
                Image(systemName: "video.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
    }

    private func videoCallMenuButton(contact: Binding<Contact>) -> some View {
        Button {
            startCall(to: contact, mode: .video)
        } label: {
            Label("Video Call", systemImage: "video.fill")
        }
    }

    private func audioCallMenuButton(contact: Binding<Contact>) -> some View {
        Button {
            startCall(to: contact, mode: .audio)
        } label: {
            Label("Audio Call", systemImage: "phone.fill")
        }
    }

    private func startCall(to contact: Binding<Contact>, mode: StreamingMode) {
        callCoordinator.startOutgoingCall(
            to: contact.wrappedValue.device,
            peerName: contact.wrappedValue.name,
            mode: mode
        )
    }

    @ToolbarContentBuilder
    private func pairingToolbarItem() -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink {
                PairingView()
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.blue)
            }
        }
        .sharedBackgroundVisibility(.hidden)
    }

    // MARK: - Avatar Icon Helpers

    private func color(for contact: Contact) -> Color {
        let index = contact.avatarColorIndex
        return Constants.Contacts.avatarColors[index]
    }

    private func initials(from name: String) -> String {
        let components = name.split(separator: " ")
        if components.count >= 2 {
            return String(components[0].prefix(1) + components[1].prefix(1)).uppercased()
        } else {
            return String(name.prefix(1)).uppercased()
        }
    }

    // MARK: - ContactInfo Helpers

    private func formatLastCalledTime(from record: CallRecord) -> String {
        let timeAgo = formatTimeAgo(from: record.startTime)
        let direction = record.isOutgoing ? "↗" : "↙"
        return "\(direction) \(timeAgo)"
    }

    private func formatTimeAgo(from date: Date) -> String {
        let now = Date()
        let timeInterval = now.timeIntervalSince(date)

        if timeInterval < 60 {
            return "Just now"
        } else if timeInterval < 3600 {
            let minutes = Int(timeInterval / 60)
            return "\(minutes)m ago"
        } else if timeInterval < 86400 {
            let hours = Int(timeInterval / 3600)
            return "\(hours)h ago"
        } else {
            let days = Int(timeInterval / 86400)
            if days == 1 {
                return "Yesterday"
            } else if days < 7 {
                return "\(days)d ago"
            } else {
                let formatter = DateFormatter()
                formatter.dateStyle = .short
                formatter.timeStyle = .none
                return formatter.string(from: date)
            }
        }
    }
}

#Preview {
    ContactsView()
}
