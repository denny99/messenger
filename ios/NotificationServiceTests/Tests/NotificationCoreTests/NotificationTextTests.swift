import XCTest

@testable import NotificationCore

final class NotificationTextTests: XCTestCase {

    private func body(_ content: [String: Any], type: String = "m.room.message", direct: Bool = false)
        -> String?
    {
        NotificationText.body(
            for: MatrixEventPayload(type: type, content: content),
            senderName: "Marvin",
            isDirect: direct
        )
    }

    func testTextInGroupHasSenderPrefix() {
        XCTAssertEqual(body(["msgtype": "m.text", "body": "Hallo"]), "Marvin: Hallo")
    }

    func testTextInDirectChatIsPlain() {
        XCTAssertEqual(body(["msgtype": "m.text", "body": "Hallo"], direct: true), "Hallo")
    }

    func testMedia() {
        XCTAssertEqual(body(["msgtype": "m.image", "body": "IMG_1.jpg"], direct: true), "📷 Bild")
        XCTAssertEqual(
            body(["msgtype": "m.image", "body": "Urlaub!", "filename": "IMG_1.jpg"], direct: true),
            "📷 Urlaub!"
        )
        XCTAssertEqual(body(["msgtype": "m.video", "body": "v.mp4"], direct: true), "🎥 Video")
        XCTAssertEqual(
            body(["msgtype": "m.audio", "body": "a.ogg", "org.matrix.msc3245.voice": [:]], direct: true),
            "🎤 Sprachnachricht"
        )
        XCTAssertEqual(body(["msgtype": "m.audio", "body": "song.mp3"], direct: true), "🎵 Audio")
        XCTAssertEqual(
            body(["msgtype": "m.file", "body": "Rechnung.pdf"], direct: true), "📎 Rechnung.pdf"
        )
        XCTAssertEqual(body(["msgtype": "m.location", "body": "geo:1,2"], direct: true), "📍 Standort")
        XCTAssertEqual(body(["body": "😀"], type: "m.sticker", direct: true), "🖼️ Sticker")
    }

    func testEmote() {
        XCTAssertEqual(body(["msgtype": "m.emote", "body": "winkt"]), "* Marvin winkt")
    }

    func testEditShowsNewContent() {
        XCTAssertEqual(
            body([
                "msgtype": "m.text",
                "body": "* Hallo!",
                "m.new_content": ["msgtype": "m.text", "body": "Hallo!"],
                "m.relates_to": ["rel_type": "m.replace", "event_id": "$x"],
            ]),
            "Marvin: ✏️ Hallo!"
        )
    }

    func testReaction() {
        let content: [String: Any] = [
            "m.relates_to": ["rel_type": "m.annotation", "event_id": "$x", "key": "👍"]
        ]
        XCTAssertEqual(body(content, type: "m.reaction"), "Marvin hat mit 👍 reagiert")
        XCTAssertEqual(body(content, type: "m.reaction", direct: true), "Hat mit 👍 reagiert")
    }

    func testReplyFallbackIsStripped() {
        XCTAssertEqual(
            body(["msgtype": "m.text", "body": "> <@a:b> Frage?\n> zweite Zeile\n\nAntwort"], direct: true),
            "Antwort"
        )
    }

    func testUnknownTypeFallsBack() {
        XCTAssertNil(body(["body": "geheim"], type: "com.deltastone.mail.draft"))
        XCTAssertNil(body(["msgtype": "m.text", "body": "   "]))
    }

    func testInvite() {
        XCTAssertEqual(NotificationText.inviteBody(inviterName: "Marvin"), "Marvin möchte chatten")
    }

    func testPathEncoding() {
        XCTAssertEqual(MatrixPushClient.encode("!abc:example.org"), "%21abc%3Aexample.org")
        XCTAssertEqual(MatrixPushClient.encode("$a+b/c"), "%24a%2Bb%2Fc")
    }
}
