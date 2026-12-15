//
//  NotificationService.swift
//  Notification Extension
//
//  Created by Christian Pauly on 26.08.25.
//

import Foundation
import UserNotifications
import os

class NotificationService: UNNotificationServiceExtension {

    // Messenger: die Mitteilung wird genau einmal ausgeliefert, entweder wenn
    // das Anreichern (Entschlüsseln, Namen vom Server) fertig ist oder kurz vor
    // Ablauf des Zeitbudgets mit dem bis dahin besten Stand.
    private let lock = NSLock()
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?
    private var delivered = false
    private var enrichTask: Task<Void, Never>?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler:
            @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        bestAttemptContent =
            (request.content.mutableCopy() as? UNMutableNotificationContent)

        guard let bestAttemptContent = bestAttemptContent else {
            contentHandler(request.content)
            return
        }

        // Messenger: Inhalt der Push-Nachricht nie loggen (keine Inhalte, keine Schlüssel).
        os_log("[FluffyChatPushHelper] New message received")

        // Check if notification contains room ID and event ID:
        guard let roomId = bestAttemptContent.userInfo["room_id"] as? String,
            let eventId = bestAttemptContent.userInfo["event_id"] as? String
        else {
            os_log("[FluffyChatPushHelper] Room ID or Event ID is missing!")
            let emptyContent = UNMutableNotificationContent()
            contentHandler(emptyContent)
            return
        }

        // Messenger: Antworten und „Als gelesen markieren“ in der Mitteilung
        // (Kategorie aus ios/Runner/AppDelegate.swift, NotificationReply).
        bestAttemptContent.categoryIdentifier = "message"

        // Set thread identifier and fallback body:
        bestAttemptContent.body = String(
            localized: "New message - open app to read",
            comment: "Default notification body"
        )

        // Messenger: der eigene Sygnal schickt `unread_count` als Zahl und
        // `client_name` aus dem default_payload des Pushers; push.fluffychat.im
        // schickte `counts` und `devices` als JSON-Strings.
        var unread = bestAttemptContent.userInfo["unread_count"] as? Int
        if unread == nil, let countsJson = bestAttemptContent.userInfo["counts"] as? String,
            let counts = try? JSONDecoder().decode(
                NotificationCounts.self,
                from: countsJson.data(using: .utf8)!
            )
        {
            unread = counts.unread
        }

        // Set badge and fallback title:
        bestAttemptContent.title = String(
            localized: "\(unread ?? 1) unread messages",
            comment: "Default notification title"
        )
        if let unread = unread {
            bestAttemptContent.badge = NSNumber(integerLiteral: unread)
        }

        // Fetch the client_name:
        var clientName = bestAttemptContent.userInfo["client_name"] as? String
        if clientName == nil,
            let devicesJson = bestAttemptContent.userInfo["devices"] as? String,
            let devices = try? JSONDecoder().decode(
                [NotificationDevice].self,
                from: devicesJson.data(using: .utf8)!
            )
        {
            clientName = devices.first?.data.client_name
        }
        guard let clientName = clientName else {
            bestAttemptContent.userInfo["error"] = "No client_name found in Push Notification!"
            logFailure("kein client_name")
            deliver()
            return
        }

        bestAttemptContent.threadIdentifier = "\(clientName)_\(roomId)"

