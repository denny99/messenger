import Foundation
import XCTest

@testable import NotificationCore

/// Testvektoren aus Tools/generate_vectors_test.dart: eine Megolm-Sitzung,
/// gepickelt wie im matrix-SDK (Schlüssel = User-ID), und drei damit
/// verschlüsselte Nachrichten (Index 0, 1, 2).
final class MegolmDecryptorTests: XCTestCase {

    struct Vectors: Decodable {
        struct Message: Decodable {
            let message_index: Int
            let ciphertext: String
        }
        let user_id: String
        let room_id: String
        let session_id: String
        let pickle: String
        let messages: [Message]
    }

    static var libraryPath: String {
        if let path = ProcessInfo.processInfo.environment["VODOZEMAC_DYLIB"] { return path }
        // Seit flutter_vodozemac 0.10 liegt keine fertige macOS-Bibliothek mehr
        // im pub-Cache; der Mac-Build (Codemap) legt sie hier ab.
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return repo.appendingPathComponent(
            "build/macos/dd-release/Build/Products/Release/libflutter_vodozemac.dylib"
        ).path
    }

    var vectors: Vectors!
    var decryptor: MegolmDecryptor!

    override func setUpWithError() throws {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "megolm_vectors", withExtension: "json", subdirectory: "Fixtures")
        )
        vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
        decryptor = try MegolmDecryptor(libraryPath: Self.libraryPath)
    }

    func testPickleKeyMatchesDartToPickleKey() {
        let key = MegolmDecryptor.pickleKey(userId: "@denny:example.org")
        XCTAssertEqual(key.count, 32)
        XCTAssertEqual(Array(key.prefix(18)), Array("@denny:example.org".utf8))
        XCTAssertEqual(Array(key.suffix(14)), [UInt8](repeating: 0, count: 14))

        let long = String(repeating: "a", count: 40)
        XCTAssertEqual(MegolmDecryptor.pickleKey(userId: long), [UInt8](repeating: 0x61, count: 32))
    }

    func testDecryptsFirstMessage() throws {
        let plaintext = try decryptor.decrypt(
            pickle: vectors.pickle,
            pickleKey: MegolmDecryptor.pickleKey(userId: vectors.user_id),
            ciphertext: vectors.messages[0].ciphertext
        )
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(plaintext.utf8)) as? [String: Any]
        )
        XCTAssertEqual(json["type"] as? String, "m.room.message")
        XCTAssertEqual(json["room_id"] as? String, vectors.room_id)
        let content = try XCTUnwrap(json["content"] as? [String: Any])
        XCTAssertEqual(content["body"] as? String, "Hallo Denny, kommst du heute? 🍕")
    }

    /// Die Sitzung ist bei Index 0 gepickelt; Index 2 heißt, den Ratchet im
    /// Speicher vorzurücken.
    func testAdvancesRatchetToLaterIndex() throws {
        let session = try XCTUnwrap(StoredMegolmSession(json: storedSessionJson()))
        let payload = try decryptor.decryptEvent(
            content: encryptedContent(index: 2),
            roomId: vectors.room_id,
            session: session,
            userId: vectors.user_id
        )
        XCTAssertEqual(payload.type, "m.room.message")
        XCTAssertEqual(payload.content["msgtype"] as? String, "m.audio")
        XCTAssertEqual(
            NotificationText.body(for: payload, senderName: "Marvin", isDirect: false),
            "Marvin: 🎤 Sprachnachricht"
        )
    }

    /// Dieselbe Sitzung kann mehrfach (je Mitteilung) entpickelt werden: es wird
    /// nichts zurückgeschrieben.
    func testPickleIsReusable() throws {
        let session = try XCTUnwrap(StoredMegolmSession(json: storedSessionJson()))
        for index in [1, 0, 2, 1] {
            XCTAssertNoThrow(
                try decryptor.decryptEvent(
                    content: encryptedContent(index: index), roomId: vectors.room_id,
                    session: session, userId: vectors.user_id
                )
            )
        }
    }

    func testWrongPickleKeyFails() {
        XCTAssertThrowsError(
            try decryptor.decrypt(
                pickle: vectors.pickle,
                pickleKey: MegolmDecryptor.pickleKey(userId: "@jemand:example.org"),
                ciphertext: vectors.messages[0].ciphertext
            )
        )
    }

    func testTamperedCiphertextFails() {
        var ciphertext = Array(vectors.messages[1].ciphertext)
        let middle = ciphertext.count / 2
        ciphertext[middle] = ciphertext[middle] == "A" ? "B" : "A"
        XCTAssertThrowsError(
            try decryptor.decrypt(
                pickle: vectors.pickle,
                pickleKey: MegolmDecryptor.pickleKey(userId: vectors.user_id),
                ciphertext: String(ciphertext)
            )
        )
    }

    func testRejectsPlaintextFromOtherRoom() throws {
        let session = try XCTUnwrap(StoredMegolmSession(json: storedSessionJson()))
        XCTAssertThrowsError(
            try decryptor.decryptEvent(
                content: encryptedContent(index: 0), roomId: "!anderer:example.org",
                session: session, userId: vectors.user_id
            )
        )
    }

    func testStoredSessionParsesDatabaseRow() throws {
        let session = try XCTUnwrap(StoredMegolmSession(json: storedSessionJson()))
        XCTAssertEqual(session.sessionId, vectors.session_id)
        XCTAssertEqual(session.roomId, vectors.room_id)
        XCTAssertNil(StoredMegolmSession(json: "{}"))
    }

    /// Wert von `box_inbound_group_session.v` wie StoredInboundGroupSession.toJson.
    private func storedSessionJson() throws -> String {
        let row: [String: Any] = [
            "room_id": vectors.room_id,
            "session_id": vectors.session_id,
            "pickle": vectors.pickle,
            "content": "{}",
            "indexes": "{}",
            "allowed_at_index": "{}",
            "sender_key": "senderkey",
            "sender_claimed_keys": "{}",
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: row), as: UTF8.self)
    }

    private func encryptedContent(index: Int) -> [String: Any] {
        [
            "algorithm": "m.megolm.v1.aes-sha2",
            "ciphertext": vectors.messages[index].ciphertext,
            "session_id": vectors.session_id,
            "sender_key": "senderkey",
            "device_id": "BRIDGE",
        ]
    }
}
