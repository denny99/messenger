//
//  SiriConversations.swift
//  Runner und Notification Service Extension
//
//  Messenger: Siri und CarPlay über den normalen iOS-Weg für Nachrichten-Apps
//  (ohne CarPlay-Oberfläche). Die Extension macht aus jeder Nachricht eine
//  Kommunikations-Mitteilung (INSendMessageIntent, eingehend) und merkt sich
//  hier, zu welchem Konto ein Raum gehört und welcher Einzelchat zu welcher
//  Person. Die App liest das, wenn Siri eine Antwort schickt
//  (SiriMessageHandler in AppDelegate.swift).
//
//  Die Datei gehört zu beiden Targets (Runner und Notification Service
//  Extension, project.pbxproj) und ist per Symlink im Swift-Paket
//  ios/NotificationServiceTests, daher nur Foundation und Intents.
//

import Foundation
import Intents

enum SiriConversations {

    /// App Group, die App und Extension teilen.
    static let appGroup = "group.com.deltastone.chat-dev"
    /// Schlüssel in den UserDefaults der App Group.
    static let storageKey = "siri_conversations"
    /// Höchstens so viele Räume; die ältesten fallen heraus.
    static let maxEntries = 300

    /// Ein Raum, aus dem zuletzt eine Mitteilung kam.
    struct Entry: Equatable {
        let clientName: String
        let roomId: String
        /// Neuestes bekanntes Event des Raums (leer, wenn unbekannt).
        let eventId: String
        /// MXID der anderen Person, wenn der Raum ein Einzelchat ist.
        let directUserId: String?
        let time: TimeInterval

        init(
            clientName: String, roomId: String, eventId: String,
            directUserId: String?, time: TimeInterval
        ) {
            self.clientName = clientName
            self.roomId = roomId
            self.eventId = eventId
            self.directUserId = directUserId
            self.time = time
        }

        fileprivate init?(roomId: String, value: Any) {
            guard let map = value as? [String: Any],
                let clientName = map["client"] as? String, !clientName.isEmpty
            else { return nil }
            self.init(
                clientName: clientName,
                roomId: roomId,
                eventId: map["event"] as? String ?? "",
                directUserId: map["user"] as? String,
                time: (map["time"] as? NSNumber)?.doubleValue ?? 0
            )
        }

        fileprivate var value: [String: Any] {
            var map: [String: Any] = ["client": clientName, "event": eventId, "time": time]
            if let directUserId = directUserId { map["user"] = directUserId }
            return map
        }

        /// Nutzlast für NotificationReply und `notificationReplyMain`, gleiches
        /// Format wie an Push-Mitteilungen: `clientName|roomId|eventId`.
        var replyPayload: String { "\(clientName)|\(roomId)|\(eventId)" }
    }

    // MARK: - Gespeicherte Räume (reine Funktionen)

    /// Der gespeicherte Stand mit `entry`; ein älterer Einzelchat derselben
    /// Person verliert dabei die Person nicht (sie zeigt auf den neuesten).
    static func recording(_ entry: Entry, in stored: [String: Any]) -> [String: Any] {
        var result = stored
        result[entry.roomId] = entry.value
        if result.count > maxEntries {
            let oldest = result
                .map { ($0.key, Entry(roomId: $0.key, value: $0.value)?.time ?? 0) }
                .sorted { $0.1 < $1.1 }
                .prefix(result.count - maxEntries)
            for (roomId, _) in oldest { result.removeValue(forKey: roomId) }
        }
        return result
    }

    static func entry(roomId: String, in stored: [String: Any]) -> Entry? {
        stored[roomId].flatMap { Entry(roomId: roomId, value: $0) }
    }

    /// Neuester Einzelchat mit der Person `userId`.
    static func directRoom(userId: String, in stored: [String: Any]) -> Entry? {
        stored
            .compactMap { Entry(roomId: $0.key, value: $0.value) }
            .filter { $0.directUserId == userId }
            .max { $0.time < $1.time }
    }

    /// Wohin eine Nachricht von Siri geht: der Raum aus `conversationIdentifier`
    /// (Antwort auf eine vorgelesene Mitteilung), sonst der Einzelchat der
    /// einen Person, deren `customIdentifier` die Extension gesetzt hat (MXID).
    /// nil, wenn nichts davon passt oder es mehrere Empfänger sind.
    static func target(
        conversationIdentifier: String?, recipientIds: [String?], in stored: [String: Any]
    ) -> Entry? {
        if let conversationIdentifier = conversationIdentifier, !conversationIdentifier.isEmpty,
            let entry = entry(roomId: conversationIdentifier, in: stored)
        {
            return entry
        }
        guard recipientIds.count == 1, let userId = recipientIds[0], !userId.isEmpty
        else { return nil }
        return directRoom(userId: userId, in: stored)
    }

    // MARK: - UserDefaults der App Group

    static func load(defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) -> [String: Any] {
        defaults?.dictionary(forKey: storageKey) ?? [:]
    }

    static func record(
        _ entry: Entry, defaults: UserDefaults? = UserDefaults(suiteName: appGroup)
    ) {
        guard let defaults = defaults else { return }
        defaults.set(recording(entry, in: load(defaults: defaults)), forKey: storageKey)
    }

    // MARK: - Intent

    /// Absender als INPerson; `customIdentifier` ist die MXID, damit eine
    /// Nachricht von Siri an diese Person wieder in ihren Einzelchat findet.
    static func person(userId: String, displayName: String, image: INImage?) -> INPerson {
        INPerson(
            personHandle: INPersonHandle(value: userId, type: .unknown),
            nameComponents: nil,
            displayName: displayName,
            image: image,
            contactIdentifier: nil,
            customIdentifier: userId
        )
    }

    /// Eingehende Nachricht für die Kommunikations-Mitteilung.
    /// - Parameters:
    ///   - ownUserId: eigene MXID; in Gruppen sind die Empfänger man selbst
    ///     und der Absender, iOS zeigt die Mitteilung erst mit mehr als einem
    ///     Empfänger als Gruppe.
    ///   - groupName: Name der Gruppe; nil für Einzelchats.
    static func incomingMessage(
        sender: INPerson, ownUserId: String, roomId: String, groupName: String?, text: String
    ) -> INSendMessageIntent {
        let me = INPerson(
            personHandle: INPersonHandle(value: ownUserId, type: .unknown),
            nameComponents: nil, displayName: nil, image: nil,
            contactIdentifier: nil, customIdentifier: ownUserId, isMe: true
        )
        return INSendMessageIntent(
            recipients: groupName == nil ? [me] : [me, sender],
            outgoingMessageType: .outgoingMessageText,
            content: text,
            speakableGroupName: groupName.map { INSpeakableString(spokenPhrase: $0) },
            conversationIdentifier: roomId,
            serviceName: nil,
            sender: sender,
            attachments: nil
        )
    }
}
