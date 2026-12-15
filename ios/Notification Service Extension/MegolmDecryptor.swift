//
//  MegolmDecryptor.swift
//  Notification Service Extension
//
//  Messenger: entschlüsselt m.megolm.v1.aes-sha2 in der Extension.
//
//  Die Krypto macht vodozemac selbst: die App bringt es als
//  flutter_vodozemac.framework mit, und das enthält `ios_decrypt_event`
//  (Unpickle der Inbound-Sitzung, Ratchet bis zum Nachrichtenindex vorrücken,
//  MAC und Signatur prüfen, AES-256-CBC). Die Extension lädt die Bibliothek wie
//  sqlcipher per dlopen aus dem App-Bundle. Der Ratchet wird nur im Speicher
//  vorgerückt; die Datenbank bleibt unverändert.
//

import Foundation

#if canImport(VodozemacFFI)
import VodozemacFFI
#endif

final class MegolmDecryptor {

    enum Failure: Error {
        case libraryNotLoaded
        case symbolNotFound(String)
        /// vodozemac hat abgelehnt (falsches Pickle-Format, unbekannter Index …).
        case rejected
        case invalidPlaintext
    }

    private typealias DecryptFn = @convention(c) (
        UnsafePointer<CChar>?, UnsafePointer<UInt8>?, UnsafePointer<CChar>?
    ) -> IOSDecryptResult
    private typealias FreeResultFn = @convention(c) (IOSDecryptResult) -> Void

    private let handle: UnsafeMutableRawPointer
    private let decryptFn: DecryptFn
    private let freeResultFn: FreeResultFn

    init(libraryPath: String) throws {
        guard let handle = dlopen(libraryPath, RTLD_NOW) else {
            throw Failure.libraryNotLoaded
        }
        self.handle = handle
        guard let decrypt = dlsym(handle, "ios_decrypt_event") else {
            throw Failure.symbolNotFound("ios_decrypt_event")
        }
        guard let free = dlsym(handle, "ios_free_result") else {
            throw Failure.symbolNotFound("ios_free_result")
        }
        decryptFn = unsafeBitCast(decrypt, to: DecryptFn.self)
        freeResultFn = unsafeBitCast(free, to: FreeResultFn.self)
    }

    /// Die Bibliothek aus dem Bundle der App (Runner.app/Frameworks).
    static func fromAppBundle() throws -> MegolmDecryptor {
        let appUrl = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let libUrl = appUrl.appendingPathComponent(
            "Frameworks/flutter_vodozemac.framework/flutter_vodozemac"
        )
        return try MegolmDecryptor(libraryPath: libUrl.path)
    }

    /// Schlüssel, mit dem das matrix-SDK Inbound-Sitzungen pickelt:
    /// `userId.toPickleKey()` (lib/encryption/utils/pickle_key.dart) nimmt die
    /// UTF-16-Codeeinheiten als Bytes (unteres Byte) und füllt mit Nullen auf
    /// 32 Bytes auf bzw. schneidet ab.
    static func pickleKey(userId: String) -> [UInt8] {
        var bytes = userId.utf16.prefix(32).map { UInt8(truncatingIfNeeded: $0) }
        bytes.append(contentsOf: [UInt8](repeating: 0, count: 32 - bytes.count))
        return bytes
    }

    /// Entschlüsselt `ciphertext` (Base64, wie im Event-Inhalt) mit der
    /// gepickelten Inbound-Sitzung und gibt den Klartext (Event-JSON) zurück.
    func decrypt(pickle: String, pickleKey: [UInt8], ciphertext: String) throws -> String {
        precondition(pickleKey.count == 32)
        let result = pickleKey.withUnsafeBufferPointer { key in
            decryptFn(pickle, key.baseAddress, ciphertext)
        }
        defer { freeResultFn(result) }
        guard result.error == nil, let plaintext = result.plaintext else {
            throw Failure.rejected
        }
        return String(cString: plaintext)
    }

    /// Entschlüsselt ein `m.room.encrypted`-Event und prüft, dass der Klartext
    /// zum Raum gehört (wie das SDK).
    func decryptEvent(
        content: [String: Any],
        roomId: String,
        session: StoredMegolmSession,
        userId: String
    ) throws -> MatrixEventPayload {
        guard let ciphertext = content["ciphertext"] as? String else {
            throw Failure.invalidPlaintext
        }
        let plaintext = try decrypt(
            pickle: session.pickle,
            pickleKey: Self.pickleKey(userId: userId),
            ciphertext: ciphertext
        )
        guard let json = try? JSONSerialization.jsonObject(with: Data(plaintext.utf8))
                as? [String: Any],
            let type = json["type"] as? String,
            let decryptedContent = json["content"] as? [String: Any]
        else {
            throw Failure.invalidPlaintext
        }
        if let plainRoomId = json["room_id"] as? String, plainRoomId != roomId {
            throw Failure.invalidPlaintext
        }
        return MatrixEventPayload(type: type, content: decryptedContent)
    }
}

/// Eine Zeile aus `box_inbound_group_session` (StoredInboundGroupSession im SDK).
struct StoredMegolmSession {
    let roomId: String
    let sessionId: String
    let pickle: String

    /// Wert der Spalte `v` (JSON), Schlüssel ist die Session-ID.
    init?(json: String) {
        guard let map = try? JSONSerialization.jsonObject(with: Data(json.utf8))
                as? [String: Any],
            let roomId = map["room_id"] as? String,
            let sessionId = map["session_id"] as? String,
            let pickle = map["pickle"] as? String
        else { return nil }
        self.roomId = roomId
        self.sessionId = sessionId
        self.pickle = pickle
    }
}

/// Typ und Inhalt eines (entschlüsselten) Events.
struct MatrixEventPayload {
    let type: String
    let content: [String: Any]
}
