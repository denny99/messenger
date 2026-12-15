import XCTest

@testable import NotificationCore

/// Messenger (Upstream-PR #3160): Entscheidung der Extension in verschlüsselten
/// Räumen auf „nur Erwähnungen“.
final class MentionCheckTests: XCTestCase {

    private let me = "@denny:example.org"
    private let room = "!gruppe:example.org"

    private func rules(
        override: [[String: Any]] = [],
        content: [[String: Any]] = []
    ) -> [String: Any] {
        ["global": ["override": override, "content": content]]
    }

    private var wakeupRule: [String: Any] {
        [
            "rule_id": "encrypted_wakeup.\(room)",
            "enabled": true,
            "actions": ["notify"],
            "conditions": [
                ["kind": "event_match", "key": "type", "pattern": "m.room.encrypted"],
                ["kind": "event_match", "key": "room_id", "pattern": room],
            ],
        ]
    }

    private func highlight(
        _ content: [String: Any],
        type: String = "m.room.message",
        sender: String = "@whatsapp_49170:example.org",
        displayName: String? = "Denny",
        pushRules: [String: Any]? = nil
    ) -> Bool {
        MentionCheck.isHighlight(
            event: MatrixEventPayload(type: type, content: content),
            sender: sender,
            userId: me,
            displayName: displayName,
            pushRules: pushRules
        )
    }

    // MARK: - Weck-Regel

    func testWakeupRuleMarksRoomAsMentionsOnly() {
        XCTAssertTrue(MentionCheck.hasWakeupRule(pushRules: rules(override: [wakeupRule]), roomId: room))
        XCTAssertFalse(MentionCheck.hasWakeupRule(pushRules: rules(override: [wakeupRule]), roomId: "!anders:example.org"))
        XCTAssertFalse(MentionCheck.hasWakeupRule(pushRules: rules(), roomId: room))
        XCTAssertFalse(MentionCheck.hasWakeupRule(pushRules: nil, roomId: room))
    }

    func testDisabledWakeupRuleDoesNotCount() {
        var rule = wakeupRule
        rule["enabled"] = false
        XCTAssertFalse(MentionCheck.hasWakeupRule(pushRules: rules(override: [rule]), roomId: room))
    }

    // MARK: - Erwähnungen

    func testUserMentionHighlights() {
        XCTAssertTrue(highlight([
            "msgtype": "m.text", "body": "Denny, kommst du?",
            "m.mentions": ["user_ids": [me]],
        ]))
    }

    func testPlainMessageDoesNotHighlight() {
        XCTAssertFalse(highlight(["msgtype": "m.text", "body": "Hallo zusammen", "m.mentions": [:]]))
        XCTAssertFalse(highlight(["msgtype": "m.text", "body": "Hallo zusammen"]))
    }

    func testMentionOfSomeoneElseDoesNotHighlight() {
        XCTAssertFalse(highlight([
            "msgtype": "m.text", "body": "Denny und Anna",
            "m.mentions": ["user_ids": ["@anna:example.org"]],
        ]))
    }

    func testRoomMentionHighlights() {
        XCTAssertTrue(highlight(["msgtype": "m.text", "body": "@room Treffen!", "m.mentions": ["room": true]]))
    }

    func testLegacyDisplayNameOnlyWithoutMentions() {
        XCTAssertTrue(highlight(["msgtype": "m.text", "body": "Was meint denny dazu?"]))
        XCTAssertFalse(highlight(["msgtype": "m.text", "body": "Dennys Auto"]))
        // Mit m.mentions gelten die alten Regeln nicht (MSC3952).
        XCTAssertFalse(highlight(["msgtype": "m.text", "body": "Was meint Denny?", "m.mentions": [:]]))
    }

    func testLegacyUserNameAndRoomNotif() {
        XCTAssertTrue(highlight(["msgtype": "m.text", "body": "frag mal denny"], displayName: nil))
        XCTAssertTrue(highlight(["msgtype": "m.text", "body": "@room bitte lesen"], displayName: nil))
    }

    func testNoticesEditsAndOwnMessagesDoNotHighlight() {
        let mention: [String: Any] = ["user_ids": [me]]
        XCTAssertFalse(highlight(["msgtype": "m.notice", "body": "Denny", "m.mentions": mention]))
        XCTAssertFalse(highlight([
            "msgtype": "m.text", "body": "* Denny", "m.mentions": mention,
            "m.relates_to": ["rel_type": "m.replace", "event_id": "$x"],
        ]))
        XCTAssertFalse(highlight(["msgtype": "m.text", "body": "Denny", "m.mentions": mention], sender: me))
        XCTAssertFalse(highlight(["m.relates_to": ["rel_type": "m.annotation", "key": "👍"]], type: "m.reaction"))
    }

    func testDisabledMentionRuleIsRespected() {
        let pushRules = rules(override: [["rule_id": ".m.rule.is_user_mention", "enabled": false, "actions": []]])
        XCTAssertFalse(highlight(
            ["msgtype": "m.text", "body": "hi", "m.mentions": ["user_ids": [me]]],
            pushRules: pushRules
        ))
    }

    func testKeywordRuleWithHighlight() {
        let pushRules = rules(content: [
            [
                "rule_id": "grill", "pattern": "grill*", "enabled": true,
                "actions": ["notify", ["set_tweak": "highlight"]],
            ],
            ["rule_id": "leise", "pattern": "kuchen", "enabled": true, "actions": ["notify"]],
        ])
        XCTAssertTrue(highlight(["msgtype": "m.text", "body": "Wer kommt zum Grillabend?", "m.mentions": [:]], pushRules: pushRules))
        XCTAssertFalse(highlight(["msgtype": "m.text", "body": "Kuchen ist da", "m.mentions": [:]], pushRules: pushRules))
    }

    func testContainsWordUsesWordBoundaries() {
        XCTAssertTrue(MentionCheck.containsWord("Hallo Denny!", pattern: "denny", glob: false))
        XCTAssertFalse(MentionCheck.containsWord("Dennys", pattern: "denny", glob: false))
        XCTAssertTrue(MentionCheck.containsWord("Grüße an Jörg.", pattern: "jörg", glob: false))
        XCTAssertFalse(MentionCheck.containsWord("a.b", pattern: "a*b", glob: false))
        XCTAssertTrue(MentionCheck.containsWord("a*b", pattern: "a*b", glob: false))
    }
}
