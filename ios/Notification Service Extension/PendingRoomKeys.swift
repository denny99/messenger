//
//  PendingRoomKeys.swift
//  Notification Service Extension
//
//  Den Schlüssel für einen neuen Chat (oder nach einem Schlüsselwechsel)
//  schickt der Absender als Olm-verschlüsselte To-Device-Nachricht, die nur
//  die laufende App abholt. Fehlt er in der Datenbank, schaut die Extension
//  selbst nach: /sync ab dem Stand der App, nur To-Device, ohne den neuen
//  Stand zu übernehmen. Synapse löscht To-Device-Nachrichten erst, wenn ein
//  Sync mit einem späteren `since` kommt; die App bekommt also dieselben
//  Nachrichten danach ganz normal. Konto und Olm-Sitzungen werden nur im
//  Speicher benutzt und nie zurückgeschrieben (ios/NotificationCrypto).
//

import Foundation

enum PendingRoomKeys {

    enum Failure: Error { case noSyncToken, noAccount, notFound, olm(String), megolm(String) }

    /// Sucht unter den ausstehenden To-Device-Nachrichten den Raumschlüssel
    /// zu `sessionId` und entschlüsselt damit `ciphertext`.
    static func decrypt(
        ciphertext: String,
        roomId: String,
        sessionId: String,
        userId: String,
        database: SqlCipherDatabase,
        client: MatrixPushClient
    ) async throws -> String {
        guard let since = try database.scalar(
                query: "SELECT v FROM box_client WHERE k=?", args: ["prev_batch"]
            ), !since.isEmpty
        else { throw Failure.noSyncToken }
        guard let account = try database.scalar(
                query: "SELECT v FROM box_client WHERE k=?", args: ["olm_account"]
            ), !account.isEmpty
        else { throw Failure.noAccount }

        let messages = try await client.pendingToDevice(since: since)
        var lastError: Failure = .notFound
        for message in messages where message["type"] as? String == "m.room.encrypted" {
            guard let content = message["content"] as? [String: Any],
                content["algorithm"] as? String == "m.olm.v1.curve25519-aes-sha2",
                let senderKey = content["sender_key"] as? String,
                let ciphertexts = content["ciphertext"] as? [String: Any],
                // Nur unser Gerät steht darin.
                let entry = ciphertexts.values.first as? [String: Any],
                let type = entry["type"] as? Int,
                let body = entry["body"] as? String
            else { continue }

            let plaintext: String
            do {
                plaintext = try olmDecrypt(
                    account: account,
                    sessions: storedOlmSessions(database: database, senderKey: senderKey),
                    userId: userId,
                    senderKey: senderKey,
                    type: type,
                    body: body
                )
            } catch let error as Failure {
                lastError = error
                continue
            }

            guard let json = try? JSONSerialization.jsonObject(with: Data(plaintext.utf8))
                    as? [String: Any],
                ["m.room_key", "m.forwarded_room_key"].contains(json["type"] as? String),
                json["recipient"] as? String ?? userId == userId,
                let keyContent = json["content"] as? [String: Any],
                keyContent["room_id"] as? String == roomId,
                keyContent["session_id"] as? String == sessionId,
                let sessionKey = keyContent["session_key"] as? String
            else { continue }

            return try megolmDecrypt(sessionKey: sessionKey, ciphertext: ciphertext)
        }
        throw lastError
    }

    /// Gepickelte Olm-Sitzungen zu einem Absenderschlüssel aus
    /// `box_olm_session` (Wert: Map Session-ID → {pickle, …}).
    private static func storedOlmSessions(database: SqlCipherDatabase, senderKey: String) -> [String] {
        guard let json = try? database.scalar(
                query: "SELECT v FROM box_olm_session WHERE k=?", args: [senderKey]
            ),
            let map = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        else { return [] }
        return map.values
            .compactMap { $0 as? [String: Any] }
            .sorted { ($0["last_received"] as? Int ?? 0) > ($1["last_received"] as? Int ?? 0) }
            .compactMap { $0["pickle"] as? String }
    }

    private static func olmDecrypt(
        account: String, sessions: [String], userId: String, senderKey: String, type: Int, body: String
    ) throws -> String {
        let sessionsJson = (try? JSONSerialization.data(withJSONObject: sessions))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return try take(
            nc_olm_decrypt(account, sessionsJson, userId, senderKey, UInt32(type), body),
            failure: Failure.olm
        )
    }

    private static func megolmDecrypt(sessionKey: String, ciphertext: String) throws -> String {
        try take(nc_megolm_decrypt(sessionKey, ciphertext), failure: Failure.megolm)
    }

    private static func take(_ result: NcResult, failure: (String) -> Failure) throws -> String {
        defer { nc_free_result(result) }
        if let plaintext = result.plaintext { return String(cString: plaintext) }
        throw failure(result.error.map { String(cString: $0) } ?? "unbekannt")
    }
}
