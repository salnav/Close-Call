//
//  EncryptionSession.swift
//  Close Call
//
//  Created by Salman Navroz on 4/4/26.
//

import Foundation
import CryptoKit

final class EncryptionSession {
    enum EncryptionSessionError: Error {
        case noSymmetricKey
        case nilData
    }

    private let privateKey: P256.KeyAgreement.PrivateKey
    private var symmetricKey: SymmetricKey?

    var publicKeyData: Data {
        privateKey.publicKey.rawRepresentation
    }

    init() {
        self.privateKey = P256.KeyAgreement.PrivateKey()
    }

    func deriveKey(from peerKeyData: Data) throws {
        let peerKey = try P256.KeyAgreement.PublicKey(rawRepresentation: peerKeyData)
        let sharedKey = try privateKey.sharedSecretFromKeyAgreement(with: peerKey)
        self.symmetricKey = sharedKey.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data("CloseCall".utf8),
            outputByteCount: 32
        )
    }

    func encrypt(_ data: Data) throws -> Data {
        guard let symmetricKey else {
            throw EncryptionSessionError.noSymmetricKey
        }
        guard let encryptedData = try AES.GCM.seal(data, using: symmetricKey).combined else {
            throw EncryptionSessionError.nilData
        }
        return encryptedData
    }

    func decrypt(_ data: Data) throws -> Data {
        guard let symmetricKey else {
            throw EncryptionSessionError.noSymmetricKey
        }
        let box = try AES.GCM.SealedBox(combined: data)
        let decryptedData = try AES.GCM.open(box, using: symmetricKey)
        return decryptedData
    }
}
