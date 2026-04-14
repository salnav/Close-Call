//
//  ContactsViewModel.swift
//  Close Call
//
//  Created by Salman Navroz on 12/29/25.
//

import Foundation
import WiFiAware
import OSLog

@Observable
@MainActor
class ContactsViewModel {
    var contacts: [Contact] = []
    private(set) var isLoading: Bool = false

    func fetchContacts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            for try await updatedList in WAPairedDevice.allDevices {
                let pairedDevices = Array(updatedList.values)
                contacts = extractContacts(from: pairedDevices)
                isLoading = false
            }
        } catch {
            Logger.view.error("Error watching paired devices: \(error)")
        }
    }

    func saveName(_ name: String, for id: UInt64) {
        ContactDataManager.shared.saveCustomName(name, for: id)
    }

    private func extractContacts(from devices: [WAPairedDevice]) -> [Contact] {
        var contacts = [Contact]()
        for device in devices {
            let contact = extractContact(for: device)
            contacts.append(contact)
        }
        return sortedContactsByDate(contacts)
    }

    private func extractContact(for device: WAPairedDevice) -> Contact {
        let contactData = ContactDataManager.shared.getContactData(for: device.id)
        let contact = Contact(device: device, contactData: contactData)
        return contact
    }

    private func sortedContactsByDate(_ contacts: [Contact]) -> [Contact] {
        contacts.sorted { $0.lastCall?.startTime ?? .distantPast > $1.lastCall?.startTime ?? .distantPast }
    }
}
