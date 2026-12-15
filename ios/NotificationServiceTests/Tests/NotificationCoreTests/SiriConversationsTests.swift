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
            sender: sender, ownUserId: "@ich:x", roomId: "!dm:x", groupName: nil, text: "Hallo"
        )
        XCTAssertEqual(direct.conversationIdentifier, "!dm:x")
        XCTAssertEqual(direct.content, "Hallo")
        XCTAssertNil(direct.speakableGroupName)
        XCTAssertEqual(direct.sender?.customIdentifier, "@anna:x")
        XCTAssertEqual(direct.recipients?.count, 1)

        let group = SiriConversations.incomingMessage(
            sender: sender, ownUserId: "@ich:x", roomId: "!g:x", groupName: "Familie", text: "Hi"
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
