import Intents
import XCTest

@testable import NotificationCore

final class SiriConversationsTests: XCTestCase {

    private func entry(
        _ roomId: String, user: String? = nil, time: TimeInterval, event: String = "$e"
    ) -> SiriConversations.Entry {
        SiriConversations.Entry(
            clientName: "konto", roomId: roomId, eventId: event, directUserId: user, time: time
        )
    }

    func testReplyPayloadHasPushFormat() {
        XCTAssertEqual(entry("!r:x", time: 1, event: "$abc").replyPayload, "konto|!r:x|$abc")
        XCTAssertEqual(entry("!r:x", time: 1, event: "").replyPayload, "konto|!r:x|")
    }

    func testConversationIdentifierWins() {
        var stored: [String: Any] = [:]
        stored = SiriConversations.recording(entry("!gruppe:x", time: 1), in: stored)
        stored = SiriConversations.recording(entry("!dm:x", user: "@anna:x", time: 2), in: stored)
        let target = SiriConversations.target(
            conversationIdentifier: "!gruppe:x", recipientIds: ["@anna:x"], in: stored
        )
        XCTAssertEqual(target?.roomId, "!gruppe:x")
        XCTAssertEqual(target?.clientName, "konto")
    }

    func testPersonMapsToNewestDirectRoom() {
        var stored: [String: Any] = [:]
        stored = SiriConversations.recording(entry("!alt:x", user: "@anna:x", time: 1), in: stored)
        stored = SiriConversations.recording(entry("!neu:x", user: "@anna:x", time: 5), in: stored)
        stored = SiriConversations.recording(entry("!bob:x", user: "@bob:x", time: 9), in: stored)
        let target = SiriConversations.target(
            conversationIdentifier: nil, recipientIds: ["@anna:x"], in: stored
        )
        XCTAssertEqual(target?.roomId, "!neu:x")
    }

    func testUnknownOrAmbiguousIsNil() {
        let stored = SiriConversations.recording(entry("!dm:x", user: "@anna:x", time: 1), in: [:])
        // Unbekannter Raum, Person aus dem Adressbuch ohne MXID, mehrere Empfänger.
        XCTAssertNil(SiriConversations.target(
            conversationIdentifier: "!fremd:x", recipientIds: [], in: stored))
        XCTAssertNil(SiriConversations.target(
            conversationIdentifier: nil, recipientIds: [nil], in: stored))
        XCTAssertNil(SiriConversations.target(
            conversationIdentifier: nil, recipientIds: ["@anna:x", "@bob:x"], in: stored))
        XCTAssertNil(SiriConversations.target(
            conversationIdentifier: nil, recipientIds: ["@carl:x"], in: stored))
    }

    func testFallbackToPersonWhenConversationUnknown() {
        let stored = SiriConversations.recording(entry("!dm:x", user: "@anna:x", time: 1), in: [:])
        XCTAssertEqual(
            SiriConversations.target(
                conversationIdentifier: "!fremd:x", recipientIds: ["@anna:x"], in: stored)?.roomId,
            "!dm:x"
        )
    }

    func testOldestEntriesArePruned() {
        var stored: [String: Any] = [:]
        for i in 0..<(SiriConversations.maxEntries + 5) {
            stored = SiriConversations.recording(entry("!r\(i):x", time: TimeInterval(i)), in: stored)
        }
        XCTAssertEqual(stored.count, SiriConversations.maxEntries)
        XCTAssertNil(SiriConversations.entry(roomId: "!r0:x", in: stored))
        XCTAssertNil(SiriConversations.entry(roomId: "!r4:x", in: stored))
        XCTAssertNotNil(SiriConversations.entry(roomId: "!r5:x", in: stored))
    }

    func testStoredValuesSurviveUserDefaults() throws {
        let suite = "SiriConversationsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        SiriConversations.record(entry("!dm:x", user: "@anna:x", time: 3), defaults: defaults)
        let stored = SiriConversations.load(defaults: defaults)
        XCTAssertEqual(
            SiriConversations.directRoom(userId: "@anna:x", in: stored),
            entry("!dm:x", user: "@anna:x", time: 3)
        )
    }

    func testIncomingMessageIntent() {
        let sender = SiriConversations.person(userId: "@anna:x", displayName: "Anna", image: nil)
        XCTAssertEqual(sender.customIdentifier, "@anna:x")
        XCTAssertEqual(sender.displayName, "Anna")

        let direct = SiriConversations.incomingMessage(
            sender: sender, ownUserId: "@ich:x", conversationIdentifier: "!dm:x", groupName: nil,
            text: "Hallo"
        )
        XCTAssertEqual(direct.conversationIdentifier, "!dm:x")
        XCTAssertEqual(direct.content, "Hallo")
        XCTAssertNil(direct.speakableGroupName)
        XCTAssertEqual(direct.sender?.customIdentifier, "@anna:x")
        XCTAssertEqual(direct.recipients?.count, 1)

        let group = SiriConversations.incomingMessage(
            sender: sender, ownUserId: "@ich:x", conversationIdentifier: "!g:x", groupName: "Familie",
            text: "Hi"
        )
        XCTAssertEqual(group.speakableGroupName?.spokenPhrase, "Familie")
        XCTAssertEqual(group.recipients?.count, 2)
        XCTAssertEqual(group.recipients?.first?.isMe, true)
    }

