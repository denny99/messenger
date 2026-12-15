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
}
