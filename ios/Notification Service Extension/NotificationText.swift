//
//  NotificationText.swift
//  Notification Service Extension
//
//  Messenger: Text der Mitteilung aus einem (entschlüsselten) Event.
//  Reine Funktionen ohne Netz und Datenbank, damit sie testbar sind.
//  Sichtbare Texte kommen aus ios/Localizable.xcstrings (Schlüssel = englischer
//  Text); ohne Katalog, etwa in `swift test`, bleibt es beim Englischen.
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
            content = withoutForwardedNotice(content)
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
                ? String(localized: "Reacted with \(key)", comment: "Notification: reaction in a direct chat")
                : String(
                    localized: "\(senderName) reacted with \(key)",
                    comment: "Notification: reaction in a group (sender, emoji)")

        case "org.matrix.msc3381.poll.start", "m.poll.start":
            let poll = (event.content["org.matrix.msc3381.poll.start"]
                ?? event.content["m.poll.start"]) as? [String: Any]
            let question = (poll?["question"] as? [String: Any]).flatMap(extensibleText)
            let fallback = String(localized: "Poll", comment: "Notification: poll without question")
            return truncate(prefixed("📊 \(question ?? fallback)"))

        case "m.call.invite":
            return prefixed("📞 " + String(localized: "Call", comment: "Notification: incoming call"))

        default:
            return nil
        }
    }

    /// Text einer Einladung (unverschlüsseltes m.room.member).
    /// Account-Daten mit den selbst vergebenen Namen, wie
    /// lib/contacts/contact_names.dart: `{"names": {"@…": "Anna"}}`.
    static let customNamesType = "com.deltastone.contact_names"

    static func customNames(json: String) -> [String: String] {
        let content = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        guard let names = content?["names"] as? [String: Any] else { return [:] }
        return names.compactMapValues { nonEmpty($0 as? String) }
    }

    static func inviteBody(inviterName: String) -> String {
        String(localized: "\(inviterName) wants to chat", comment: "Notification: invitation")
    }

    private static func messageBody(msgtype: String, content: [String: Any]) -> String? {
        switch msgtype {
        case "m.text", "m.notice":
            return messageText(content)
        case "m.image":
            return media("📷", String(localized: "Image", comment: "Notification: image"), content)
        case "m.video":
            return media("🎥", String(localized: "Video", comment: "Notification: video"), content)
        case "m.audio":
            let isVoice = content["org.matrix.msc3245.voice"] != nil
                || content["org.matrix.msc1767.voice"] != nil
            return isVoice
                ? "🎤 " + String(localized: "Voice message", comment: "Notification: voice message")
                : media("🎵", String(localized: "Audio", comment: "Notification: audio file"), content)
        case "m.file":
            let name = (content["filename"] as? String) ?? (content["body"] as? String)
            return "📎 \(nonEmpty(name) ?? String(localized: "File", comment: "Notification: file"))"
        case "m.sticker":
            return "🖼️ " + String(localized: "Sticker", comment: "Notification: sticker")
        case "m.location":
            return "📍 " + String(localized: "Location", comment: "Notification: shared location")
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

    /// Marke der WhatsApp-Bridge an weitergeleiteten Nachrichten (nicht
    /// übersetzt, von mautrix-whatsapp).
    static let forwardedNotice = "↷ Forwarded"

    /// `content` ohne die Weiterleitungs-Marke im `body`, wie
    /// lib/utils/forwarded_notice.dart in der App: Mit `formatted_body`
    /// entscheidet der Absatz `<p data-mx-forwarded-notice>` am Anfang, ohne
    /// HTML muss `body` genau mit „↷ Forwarded“ beginnen (allein oder vor
    /// einer Leerzeile). Medien ohne Bildtext bekommen den Dateinamen als
    /// `body`, zählen also als „ohne Bildtext“.
    static func withoutForwardedNotice(_ content: [String: Any]) -> [String: Any] {
        guard let body = content["body"] as? String else { return content }
        let prefix = forwardedNotice + "\n\n"
        let rest: String
        if body == forwardedNotice {
            rest = ""
        } else if body.hasPrefix(prefix) {
            rest = String(body.dropFirst(prefix.count))
        } else {
            return content
        }
        if let formatted = content["formatted_body"] as? String,
            formatted.range(
                of: #"^\s*<p\b[^>]*\bdata-mx-forwarded-notice\b"#,
                options: [.regularExpression, .caseInsensitive]) == nil
        {
            return content
        }
        var copy = content
        if rest.isEmpty, let filename = content["filename"] as? String {
            copy["body"] = filename
        } else {
            copy["body"] = rest
        }
        return copy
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