    // MARK: - Personen (Geister mehrerer Netze)

    private let persons: [String: Any] = [
        "@signal_marvin:x": ["person": "S2V5", "name": "Marvin", "client": "konto"],
        "@whatsapp_4917:x": ["person": "S2V5", "name": "Marvin", "client": "konto"],
        "@anna:x": ["person": "QW5uYQ", "name": "Anna", "client": "konto"],
    ]

    func testPersonLookup() {
        let marvin = SiriConversations.PersonRef(key: "S2V5", name: "Marvin", clientName: "konto")
        XCTAssertEqual(SiriConversations.personRef(userId: "@signal_marvin:x", in: persons), marvin)
        XCTAssertEqual(SiriConversations.personRef(userId: "@whatsapp_4917:x", in: persons), marvin)
        XCTAssertNil(SiriConversations.personRef(userId: "@carl:x", in: persons))
        XCTAssertEqual(SiriConversations.personRef(identifier: "person:S2V5", in: persons), marvin)
        XCTAssertNil(SiriConversations.personRef(identifier: "person:unbekannt", in: persons))
        XCTAssertNil(SiriConversations.personRef(identifier: "S2V5", in: persons))
        XCTAssertEqual(marvin.identifier, "person:S2V5")
        XCTAssertEqual(marvin.replyPayload, "konto|person:S2V5|")
        // Kaputte Einträge zählen nicht.
        XCTAssertNil(SiriConversations.personRef(
            userId: "@x:x", in: ["@x:x": ["person": "", "client": "konto"]]))
        XCTAssertNil(SiriConversations.personRef(userId: "@x:x", in: ["@x:x": "S2V5"]))
    }

    func testGhostBecomesOnePerson() {
        let signal = SiriConversations.person(
            userId: "@signal_marvin:x", displayName: "Marvin (Signal)", image: nil, persons: persons)
        let whatsapp = SiriConversations.person(
            userId: "@whatsapp_4917:x", displayName: "+49 17", image: nil, persons: persons)
        for person in [signal, whatsapp] {
            XCTAssertEqual(person.customIdentifier, "person:S2V5")
            XCTAssertEqual(person.personHandle?.value, "person:S2V5")
            XCTAssertEqual(person.displayName, "Marvin")
        }
        // Ohne Zuordnung bleibt es bei der MXID.
        let carl = SiriConversations.person(
            userId: "@carl:x", displayName: "Carl", image: nil, persons: persons)
        XCTAssertEqual(carl.customIdentifier, "@carl:x")
        XCTAssertEqual(carl.personHandle?.value, "@carl:x")
        XCTAssertEqual(carl.displayName, "Carl")
    }

    func testPersonTarget() {
        var stored: [String: Any] = [:]
        stored = SiriConversations.recording(
            entry("!signal:x", user: "@signal_marvin:x", time: 1), in: stored)
        stored = SiriConversations.recording(
            entry("!wa:x", user: "@whatsapp_4917:x", time: 2), in: stored)
        let marvin = SiriConversations.Target.person(
            SiriConversations.PersonRef(key: "S2V5", name: "Marvin", clientName: "konto"))

        let byName = SiriConversations.target(
            conversationIdentifier: nil, recipientIds: ["person:S2V5"], in: stored,
            persons: persons)
        XCTAssertEqual(byName, marvin)
        XCTAssertEqual(byName?.replyPayload, "konto|person:S2V5|")
        XCTAssertNil(byName?.thread)
        XCTAssertNil(byName?.roomId)

        // Ältere Spende mit MXID: auch die Person, nicht der Einzelchat.
        XCTAssertEqual(
            SiriConversations.target(
                conversationIdentifier: nil, recipientIds: ["@signal_marvin:x"], in: stored,
                persons: persons),
            marvin)

        // Antwort auf eine vorgelesene Mitteilung: derselbe Raum.
        let reply = SiriConversations.target(
            conversationIdentifier: "!signal:x", recipientIds: ["person:S2V5"], in: stored,
            persons: persons)
        XCTAssertEqual(reply?.roomId, "!signal:x")
        XCTAssertEqual(reply?.replyPayload, "konto|!signal:x|$e")
        XCTAssertEqual(reply?.thread, "konto_!signal:x")

        // Unbekannte Person: nicht unterstützt.
        XCTAssertNil(SiriConversations.target(
            conversationIdentifier: nil, recipientIds: ["person:weg"], in: stored,
            persons: persons))
    }

    // MARK: - Vorschläge beim Teilen

