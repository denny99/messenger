//
//  MentionCheck.swift
//  Notification Service Extension
//
//  Messenger (Upstream-PR krille-chan/fluffychat#3160): In verschlüsselten
//  Räumen auf „nur Erwähnungen“ legt die App eine Override-Regel
//  `encrypted_wakeup.<raum>` an, die den Server jedes `m.room.encrypted` des
//  Raums pushen lässt (er kann Erwähnungen im Geheimtext nicht sehen). Ob die
//  Mitteilung erscheint, entscheidet die Extension nach dem Entschlüsseln mit
//  den Hervorhebungs-Regeln hier (Teilmenge der Standard-Push-Regeln der
//  Matrix-Spezifikation). Reine Funktionen ohne Netz und Datenbank.
//

import Foundation

enum MentionCheck {

    static let wakeupRulePrefix = "encrypted_wakeup."

    /// Steht in den Push-Regeln (Inhalt von `m.push_rules`) eine aktive
    /// Weck-Regel für [roomId]? Dann gilt der Raum als „nur Erwähnungen“.
    static func hasWakeupRule(pushRules: [String: Any]?, roomId: String) -> Bool {
        guard let rule = rule(in: pushRules, kind: "override", id: wakeupRulePrefix + roomId)
        else { return false }
        return rule["enabled"] as? Bool ?? true
    }

    /// Würde der Server dieses (entschlüsselte) Event hervorheben, also als
    /// Erwähnung zeigen? Ausgewertet werden die Standard-Regeln
    /// `.m.rule.suppress_notices`, `.m.rule.suppress_edits`,
    /// `.m.rule.is_user_mention`, `.m.rule.is_room_mention`, die alten
    /// `.m.rule.contains_display_name`, `.m.rule.contains_user_name`,
    /// `.m.rule.roomnotif` (nur ohne `m.mentions`, wie Synapse nach MSC3952)
    /// und eigene Schlüsselwörter (Content-Regeln mit `highlight`).
    /// Die Berechtigung für `@room` (Power-Level) prüft sie nicht.
    static func isHighlight(
        event: MatrixEventPayload,
        sender: String,
        userId: String,
        displayName: String?,
        pushRules: [String: Any]?
    ) -> Bool {
        guard sender != userId else { return false }
        guard event.type == "m.room.message" || event.type == "m.sticker" else { return false }
        let content = event.content
        let enabled = { (kind: String, id: String) -> Bool in
            guard let rule = rule(in: pushRules, kind: kind, id: id) else { return true }
            return rule["enabled"] as? Bool ?? true
        }

        if enabled("override", ".m.rule.suppress_notices"),
            content["msgtype"] as? String == "m.notice"
        {
            return false
        }
        if enabled("override", ".m.rule.suppress_edits"),
            let relatesTo = content["m.relates_to"] as? [String: Any],
            relatesTo["rel_type"] as? String == "m.replace"
        {
            return false
        }

        let body = content["body"] as? String ?? ""

        if let mentions = content["m.mentions"] as? [String: Any] {
            if enabled("override", ".m.rule.is_user_mention"),
                (mentions["user_ids"] as? [Any])?.contains(where: { $0 as? String == userId }) == true
            {
                return true
            }
            if enabled("override", ".m.rule.is_room_mention"), mentions["room"] as? Bool == true {
                return true
            }
        } else {
            if enabled("override", ".m.rule.contains_display_name"),
                let displayName = displayName?.trimmingCharacters(in: .whitespaces),
                !displayName.isEmpty,
                containsWord(body, pattern: displayName, glob: false)
            {
                return true
            }
            if enabled("override", ".m.rule.roomnotif"), body.contains("@room") {
                return true
            }
            if enabled("content", ".m.rule.contains_user_name"),
                containsWord(body, pattern: localpart(userId), glob: false)
            {
                return true
            }
        }

        // Eigene Schlüsselwörter (Content-Regeln mit highlight-Tweak).
        let contentRules = (pushRules?["global"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
        for rule in contentRules {
            guard let id = rule["rule_id"] as? String, !id.hasPrefix("."),
                rule["enabled"] as? Bool ?? true,
                let pattern = rule["pattern"] as? String, !pattern.isEmpty,
                highlights(rule["actions"])
            else { continue }
            if containsWord(body, pattern: pattern, glob: true) { return true }
        }
        return false
    }

    // MARK: - Hilfen

    private static func rule(in pushRules: [String: Any]?, kind: String, id: String) -> [String: Any]? {
        let rules = (pushRules?["global"] as? [String: Any])?[kind] as? [[String: Any]] ?? []
        return rules.first { $0["rule_id"] as? String == id }
    }

    /// `notify` mit dem Tweak `highlight` (ohne Wert oder `true`).
    private static func highlights(_ actions: Any?) -> Bool {
        guard let actions = actions as? [Any], actions.contains(where: { $0 as? String == "notify" })
        else { return false }
        return actions.contains { action in
            guard let tweak = action as? [String: Any], tweak["set_tweak"] as? String == "highlight"
            else { return false }
            return tweak["value"] as? Bool ?? true
        }
    }

    /// Kommt [pattern] im Text als ganzes Wort vor (Groß-/Kleinschreibung egal)?
    /// Mit [glob] stehen `*` und `?` für beliebige Zeichen wie in Push-Regeln.
    static func containsWord(_ text: String, pattern: String, glob: Bool) -> Bool {
        guard !text.isEmpty, !pattern.isEmpty else { return false }
        var regex = ""
        for character in pattern {
            switch character {
            case "*" where glob: regex += ".*?"
            case "?" where glob: regex += "."
            default: regex += NSRegularExpression.escapedPattern(for: String(character))
            }
        }
        let wrapped = "(?:^|[^\\p{L}\\p{N}_])\(regex)(?:[^\\p{L}\\p{N}_]|$)"
        return text.range(of: wrapped, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// „@marvin:example.org“ → „marvin“.
    private static func localpart(_ userId: String) -> String {
        let withoutSigil = userId.hasPrefix("@") ? String(userId.dropFirst()) : userId
        return withoutSigil.split(separator: ":").first.map(String.init) ?? userId
    }
}
