//
//  NotificationText.swift
//  Notification Service Extension
//
//  Messenger: Text der Mitteilung aus einem (entschlüsselten) Event.
//  Reine Funktionen ohne Netz und Datenbank, damit sie testbar sind.
//

import Foundation

enum NotificationText {

    /// Längere Texte kürzt iOS ohnehin; das hält die Nutzlast klein.
    static let maxLength = 1000

    /// Text der Mitteilung oder nil, wenn das Event nichts Anzeigbares hat
    /// (dann bleibt der bisherige Text stehen).
    ///
    /// - Parameters:
    ///   - senderName: Anzeigename des Absenders.
    ///   - isDirect: Einzelchat: ohne „Name: “ davor (der Titel ist die Person).
    static func body(
        for event: MatrixEventPayload,
        senderName: String,
        isDirect: Bool
    ) -> String? {
        let prefixed = { (text: String) -> String in
            isDirect ? text : "\(senderName): \(text)"
        }

        switch event.type {
        case "m.room.message", "m.sticker":
            var content = event.content
            var edited = false
            if let relatesTo = content["m.relates_to"] as? [String: Any],
                relatesTo["rel_type"] as? String == "m.replace"
            {
                edited = true
                if let newContent = content["m.new_content"] as? [String: Any] {
                    content = newContent
                }
            }
            let msgtype = event.type == "m.sticker"
                ? "m.sticker" : (content["msgtype"] as? String ?? "m.text")
            if msgtype == "m.emote", let text = messageText(content) {
                return truncate("* \(senderName) \(text)")
            }
            guard let text = messageBody(msgtype: msgtype, content: content) else {
                return nil
            }
            return truncate(prefixed(edited ? "✏️ \(text)" : text))

        case "m.reaction":
            guard let relatesTo = event.content["m.relates_to"] as? [String: Any],
                let key = relatesTo["key"] as? String, !key.isEmpty
            else { return nil }
            return isDirect
                ? "Hat mit \(key) reagiert"
                : "\(senderName) hat mit \(key) reagiert"

        case "org.matrix.msc3381.poll.start", "m.poll.start":
            let poll = (event.content["org.matrix.msc3381.poll.start"]
                ?? event.content["m.poll.start"]) as? [String: Any]
            let question = (poll?["question"] as? [String: Any]).flatMap(extensibleText)
            return truncate(prefixed("📊 \(question ?? "Umfrage")"))

        case "m.call.invite":
            return prefixed("📞 Anruf")

        default:
            return nil
        }
    }

    /// Text einer Einladung (unverschlüsseltes m.room.member).
    static func inviteBody(inviterName: String) -> String {
        "\(inviterName) möchte chatten"
    }

    private static func messageBody(msgtype: String, content: [String: Any]) -> String? {
        switch msgtype {
        case "m.text", "m.notice":
            return messageText(content)
        case "m.image":
            return media("📷", "Bild", content)
        case "m.video":
            return media("🎥", "Video", content)
        case "m.audio":
            let isVoice = content["org.matrix.msc3245.voice"] != nil
                || content["org.matrix.msc1767.voice"] != nil
            return isVoice ? "🎤 Sprachnachricht" : media("🎵", "Audio", content)
        case "m.file":
            let name = (content["filename"] as? String) ?? (content["body"] as? String)
            return "📎 \(nonEmpty(name) ?? "Datei")"
        case "m.sticker":
            return "🖼️ Sticker"
        case "m.location":
            return "📍 Standort"
        default:
            // Unbekannte msgtypes haben laut Spezifikation einen lesbaren body.
            return messageText(content)
        }
    }

    /// Medien mit Bildunterschrift: `body` ist die Unterschrift, wenn ein
    /// eigener `filename` daneben steht (Matrix 1.10).
    private static func media(_ icon: String, _ label: String, _ content: [String: Any]) -> String {
        if let filename = content["filename"] as? String,
            let caption = nonEmpty(content["body"] as? String),
            caption != filename
        {
            return "\(icon) \(stripReplyFallback(caption))"
        }
        return "\(icon) \(label)"
    }

    private static func messageText(_ content: [String: Any]) -> String? {
        nonEmpty((content["body"] as? String).map(stripReplyFallback))
    }

    /// Entfernt den Zitat-Vorspann alter Antworten („> <@a:b> …“ bis zur
    /// ersten Leerzeile).
    static func stripReplyFallback(_ body: String) -> String {
        guard body.hasPrefix("> ") else { return body }
        let lines = body.components(separatedBy: "\n")
        guard let firstNonQuote = lines.firstIndex(where: { !$0.hasPrefix(">") }) else {
            return body
        }
        let rest = lines[firstNonQuote...].drop(while: { $0.isEmpty })
        return rest.isEmpty ? body : rest.joined(separator: "\n")
    }

    /// Text aus einem Extensible-Events-Block (`m.text`/`body`/`org.matrix.msc1767.text`).
    private static func extensibleText(_ block: [String: Any]) -> String? {
        if let text = block["org.matrix.msc1767.text"] as? String { return nonEmpty(text) }
        if let body = block["body"] as? String { return nonEmpty(body) }
        if let parts = block["m.text"] as? [[String: Any]] {
            return nonEmpty(parts.first?["body"] as? String)
        }
        return nil
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
            !trimmed.isEmpty
        else { return nil }
        return trimmed
    }

    private static func truncate(_ text: String) -> String {
        text.count > maxLength ? String(text.prefix(maxLength)) + "…" : text
    }
}
