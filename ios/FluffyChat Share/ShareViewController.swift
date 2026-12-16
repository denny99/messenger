// If you get no such module 'receive_sharing_intent' error.
// Go to Build Phases of your Runner target and
// move `Embed Foundation Extension` to the top of `Thin Binary`.
import Intents
import receive_sharing_intent

class ShareViewController: RSIShareViewController {

    /// Messenger (Teilen): die Unterhaltung des Vorschlags, den man in der
    /// oberen Reihe des Teilen-Fensters angetippt hat (`person:<Schlüssel>`
    /// oder Raum-ID, siehe SiriConversations.conversationIdentifier); nil beim
    /// Teilen über das Symbol der App.
    private var suggestedConversation: String? {
        guard let intent = extensionContext?.intent as? INSendMessageIntent,
            let conversation = intent.conversationIdentifier, !conversation.isEmpty
        else { return nil }
        return conversation
    }

    // Use this method to return false if you don't want to redirect to host app automatically.
    // Default is true
    override func shouldAutoRedirect() -> Bool {
        // Messenger (Teilen): immer gleich in die App. Das Fenster des Plugins
        // (englisch, ohne Auswahl des Chats) bringt nichts; in der App wählt
        // man Person oder Gruppe und schreibt dort den Text dazu. Mit einem
        // Vorschlag ist der Chat schon gewählt.
        return true
    }

    // Messenger (Teilen): vor dem Sprung in die App die Unterhaltung merken
    // (oder einen alten Wert löschen); die App holt sie mit den Dateien ab
    // (`takeSharedConversation`, lib/utils/share_suggestions.dart).
    override func saveAndRedirect(message: String? = nil) {
        // Messenger (Teilen): Beim automatischen Sprung ruft das Plugin das aus
        // dem Rückruf von `loadItem` auf, also auf einem Hintergrund-Thread.
        // `UIApplication.open` und `completeRequest` brauchen den Haupt-Thread,
        // sonst öffnet sich die App nicht und das Teilen-Fenster hängt.
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.saveAndRedirect(message: message) }
            return
        }
        SiriConversations.storeSharedConversation(suggestedConversation)
        super.saveAndRedirect(message: message)
    }

}
