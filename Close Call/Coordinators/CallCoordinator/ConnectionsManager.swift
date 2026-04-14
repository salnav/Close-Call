//
//  ConnectionsManager.swift
//  Close Call
//
//  Created by Salman Navroz on 1/24/26.
//

import Network
import Foundation

@MainActor
class ConnectionsManager {
    private var connections: [UUID: EstablishedConnection] = [:]
    weak var delegate: ConnectionsManagerDelegate?

    func add(_ connection: EstablishedConnection) -> UUID {
        let id = UUID()
        connection.connection.onStateUpdate { [weak self] _, state in
            switch state {
            case .cancelled, .failed:
                Task { @MainActor in
                    self?.removeConnection(with: id)
                    self?.delegate?.connectionDidFail(id: id)
                }
            default:
                break
            }
        }
        connections[id] = connection
        return id
    }

    @discardableResult
    func removeConnection(with id: UUID) -> EstablishedConnection? {
        connections.removeValue(forKey: id)
    }

    func setDelegate(_ delegate: ConnectionsManagerDelegate) {
        self.delegate = delegate
    }
}

protocol ConnectionsManagerDelegate: AnyObject {
    @MainActor func connectionDidFail(id: UUID)
}