    func testConversationIdentifierIsPersonOrRoom() {
        XCTAssertEqual(
            SiriConversations.conversationIdentifier(
                roomId: "!wa:x", directUserId: "@whatsapp_4917:x", persons: persons),
            "person:S2V5")
        // Geist ohne Person und Gruppen: die Raum-ID.
        XCTAssertEqual(
            SiriConversations.conversationIdentifier(
                roomId: "!dm:x", directUserId: "@fremd:x", persons: persons),
            "!dm:x")
        XCTAssertEqual(
            SiriConversations.conversationIdentifier(
                roomId: "!g:x", directUserId: nil, persons: persons),
            "!g:x")
    }

    func testPersonConversationRepliesInNewestRoom() {
        var stored: [String: Any] = [:]
        stored = SiriConversations.recording(
            entry("!signal:x", user: "@signal_marvin:x", time: 1), in: stored)
        stored = SiriConversations.recording(
            entry("!wa:x", user: "@whatsapp_4917:x", time: 2), in: stored)
        stored = SiriConversations.recording(entry("!anna:x", user: "@anna:x", time: 3), in: stored)
        let reply = SiriConversations.target(
            conversationIdentifier: "person:S2V5", recipientIds: ["person:S2V5"], in: stored,
            persons: persons)
        XCTAssertEqual(reply?.roomId, "!wa:x")
        XCTAssertEqual(reply?.thread, "konto_!wa:x")

        // Noch kein Raum gespeichert: die Person, die App wählt den Kanal.
        XCTAssertEqual(
            SiriConversations.target(
                conversationIdentifier: "person:S2V5", recipientIds: [], in: [:],
                persons: persons),
            .person(SiriConversations.PersonRef(key: "S2V5", name: "Marvin", clientName: "konto")))
    }

    func testDonationOfPersonChat() throws {
        let image = Data([1, 2, 3])
        let donation = try XCTUnwrap(
            SiriConversations.Donation(
                arguments: [
                    "conversation": "person:S2V5", "name": "Marvin", "group": false,
                    "recipients": [["id": "person:S2V5", "name": "Marvin"]],
                    "client": "konto", "room": "!wa:x", "event": "$neu",
                    "user": "@whatsapp_4917:x",
                ],
                image: image))
        let intent = donation.intent
        XCTAssertEqual(intent.conversationIdentifier, "person:S2V5")
        XCTAssertNil(intent.speakableGroupName)
        XCTAssertNil(intent.content)
        XCTAssertEqual(intent.recipients?.count, 1)
        XCTAssertEqual(intent.recipients?.first?.customIdentifier, "person:S2V5")
        XCTAssertEqual(intent.recipients?.first?.displayName, "Marvin")
        XCTAssertNotNil(intent.recipients?.first?.image)

        let entry = donation.entry(time: 7)
        XCTAssertEqual(entry.roomId, "!wa:x")
        XCTAssertEqual(entry.directUserId, "@whatsapp_4917:x")
        XCTAssertEqual(entry.replyPayload, "konto|!wa:x|$neu")
    }

    func testDonationOfGroup() throws {
        let donation = try XCTUnwrap(
            SiriConversations.Donation(
                arguments: [
                    "conversation": "!g:x", "name": "Familie", "group": true,
                    "recipients": [
                        ["id": "@anna:x", "name": "Anna"], ["id": "@bob:x", "name": "Bob"],
                        ["name": "ohne Kennung"],
                    ],
                    "client": "konto", "room": "!g:x",
                ],
                image: Data([1])))
        let intent = donation.intent
        XCTAssertEqual(intent.conversationIdentifier, "!g:x")
        XCTAssertEqual(intent.speakableGroupName?.spokenPhrase, "Familie")
        XCTAssertEqual(intent.recipients?.map { $0.customIdentifier }, ["@anna:x", "@bob:x"])
        XCTAssertNil(intent.recipients?.first?.image)
        XCTAssertNil(donation.entry(time: 1).directUserId)

        // Ohne Unterhaltung, Konto oder Raum keine Spende.
        XCTAssertNil(SiriConversations.Donation(arguments: ["conversation": "!g:x"], image: nil))
    }

    func testSharedConversationIsTakenOnce() throws {
        let suite = "SiriConversationsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        SiriConversations.storeSharedConversation("person:S2V5", defaults: defaults)
        XCTAssertEqual(SiriConversations.takeSharedConversation(defaults: defaults), "person:S2V5")
        XCTAssertNil(SiriConversations.takeSharedConversation(defaults: defaults))

        // Teilen ohne Vorschlag löscht einen alten Wert.
        SiriConversations.storeSharedConversation("!g:x", defaults: defaults)
        SiriConversations.storeSharedConversation(nil, defaults: defaults)
        XCTAssertNil(SiriConversations.takeSharedConversation(defaults: defaults))
    }

    func testPersonsSurviveUserDefaults() throws {
        let suite = "SiriConversationsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        SiriConversations.storePersons(persons, defaults: defaults)
        let loaded = SiriConversations.loadPersons(defaults: defaults)
        XCTAssertEqual(
            SiriConversations.personRef(identifier: "person:QW5uYQ", in: loaded)?.name, "Anna")
    }
}
