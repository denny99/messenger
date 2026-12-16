//
//  SiriConversations.swift
//  Runner und Notification Service Extension
//
//  Messenger: Siri und CarPlay über den normalen iOS-Weg für Nachrichten-Apps
//  (ohne CarPlay-Oberfläche). Die Extension macht aus jeder Nachricht eine
//  Kommunikations-Mitteilung (INSendMessageIntent, eingehend) und merkt sich
//  hier, zu welchem Konto ein Raum gehört und welcher Einzelchat zu welcher
//  Person. Die App liest das, wenn Siri eine Antwort schickt
//  (SiriMessageHandler in AppDelegate.swift). Dazu schreibt die App, welche
//  Geister der Bridges (eine MXID je Netz) zu einer Person gehören
//  (`siri_persons`, lib/utils/siri_persons.dart), damit Siri jede Person
//  nur einmal kennt.
//
//  Messenger (Teilen): Dieselben Spenden füllen die Vorschläge in der oberen
//  Reihe des Teilen-Fensters. Die App spendet jede gesendete Nachricht
//  (`Donation`, lib/utils/share_suggestions.dart); tippt man einen Vorschlag
//  an, merkt sich die Share Extension die Unterhaltung
//  (`storeSharedConversation`), und die App geht mit dem Geteilten gleich in
//  diesen Chat.
//
//  Die Datei gehört zu drei Targets (Runner, Notification Service Extension
//  und FluffyChat Share, project.pbxproj) und ist per Symlink im Swift-Paket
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

    /// Wohin eine Nachricht von Siri geht: ein bekannter Raum oder eine Person,
    /// deren Kanal die App wählt (wie im Personen-Chat).
    enum Target: Equatable {
        case room(Entry)
        case person(PersonRef)

        var clientName: String {
            switch self {
            case .room(let entry): return entry.clientName
            case .person(let person): return person.clientName
            }
        }

        /// Der Raum; nil bei einer Person (den wählt erst die App).
        var roomId: String? {
            if case .room(let entry) = self { return entry.roomId }
            return nil
        }

        var replyPayload: String {
            switch self {
            case .room(let entry): return entry.replyPayload
            case .person(let person): return person.replyPayload
            }
        }

        /// `threadIdentifier` der Mitteilungen, die nach dem Senden weg
        /// dürfen (wie in NotificationService.swift); nil bei einer Person.
        var thread: String? {
            if case .room(let entry) = self { return "\(entry.clientName)_\(entry.roomId)" }
            return nil
        }
    }

    /// Wohin eine Nachricht von Siri geht: der Raum aus `conversationIdentifier`
    /// (Antwort auf eine vorgelesene Mitteilung, gleicher Raum und gleiches
    /// Netz), sonst die eine Person, deren `customIdentifier` die Extension
    /// gesetzt hat: `person:<Schlüssel>` oder eine MXID, die die App einer
    /// Person zuordnet ([persons]), sonst der neueste Einzelchat der MXID.
    /// nil, wenn nichts davon passt oder es mehrere Empfänger sind.
    static func target(
        conversationIdentifier: String?, recipientIds: [String?], in stored: [String: Any],
        persons: [String: Any] = [:]
    ) -> Target? {
        if let conversationIdentifier = conversationIdentifier, !conversationIdentifier.isEmpty {
            if let entry = entry(roomId: conversationIdentifier, in: stored) {
                return .room(entry)
            }
            // Die Unterhaltung einer Person (`person:<Schlüssel>`): der Raum,
            // aus dem zuletzt etwas kam oder in den zuletzt etwas ging (gleiches
            // Netz wie die vorgelesene Mitteilung), sonst wählt die App.
            if let person = personRef(identifier: conversationIdentifier, in: persons) {
                return newestRoom(of: person, in: stored, persons: persons).map { .room($0) }
                    ?? .person(person)
            }
        }
        guard recipientIds.count == 1, let id = recipientIds[0], !id.isEmpty
        else { return nil }
        if id.hasPrefix(personPrefix) {
            return personRef(identifier: id, in: persons).map { .person($0) }
        }
        if let person = personRef(userId: id, in: persons) { return .person(person) }
        return directRoom(userId: id, in: stored).map { .room($0) }
    }

    // MARK: - Personen (lib/utils/siri_persons.dart)

    /// Schlüssel der Zuordnung Geist-MXID → `{person, name, client}`, die die
    /// App bei jeder Änderung der Personen-Chats schreibt.
    static let personsKey = "siri_persons"
    /// Kennung einer Person bei Siri; gleich `siriPersonPrefix` in Dart.
    static let personPrefix = "person:"

    /// Eine Person der App mit allen ihren Netzen.
    struct PersonRef: Equatable {
        /// Schlüssel des Personen-Chats (`personChatKey`).
        let key: String
        let name: String
        let clientName: String

        /// `customIdentifier` und `personHandle` bei Siri.
        var identifier: String { SiriConversations.personPrefix + key }
        /// Nutzlast für `notificationReplyMain`: der Raum-Teil ist die Person.
        var replyPayload: String { "\(clientName)|\(identifier)|" }

        fileprivate init?(value: Any?) {
            guard let map = value as? [String: Any],
                let key = map["person"] as? String, !key.isEmpty,
                let clientName = map["client"] as? String, !clientName.isEmpty
            else { return nil }
            self.init(key: key, name: map["name"] as? String ?? "", clientName: clientName)
        }

        init(key: String, name: String, clientName: String) {
            self.key = key
            self.name = name
            self.clientName = clientName
        }
    }

    /// Die Person zum Geist [userId], nil, wenn die App ihn keiner zuordnet.
    static func personRef(userId: String, in persons: [String: Any]) -> PersonRef? {
        PersonRef(value: persons[userId])
    }

    /// Neuester gespeicherter Einzelchat der Person, über alle ihre Geister.
    static func newestRoom(
        of person: PersonRef, in stored: [String: Any], persons: [String: Any]
    ) -> Entry? {
        stored
            .compactMap { Entry(roomId: $0.key, value: $0.value) }
            .filter { entry in
                guard entry.clientName == person.clientName,
                    let userId = entry.directUserId
                else { return false }
                return personRef(userId: userId, in: persons)?.key == person.key
            }
            .max { $0.time < $1.time }
    }

    /// Kennung der Unterhaltung (`conversationIdentifier`) für Siri, die
    /// Kommunikations-Mitteilung und die Vorschläge beim Teilen: ein
    /// Einzelchat mit einer Person der App ist `person:<Schlüssel>` (eine
    /// Unterhaltung über alle Netze, ein Vorschlag je Person), alles andere
    /// die Raum-ID. Gleiche Regel in lib/utils/share_suggestions.dart.
    static func conversationIdentifier(
        roomId: String, directUserId: String?, persons: [String: Any]
    ) -> String {
        if let directUserId = directUserId,
            let person = personRef(userId: directUserId, in: persons)
        {
            return person.identifier
        }
        return roomId
    }

    /// Die Person zu `person:<Schlüssel>`; nil, wenn kein Geist mehr zu ihr
    /// gehört (dann kennt die App das Konto nicht).
    static func personRef(identifier: String, in persons: [String: Any]) -> PersonRef? {
        guard identifier.hasPrefix(personPrefix) else { return nil }
        let key = String(identifier.dropFirst(personPrefix.count))
        return persons.values
            .lazy
            .compactMap { PersonRef(value: $0) }
            .first { $0.key == key }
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

    static func loadPersons(
        defaults: UserDefaults? = UserDefaults(suiteName: appGroup)
    ) -> [String: Any] {
        defaults?.dictionary(forKey: personsKey) ?? [:]
    }

    static func storePersons(
        _ persons: [String: Any], defaults: UserDefaults? = UserDefaults(suiteName: appGroup)
    ) {
        defaults?.set(persons, forKey: personsKey)
    }

    // MARK: - Intent

    /// Absender als INPerson. Ordnet die App den Geist [userId] einer Person
    /// zu ([persons]), ist es die Person (`person:<Schlüssel>` als
    /// `customIdentifier` und `personHandle`, ihr Name): Siri kennt sie dann
    /// einmal, nicht je Netz. Sonst die MXID, damit eine Nachricht von Siri an
    /// sie wieder in ihren Einzelchat findet.
    static func person(
        userId: String, displayName: String, image: INImage?, persons: [String: Any] = [:]
    ) -> INPerson {
        if let person = personRef(userId: userId, in: persons) {
            return INPerson(
                personHandle: INPersonHandle(value: person.identifier, type: .unknown),
                nameComponents: nil,
                displayName: person.name.isEmpty ? displayName : person.name,
                image: image,
                contactIdentifier: nil,
                customIdentifier: person.identifier
            )
        }
        return INPerson(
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
    ///   - conversationIdentifier: siehe [conversationIdentifier(roomId:directUserId:persons:)].
    ///   - groupName: Name der Gruppe; nil für Einzelchats.
    static func incomingMessage(
        sender: INPerson, ownUserId: String, conversationIdentifier: String, groupName: String?,
        text: String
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
            conversationIdentifier: conversationIdentifier,
            serviceName: nil,
            sender: sender,
            attachments: nil
        )
    }

    // MARK: - Vorschläge beim Teilen (lib/utils/share_suggestions.dart)

    /// Eine gesendete Nachricht, wie die App sie über den Kanal meldet
    /// (`donateConversation`). Daraus werden die Spende für die Vorschläge in
    /// der oberen Reihe des Teilen-Fensters und ein Eintrag für Siri.
    struct Donation: Equatable {
        /// Ein Empfänger: Kennung (`person:<Schlüssel>` oder MXID) und Name.
        struct Recipient: Equatable {
            let id: String
            let name: String
        }

        /// `person:<Schlüssel>` oder die Raum-ID.
        let conversation: String
        let name: String
        let isGroup: Bool
        let recipients: [Recipient]
        let clientName: String
        let roomId: String
        let eventId: String
        /// Geist des Gegenübers im Einzelchat, sonst nil.
        let directUserId: String?
        /// Profilbild (PNG/JPEG), nil ohne Bild.
        let image: Data?

        /// Aus den Argumenten des Kanals; nil, wenn etwas Nötiges fehlt. Das
        /// Bild kommt getrennt, weil es im Runner als FlutterStandardTypedData
        /// ankommt (diese Datei kennt Flutter nicht).
        init?(arguments: [String: Any], image: Data?) {
            guard let conversation = arguments["conversation"] as? String, !conversation.isEmpty,
                let clientName = arguments["client"] as? String, !clientName.isEmpty,
                let roomId = arguments["room"] as? String, !roomId.isEmpty
            else { return nil }
            let recipients = (arguments["recipients"] as? [Any] ?? []).compactMap {
                value -> Recipient? in
                guard let map = value as? [String: Any], let id = map["id"] as? String,
                    !id.isEmpty
                else { return nil }
                return Recipient(id: id, name: map["name"] as? String ?? "")
            }
            self.conversation = conversation
            self.name = arguments["name"] as? String ?? ""
            self.isGroup = arguments["group"] as? Bool ?? false
            self.recipients = recipients
            self.clientName = clientName
            self.roomId = roomId
            self.eventId = arguments["event"] as? String ?? ""
            self.directUserId = arguments["user"] as? String
            self.image = image
        }

        /// Ausgehende Nachricht ohne Inhalt, wie Apple sie für die Vorschläge
        /// verlangt: Einzelchat mit dem Gegenüber samt Bild, Gruppe mit Namen,
        /// Bild am Gruppennamen und den bekannten Mitgliedern.
        var intent: INSendMessageIntent {
            let image = image.map { INImage(imageData: $0) }
            let people = recipients.map { recipient in
                INPerson(
                    personHandle: INPersonHandle(value: recipient.id, type: .unknown),
                    nameComponents: nil,
                    displayName: recipient.name,
                    image: isGroup ? nil : image,
                    contactIdentifier: nil,
                    customIdentifier: recipient.id
                )
            }
            let intent = INSendMessageIntent(
                recipients: people,
                outgoingMessageType: .outgoingMessageText,
                content: nil,
                speakableGroupName: isGroup ? INSpeakableString(spokenPhrase: name) : nil,
                conversationIdentifier: conversation,
                serviceName: nil,
                sender: nil,
                attachments: nil
            )
            // Unter macOS (Swift-Tests) gibt es setImage nicht.
            #if os(iOS)
                if isGroup, let image = image {
                    intent.setImage(image, forParameterNamed: \.speakableGroupName)
                }
            #endif
            return intent
        }

        /// Eintrag für Siri: auch in diesen Raum darf eine Antwort gehen.
        func entry(time: TimeInterval) -> Entry {
            Entry(
                clientName: clientName, roomId: roomId, eventId: eventId,
                directUserId: directUserId, time: time
            )
        }
    }

    /// Schlüssel in der App Group: die Unterhaltung des Vorschlags, über den
    /// die Share Extension geöffnet wurde. Die App holt sie mit den geteilten
    /// Dateien ab ([takeSharedConversation]).
    static let sharedConversationKey = "shared_conversation"

    /// Merkt sich die Unterhaltung für das gerade geteilte; nil löscht einen
    /// alten Wert (Teilen ohne Vorschlag).
    static func storeSharedConversation(
        _ conversation: String?, defaults: UserDefaults? = UserDefaults(suiteName: appGroup)
    ) {
        if let conversation = conversation, !conversation.isEmpty {
            defaults?.set(conversation, forKey: sharedConversationKey)
        } else {
            defaults?.removeObject(forKey: sharedConversationKey)
        }
    }

    /// Die gemerkte Unterhaltung, nur einmal.
    static func takeSharedConversation(
        defaults: UserDefaults? = UserDefaults(suiteName: appGroup)
    ) -> String? {
        let conversation = defaults?.string(forKey: sharedConversationKey)
        defaults?.removeObject(forKey: sharedConversationKey)
        return conversation
    }
}