        // Create database path:
        guard let containerPath = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: "group.com.deltastone.chat-dev"
            ) else {
                os_log("[FluffyChatPushHelper] Unable to get container path!")
                logFailure("App Group")
                deliver()
                return
        }
        let databasePath = containerPath.appendingPathComponent("\(clientName).sqlite").path

        // Open database:
        let database: SqlCipherDatabase
        do {
            database = try getDatabase(path: databasePath)
        } catch {
            os_log("[FluffyChatPushHelper] Unable to open database: %{public}@", type: .error, String(describing: error))
            logFailure("Datenbank \(type(of: error))")
            bestAttemptContent.userInfo["error"] = String(describing: error)
            deliver()
            return
        }

        // Get room name:
        var roomName = getRoomNameFromDatabase(
            database: database,
            roomId: roomId
        )
        var roomAvatarUrl = getRoomAvatarFromDatabase(database: database, roomId: roomId)
        // Messenger: Raum noch nicht in der Datenbank (z. B. neue Mail von
        // jemand Neuem): Name und Bild holt enrich() vom Server.
        var roomKnown = true

        // Fall back to room heroes if no explicit room name
        if roomName == nil || roomAvatarUrl == nil {
            if let heroes = getRoomheroesFromDatabase(
                database: database,
                roomId: roomId
            ) {
                if !heroes.isEmpty {
                    roomName =
                        roomName
                        ?? heroes.map { hero in
                            hero.content.displayname
                                ?? String(localized: "FluffyChat User")
                        }.joined(separator: ", ")
                    roomAvatarUrl = roomAvatarUrl ?? heroes.first?.content.avatar_url
                } else {
                    roomName = roomName ?? String(localized: "Empty chat")
                }
            } else {
                roomKnown = roomName != nil
                roomName = roomName ?? String(localized: "New chat")
            }
        }

        if let roomName = roomName {
            bestAttemptContent.title = roomName
            bestAttemptContent.userInfo["room_name"] = roomName
        }

        var hasAvatar = false
        if let roomAvatarUrl = roomAvatarUrl {
            bestAttemptContent.userInfo["room_avatar"] = roomAvatarUrl
            do {
                let attachment = try downloadAttachment(url: roomAvatarUrl, containerPath: containerPath)
                bestAttemptContent.attachments = [attachment]
                hasAvatar = true
            } catch {
                os_log("[FluffyChatPushHelper] Avatar not in cache")
            }
        }

        // Messenger: Absender und Text entschlüsseln, fehlende Namen vom Server.
        let context = PushContext(
            roomId: roomId,
            eventId: eventId,
            roomName: roomKnown ? roomName : nil,
            roomAvatarUrl: roomAvatarUrl,
            hasAvatar: hasAvatar
        )
        enrichTask = Task { [weak self] in
            await self?.enrich(context: context, database: database)
            self?.deliver()
        }
    }

    override func serviceExtensionTimeWillExpire() {
        // Called just before the extension will be terminated by the system.
        // Use this as an opportunity to deliver your "best attempt" at modified content, otherwise the original push payload will be used.
        os_log("[FluffyChatPushHelper] Time will expire, delivering best attempt")
        logFailure("Zeit abgelaufen")
        enrichTask?.cancel()
        deliver()
    }

    // MARK: - Messenger: Ausliefern

    private func deliver() {
        lock.lock()
        defer { lock.unlock() }
        guard !delivered, let contentHandler = contentHandler,
            let bestAttemptContent = bestAttemptContent
        else { return }
        delivered = true
        contentHandler(bestAttemptContent)
    }

    /// Messenger: Warum die Mitteilung ohne Text bleibt, nur ins Systemprotokoll
    /// (Konsole, Prozess „Notification Service Extension“), ohne Inhalte und
    /// Schlüssel; die Mitteilung zeigt dann „Neue Nachricht“.
    private func logFailure(_ reason: String) {
        os_log("[FluffyChatPushHelper] Kein Mitteilungstext: %{public}@", reason)
    }

    /// Ändert die Mitteilung, solange sie noch nicht ausgeliefert ist.
    private func update(_ change: (UNMutableNotificationContent) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !delivered, let bestAttemptContent = bestAttemptContent else { return }
        change(bestAttemptContent)
    }

    // MARK: - Messenger: Anreichern

    struct PushContext {
        let roomId: String
        let eventId: String
        /// Name aus der Datenbank; nil, wenn der Raum dort fehlt.
        let roomName: String?
        let roomAvatarUrl: String?
        let hasAvatar: Bool
    }

    /// Holt das Event, entschlüsselt es mit der gespeicherten Megolm-Sitzung und
    /// setzt Titel, Text und Bild. Jeder Fehler lässt den bisherigen Stand stehen.
    private func enrich(context: PushContext, database: SqlCipherDatabase) async {
        let started = Date()
        let hasTime = { Date().timeIntervalSince(started) < 15 }

        guard let credentials = getCredentialsFromDatabase(database: database) else {
            os_log("[FluffyChatPushHelper] No credentials in database")
            logFailure("keine Zugangsdaten")
            return
        }
        let client = MatrixPushClient(credentials: credentials)
        let roomId = context.roomId
        let roomKnown = context.roomName != nil

        // Event und, für unbekannte Räume, Name und eigene Mitgliedschaft parallel.
        async let eventRequest = client.event(roomId: roomId, eventId: context.eventId)
        async let serverRoomName = roomKnown
            ? nil : Self.optional { try await client.stateContent(roomId: roomId, type: "m.room.name")?["name"] as? String }
        async let ownMember = roomKnown
            ? nil : Self.optional { try await client.stateContent(roomId: roomId, type: "m.room.member", stateKey: credentials.userId) }
        async let serverRoomAvatar = roomKnown || context.roomAvatarUrl != nil
            ? nil : Self.optional { try await client.stateContent(roomId: roomId, type: "m.room.avatar")?["url"] as? String }

        let event: [String: Any]
        do {
            event = try await eventRequest
        } catch {
            os_log("[FluffyChatPushHelper] Unable to fetch event: %{public}@", type: .error, Self.describe(error))
            logFailure("Event: \(Self.describe(error))")
            return
        }
        guard let type = event["type"] as? String,
            let sender = event["sender"] as? String,
            let content = event["content"] as? [String: Any]
        else {
            os_log("[FluffyChatPushHelper] Event without type, sender or content")
            logFailure("Event leer")
            return
        }

        // Absender: Datenbank, sonst Mitglieds-Event vom Server, sonst Profil.
        let storedSender = getUserFromDatabase(database: database, userId: sender, roomId: roomId)
        var senderName = Self.nonEmpty(storedSender?.content.displayname)
        var senderAvatar = storedSender?.content.avatar_url
        if senderName == nil, hasTime() {
            let member = await Self.optional {
                try await client.stateContent(roomId: roomId, type: "m.room.member", stateKey: sender)
            } ?? nil
            senderName = Self.nonEmpty(member?["displayname"] as? String)
            senderAvatar = senderAvatar ?? (member?["avatar_url"] as? String)
            if senderName == nil, hasTime() {
                let profile = await Self.optional { try await client.profile(userId: sender) }
                senderName = Self.nonEmpty(profile?["displayname"] as? String)
                senderAvatar = senderAvatar ?? (profile?["avatar_url"] as? String)
            }
        }
        let senderDisplayName = senderName ?? Self.localpart(sender)

        // Einladung (unverschlüsselt): „<Name> möchte chatten“.
        if type == "m.room.member", content["membership"] as? String == "invite",
            event["state_key"] as? String == credentials.userId
        {
            update { notification in
                if !roomKnown { notification.title = senderDisplayName }
                notification.body = NotificationText.inviteBody(inviterName: senderDisplayName)
            }
            await attachAvatar(
                mxc: context.hasAvatar ? nil : (context.roomAvatarUrl ?? senderAvatar),
                client: client,
                hasTime: hasTime
            )
            return
        }

        // Titel für Räume, die die App noch nicht kennt.
        let title: String
        if let known = context.roomName {
            title = known
        } else {
            let fetchedName = await serverRoomName
            title = Self.nonEmpty(fetchedName) ?? senderDisplayName
            update { notification in
                notification.title = title
                notification.userInfo["room_name"] = title
            }
        }

        // Inhalt: entschlüsseln oder (unverschlüsselt) direkt nehmen.
        let payload: MatrixEventPayload
        if type == "m.room.encrypted" {
            do {
                payload = try await decryptWithPendingKeys(
                    content: content, roomId: roomId, database: database,
                    userId: credentials.userId, client: client
                )
            } catch {
                os_log("[FluffyChatPushHelper] Not decrypted: %{public}@", type: .info, Self.describe(error))
                logFailure("Entschlüsseln: \(Self.describe(error))")
                let fetchedAvatar = await serverRoomAvatar
                await attachAvatar(
                    mxc: context.hasAvatar ? nil : (context.roomAvatarUrl ?? fetchedAvatar),
                    client: client,
                    hasTime: hasTime
                )
                return
            }
        } else {
            payload = MatrixEventPayload(type: type, content: content)
        }

        let ownMemberContent = await ownMember
        let isDirect = isDirectChat(database: database, roomId: roomId)
            ?? (ownMemberContent?["is_direct"] as? Bool == true)
            || senderDisplayName == title

        if let body = NotificationText.body(
            for: payload, senderName: senderDisplayName, isDirect: isDirect
        ) {
            update { $0.body = body }
            os_log("[FluffyChatPushHelper] Notification text set")
        } else {
            os_log("[FluffyChatPushHelper] Event type without text: %{public}@", payload.type)
            logFailure("Typ \(payload.type)")
        }

        if !context.hasAvatar {
            let fetchedAvatar = await serverRoomAvatar
            let roomAvatar = context.roomAvatarUrl ?? fetchedAvatar
            await attachAvatar(
                mxc: roomAvatar ?? (isDirect ? senderAvatar : nil),
                client: client,
                hasTime: hasTime
            )
        }
    }

    /// Wie `decrypt`; fehlt der Schlüssel in der Datenbank, sucht
    /// `PendingRoomKeys` ihn unter den ausstehenden To-Device-Nachrichten.
    private func decryptWithPendingKeys(
        content: [String: Any],
        roomId: String,
        database: SqlCipherDatabase,
        userId: String,
        client: MatrixPushClient
    ) async throws -> MatrixEventPayload {
        do {
            return try decrypt(content: content, roomId: roomId, database: database, userId: userId)
        } catch DecryptError.unknownSession {
            guard let sessionId = content["session_id"] as? String,
                let ciphertext = content["ciphertext"] as? String
            else { throw DecryptError.unknownSession }
            let plaintext = try await PendingRoomKeys.decrypt(
                ciphertext: ciphertext, roomId: roomId, sessionId: sessionId,
                userId: userId, database: database, client: client
            )
            guard let json = try? JSONSerialization.jsonObject(with: Data(plaintext.utf8))
                    as? [String: Any],
                let type = json["type"] as? String,
                let decryptedContent = json["content"] as? [String: Any],
                json["room_id"] as? String ?? roomId == roomId
            else { throw MegolmDecryptor.Failure.invalidPlaintext }
            os_log("[FluffyChatPushHelper] Decrypted with a pending room key", type: .info)
            return MatrixEventPayload(type: type, content: decryptedContent)
        }
    }

    private func decrypt(
        content: [String: Any],
        roomId: String,
        database: SqlCipherDatabase,
        userId: String
    ) throws -> MatrixEventPayload {
        guard content["algorithm"] as? String == "m.megolm.v1.aes-sha2",
            let sessionId = content["session_id"] as? String
        else { throw DecryptError.unsupportedAlgorithm }
        guard let row = try database.scalar(
                query: "SELECT v FROM box_inbound_group_session WHERE k=?",
                args: [sessionId]
            ),
            let session = StoredMegolmSession(json: row)
        else { throw DecryptError.unknownSession }
        guard session.roomId == roomId else { throw DecryptError.wrongRoom }
        return try MegolmDecryptor.fromAppBundle().decryptEvent(
            content: content, roomId: roomId, session: session, userId: userId
        )
    }

    /// Lädt ein Vorschaubild vom Server und hängt es an die Mitteilung.
    private func attachAvatar(
        mxc: String?, client: MatrixPushClient, hasTime: () -> Bool
    ) async {
        guard let mxc = mxc, hasTime(), !Task.isCancelled else { return }
        do {
            let data = try await client.thumbnail(mxc: mxc)
            let fileUrl = FileManager.default.temporaryDirectory
                .appendingPathComponent("notification_avatar_\(UUID().uuidString).jpg")
            try data.write(to: fileUrl)
            let attachment = try UNNotificationAttachment(
                identifier: "image", url: fileUrl, options: nil
            )
            update { notification in
                notification.attachments = [attachment]
                notification.userInfo["room_avatar"] = mxc
            }
        } catch {
            os_log("[FluffyChatPushHelper] Unable to download avatar: %{public}@", Self.describe(error))
        }
    }

    enum DecryptError: Error { case unsupportedAlgorithm, unknownSession, wrongRoom }

    /// Fehlerart ohne Inhalte für das Log.
    private static func describe(_ error: Error) -> String {
        switch error {
        case let error as MatrixPushClient.Failure: return "http \(error)"
        case let error as DecryptError: return "\(error)"
        case let error as MegolmDecryptor.Failure: return "vodozemac \(error)"
        case let error as PendingRoomKeys.Failure: return "ausstehend \(error)"
        case let error as URLError: return "url \(error.code.rawValue)"
        default: return String(describing: type(of: error))
        }
    }

    private static func optional<T>(_ body: () async throws -> T?) async -> T? {
        try? await body()
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
        else { return nil }
        return text
    }

    /// „@marvin:example.org“ → „marvin“.
    private static func localpart(_ userId: String) -> String {
        let withoutSigil = userId.hasPrefix("@") ? String(userId.dropFirst()) : userId
        return withoutSigil.split(separator: ":").first.map(String.init) ?? userId
    }

    /// Zugangsdaten aus `box_client` (Strings werden dort roh gespeichert).
    func getCredentialsFromDatabase(database: SqlCipherDatabase) -> MatrixCredentials? {
        guard let rows = try? database.execute(
                query: "SELECT k, v FROM box_client WHERE k IN ('homeserver_url', 'token', 'user_id')"
            )
        else { return nil }
        var values: [String: String] = [:]
        for row in rows where row.count == 2 {
            if let key = row[0], let value = row[1] { values[key] = value }
        }
        guard let homeserver = values["homeserver_url"].flatMap(URL.init(string:)),
            let token = values["token"], !token.isEmpty,
            let userId = values["user_id"]
        else { return nil }
        return MatrixCredentials(homeserver: homeserver, accessToken: token, userId: userId)
    }

    /// true/false, wenn `m.direct` in der Datenbank steht; nil sonst.
    func isDirectChat(database: SqlCipherDatabase, roomId: String) -> Bool? {
        guard let json = try? database.scalar(
                query: "SELECT v FROM box_account_data WHERE k=?", args: ["m.direct"]
            ),
            let direct = try? JSONSerialization.jsonObject(with: Data(json.utf8))
                as? [String: Any]
        else { return nil }
        let isDirect = direct.values.contains { ($0 as? [String])?.contains(roomId) == true }
        return isDirect ? true : nil
    }

    func getDatabase(path: String) throws -> SqlCipherDatabase {
        // Fetch database key
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "flutter_secure_storage_service",
            kSecAttrAccount as String: "database_password",
            kSecReturnData as String: true,
            kSecAttrAccessGroup as String: "group.com.deltastone.chat-dev",
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        guard status == errSecSuccess,
            let data = item as? Data,
            let key = String(data: data, encoding: .utf8)
        else {
            throw DatabaseKeyError.keychain(status)
        }
        
        return try SqlCipherDatabase.open(path: path, key: key)
    }

    func getUserFromDatabase(
        database: SqlCipherDatabase,
        userId: String,
        roomId: String
    ) -> UserEventJson? {
        let roomMemberDatabaseKey = [roomId, userId].joined(separator: "|")
        guard let event = try? database.scalar(
            query: "SELECT v FROM box_room_members WHERE k=?",
            args: [roomMemberDatabaseKey]
        ) else {
            return nil
        }
        return try? JSONDecoder().decode(
            UserEventJson.self,
            from: Data(event.utf8),
        )
    }

    func getRoomAvatarFromDatabase(database: SqlCipherDatabase, roomId: String)
        -> String?
    {
        // Database key format: "roomId|eventType|stateKey"
        let roomAvatarDatabaseKey = [roomId, "m.room.avatar", ""].joined(
            separator: "|"
        )
        guard let event = try? database.scalar(
            query: "SELECT v FROM box_preload_room_states WHERE k=?",
            args: [roomAvatarDatabaseKey]
        ) else {
            return nil
        }
        
        let roomAvatarEvent = try? JSONDecoder().decode(
            RoomAvatarEventJson.self,
            from: event.data(using: .utf8)!
        )
        if let avatarUrl = roomAvatarEvent?.content.url, !avatarUrl.isEmpty {
            return avatarUrl
        }
        return nil
    }
    
    func getRoomNameFromDatabase(database: SqlCipherDatabase, roomId: String)
        -> String?
    {
        // Database key format: "roomId|eventType|stateKey"
        let roomNameDatabaseKey = [roomId, "m.room.name", ""].joined(
            separator: "|"
        )
        guard let event = try? database.scalar(
            query: "SELECT v FROM box_preload_room_states WHERE k=?",
            args: [roomNameDatabaseKey]
        ) else {
            return nil
        }
        
        let roomNameEvent = try? JSONDecoder().decode(
            RoomNameEventJson.self,
            from: event.data(using: .utf8)!
        )
        if let name = roomNameEvent?.content.name, !name.isEmpty {
            return name
        }
        return nil
    }

    func getRoomheroesFromDatabase(database: SqlCipherDatabase, roomId: String)
        -> [UserEventJson]?
    {
        guard let event = try? database.scalar(
            query: "SELECT v FROM box_rooms WHERE k=?",
            args: [roomId]
        ) else {
            return nil
        }
        
        let room = try? JSONDecoder().decode(
            RoomJson.self,
            from: event.data(using: .utf8)!
        )
        let heroes = room?.summary.heroes.map { hero in
            return getUserFromDatabase(
                database: database,
                userId: hero,
                roomId: roomId
            )
        }.compactMap { $0 }
        return heroes
    }
    
    func downloadAttachment(url: String, containerPath: URL) throws -> UNNotificationAttachment {
        let downloadDirectory = containerPath.appendingPathComponent("fluffychat_download_cache")
        
        let mxcComponents = url.replacingOccurrences(of: "mxc://", with: "").split(separator: "/")
        guard mxcComponents.count == 2 else {
            throw NSError(domain: "FamedlyPushHelper", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid MXC URL format"])
        }
        
        let host = String(mxcComponents[0]).replacingOccurrences(of: ".", with: "_")
        let mediaId = String(mxcComponents[1])
        let fileName = "notification_\(host)_\(mediaId).jpg"
        let fileUrl = downloadDirectory.appendingPathComponent(fileName)
        
        return try UNNotificationAttachment(identifier: "image", url: fileUrl, options: nil)
    }
}

struct UserEventJson: Decodable {
    struct UserEventContentJson: Decodable {
        let displayname: String?
        let avatar_url: String?
    }
    let content: UserEventContentJson
}

struct RoomNameEventJson: Decodable {
    struct RoomNameEventContentJson: Decodable {
        let name: String?
    }
    let content: RoomNameEventContentJson
}

struct RoomAvatarEventJson: Decodable {
    struct RoomAvatarEventContentJson: Decodable {
        let url: String?
    }
    let content: RoomAvatarEventContentJson
}

struct RoomJson: Decodable {
    struct RoomSummaryJson: Decodable {
        let heroes: [String]
        enum CodingKeys: String, CodingKey {
            case heroes = "m.heroes"
        }
    }
    let summary: RoomSummaryJson
}

struct NotificationDevice: Decodable {
    struct NotificationDeviceData: Decodable {
        let client_name: String?
    }
    let data: NotificationDeviceData
}
struct NotificationCounts: Decodable {
    let unread: Int?
}

enum DatabaseKeyError: Error { case keychain(OSStatus), invalidData }
