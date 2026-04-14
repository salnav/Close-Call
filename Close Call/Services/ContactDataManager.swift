//
//  ContactDataManager.swift
//  Close Call
//
//  Created by Salman Navroz on 1/22/26.
//

import SwiftData
import OSLog

@MainActor
final class ContactDataManager {
    private enum DataManagerState {
        case uninitialized
        case initialized(ModelContainer, ModelContext)
        case failed(Error)
    }

    static let shared = ContactDataManager()
    private var state: DataManagerState = .uninitialized

    private init() {
        do {
            let configuration = ModelConfiguration()
            let container = try ModelContainer(
                for: ContactData.self, CallRecordData.self,
                configurations: configuration
            )
            state = .initialized(container, container.mainContext)
        } catch {
            Logger.data.error("Failed to initialize model container: \(error)")
            state = .failed(error)
        }
    }

    func getContactData(for id: UInt64) -> ContactData? {
        guard case let .initialized(_, modelContext) = state else { return nil }
        let descriptor = FetchDescriptor<ContactData>(
            predicate: #Predicate { $0.id == id }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            return existing
        }
        let contactData = createNewContactData(for: id)
        modelContext.insert(contactData)
        save()
        return contactData
    }

    private func createNewContactData(for id: UInt64) -> ContactData {
        let colorIndex = getRandomColorIndex()
        let newData = ContactData(id: id, avatarColorIndex: colorIndex)
        return newData
    }

    func saveCustomName(_ name: String?, for id: UInt64) {
        guard let contactData = getContactData(for: id) else { return }
        contactData.customName = name
        save()
    }

    func saveCallRecord(callID: UUID, deviceId: UInt64, isOutgoing: Bool) {
        guard let contactData = getContactData(for: deviceId) else { return }
        let record = CallRecordData(id: callID, isOutgoing: isOutgoing, startTime: Date())
        contactData.callRecords.append(record)
        save()
    }

    func markCallConnected(callID: UUID) {
        guard let record = getCallRecord(callID: callID) else { return }
        record.connectedTime = Date()
        save()
    }

    func endCallRecord(callID: UUID) {
        guard let record = getCallRecord(callID: callID) else { return }
        record.endTime = Date()
        save()
    }

    private func getCallRecord(callID: UUID) -> CallRecordData? {
        guard case let .initialized(_, modelContext) = state else { return nil }
        let descriptor = FetchDescriptor<CallRecordData>(
            predicate: #Predicate { $0.id == callID }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func getRandomColorIndex() -> Int {
        Int.random(in: 0..<Constants.Contacts.avatarColors.count)
    }

    private func save() {
        guard case let .initialized(_, modelContext) = state else { return }
        do {
            try modelContext.save()
        } catch {
            Logger.data.error("Failed to save: \(error)")
        }
    }
}
