// If you get no such module 'receive_sharing_intent' error.
// Go to Build Phases of your Runner target and
// move `Embed Foundation Extension` to the top of `Thin Binary`.
import Intents
import UIKit
import UniformTypeIdentifiers
import receive_sharing_intent

/// Messenger (Teilen): nimmt Geteiltes an, legt es in der App Group ab und
/// springt in die App; dort wählt man Person oder Gruppe.
///
/// Ersetzt `RSIShareViewController` aus receive_sharing_intent, nur das Format
/// der Übergabe bleibt (`ShareKey`, `SharedMediaFile`). Die Vorlage zeigte beim
/// Laden nichts an (ein Video aus iCloud sah aus wie ein hängendes Fenster),
/// wartete bei unerwarteten Daten für immer, verwarf ein Video, wenn sein
/// Vorschaubild nicht gelang, und sprang schon beim letzten Anhang los, auch
/// wenn andere noch luden.
class ShareViewController: UIViewController {

    private let status = UILabel()
    private let bar = UIProgressView(progressViewStyle: .default)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))

    /// Laufende Ladevorgänge, zum Anzeigen und Abbrechen.
    private var loads: [Progress] = []
    /// Nur als Merker für den Abbruch; die Rückrufe fragen ihn auf anderen
    /// Threads ab, und `Progress` darf das.
    private let job = Progress(totalUnitCount: 1)
    private var folder: URL?
    private var timer: Timer?
    private var started = false
    private var finished = false

    /// Die Unterhaltung des Vorschlags, den man in der oberen Reihe des
    /// Teilen-Fensters angetippt hat (`person:<Schlüssel>` oder Raum-ID, siehe
    /// SiriConversations.conversationIdentifier); nil beim Teilen über das
    /// Symbol der App.
    private var suggestedConversation: String? {
        guard let intent = extensionContext?.intent as? INSendMessageIntent,
            let conversation = intent.conversationIdentifier, !conversation.isEmpty
        else { return nil }
        return conversation
    }

    // MARK: - Ablauf

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        setUpCard()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true

        // Fotos sind sofort da; die Karte kommt nur, wenn es länger dauert.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, !self.finished else { return }
            UIView.animate(withDuration: 0.15) { self.card.alpha = 1 }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.updateProgress()
        }
        load()
    }

    private func load() {
        let providers = (extensionContext?.inputItems ?? [])
            .compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] }
        guard let folder = SharedFolder.create() else {
            fail()
            return
        }
        self.folder = folder

        // Reihenfolge wie ausgewählt; jeder Anhang meldet sich genau einmal.
        var results = [SharedMediaFile?](repeating: nil, count: providers.count)
        let group = DispatchGroup()
        for (index, provider) in providers.enumerated() {
            group.enter()
            let progress = AttachmentLoader(provider: provider, folder: folder, job: job).load { file in
                DispatchQueue.main.async {
                    results[index] = file
                    group.leave()
                }
            }
            if let progress { loads.append(progress) }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self, !self.finished else { return }
            let files = results.compactMap { $0 }
            files.isEmpty ? self.fail() : self.openApp(with: files)
        }
    }

    /// Legt die Übergabe ab und springt in die App. Auf dem Haupt-Thread, sonst
    /// öffnet sich die App nicht.
    private func openApp(with files: [SharedMediaFile]) {
        finished = true
        timer?.invalidate()

        // Die App holt beides ab (Plugin, `takeSharedConversation` in
        // lib/utils/share_suggestions.dart); ein alter Wert wird gelöscht.
        SiriConversations.storeSharedConversation(suggestedConversation)
        let defaults = UserDefaults(suiteName: SiriConversations.appGroup)
        defaults?.set(try? JSONEncoder().encode(files), forKey: kUserDefaultsKey)
        defaults?.removeObject(forKey: kUserDefaultsMessageKey)

        let app = Bundle.main.bundleIdentifier?
            .split(separator: ".").dropLast().joined(separator: ".")
        if let app, let url = URL(string: "\(kSchemePrefix)-\(app):share") {
            var responder: UIResponder? = self
            while let current = responder {
                if let application = current as? UIApplication {
                    application.open(url, options: [:], completionHandler: nil)
                    break
                }
                responder = current.next
            }
        }
        extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }

    private func fail() {
        finished = true
        timer?.invalidate()
        removeFolder()
        spinner.stopAnimating()
        bar.isHidden = true
        status.text = String(localized: "Couldn't share this", comment: "Share extension: loading failed")
        card.alpha = 1
    }

    @objc private func cancel() {
        finished = true
        timer?.invalidate()
        job.cancel()
        loads.forEach { $0.cancel() }
        removeFolder()
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }

    private func removeFolder() {
        if let folder { try? FileManager.default.removeItem(at: folder) }
    }

    // MARK: - Anzeige

    private func updateProgress() {
        guard !loads.isEmpty else { return }
        let done = loads.map(\.fractionCompleted).reduce(0, +) / Double(loads.count)
        // Über die Grenze zur anderen App meldet iOS den Fortschritt nicht immer;
        // ein Balken, der bei 0 steht, sähe nach Hängen aus.
        guard done > 0 else { return }
        if bar.isHidden {
            UIView.animate(withDuration: 0.15) { self.bar.isHidden = false }
        }
        bar.setProgress(Float(done), animated: true)
    }

    private func setUpCard() {
        status.text = String(localized: "Preparing…", comment: "Share extension: loading the shared files")
        status.font = .preferredFont(forTextStyle: .headline)
        status.adjustsFontForContentSizeCategory = true
        status.numberOfLines = 0
        status.textAlignment = .center
        spinner.startAnimating()
        bar.isHidden = true

        let button = UIButton(type: .system)
        button.setTitle(String(localized: "Cancel", comment: "Share extension"), for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .body)
        button.addTarget(self, action: #selector(cancel), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [spinner, status, bar, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        card.alpha = 0
        card.layer.cornerRadius = 20
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(stack)
        view.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 260),
            stack.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor, constant: -14),
            stack.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor, constant: -20),
            bar.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }
}

/// Ein Ordner je Teilen-Vorgang in der App Group. So überschreiben sich
/// gleichnamige Dateien nicht (Fotos heißen oft gleich, wenn sie bearbeitet
/// sind), und alte lassen sich wegräumen.
private enum SharedFolder {
    static func create() -> URL? {
        let manager = FileManager.default
        guard
            let root = manager.containerURL(
                forSecurityApplicationGroupIdentifier: SiriConversations.appGroup
            )?.appendingPathComponent("Shared", isDirectory: true)
        else { return nil }

        // Einen Tag bleibt Geteiltes liegen: Die App liest es erst beim Senden.
        let old = try? manager.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.creationDateKey]
        )
        for folder in old ?? [] {
            let created = try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate
            if let created, created < Date(timeIntervalSinceNow: -24 * 60 * 60) {
                try? manager.removeItem(at: folder)
            }
        }

        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        } catch {
            NSLog("Teilen: Ordner nicht angelegt: \(error)")
            return nil
        }
    }
}

/// Lädt einen Anhang und ruft immer genau einmal zurück, mit nil, wenn es
/// nicht ging.
private struct AttachmentLoader {
    let provider: NSItemProvider
    let folder: URL
    let job: Progress

    func load(completion: @escaping (SharedMediaFile?) -> Void) -> Progress? {
        let type = SharedMediaType.allCases.first {
            provider.hasItemConformingToTypeIdentifier($0.toUTTypeIdentifier)
        }
        guard let type else {
            NSLog("Teilen: unbekannter Anhang \(provider.registeredTypeIdentifiers)")
            completion(nil)
            return nil
        }
        guard type == .image || type == .video else {
            loadItem(type, completion: completion)
            return nil
        }
        // Meldet den Fortschritt, auch beim Laden aus iCloud. Die Datei gilt nur
        // bis zum Ende des Rückrufs, deshalb gleich verschieben.
        return provider.loadFileRepresentation(forTypeIdentifier: type.toUTTypeIdentifier) {
            url, error in
            // Den Abbruch meldet iOS als gewöhnlichen Ladefehler; ohne diese
            // Frage lüde der zweite Weg unten alles noch einmal.
            guard !job.isCancelled else {
                completion(nil)
                return
            }
            if let url, let file = store(url, type: type, move: true) {
                completion(file)
                return
            }
            // Manche Apps geben ein Bild nur direkt heraus, nicht als Datei.
            NSLog("Teilen: nicht als Datei lesbar: \((error as NSError?)?.underlyingErrors ?? [])")
            loadItem(type, completion: completion)
        }
    }

    private func loadItem(
        _ type: SharedMediaType, completion: @escaping (SharedMediaFile?) -> Void
    ) {
        provider.loadItem(forTypeIdentifier: type.toUTTypeIdentifier, options: nil) { item, error in
            guard !job.isCancelled else {
                completion(nil)
                return
            }
            let file = file(from: item, type: type)
            if file == nil {
                NSLog("Teilen: Anhang nicht lesbar: \(String(describing: error))")
            }
            completion(file)
        }
    }

    private func file(from item: NSSecureCoding?, type: SharedMediaType) -> SharedMediaFile? {
        switch item {
        case let url as URL where url.isFileURL:
            // Auch eine Textdatei kommt als Datei, nicht als Text.
            return store(url, type: type == .text || type == .url ? .file : type, move: false)
        case let url as URL:
            return SharedMediaFile(path: url.absoluteString, type: .url)
        case let text as String:
            return literal(text, type: type)
        case let text as NSAttributedString:
            return literal(text.string, type: type)
        case let image as UIImage:
            return image.pngData().flatMap { write($0, name: "image.png", type: .image) }
        case let data as Data:
            if type == .text || type == .url {
                return String(data: data, encoding: .utf8).flatMap { literal($0, type: type) }
            }
            let fileExtension = provider.registeredTypeIdentifiers
                .lazy.compactMap { UTType($0)?.preferredFilenameExtension }.first
            return write(data, name: "file.\(fileExtension ?? "bin")", type: type)
        default:
            return nil
        }
    }

    private func literal(_ text: String, type: SharedMediaType) -> SharedMediaFile? {
        guard !text.isEmpty else { return nil }
        return SharedMediaFile(
            path: text, mimeType: type == .text ? "text/plain" : nil, type: type == .url ? .url : .text
        )
    }

    private func write(_ data: Data, name: String, type: SharedMediaType) -> SharedMediaFile? {
        let target = freeTarget(for: name)
        do {
            try data.write(to: target)
            return shared(target, type: type)
        } catch {
            NSLog("Teilen: nicht geschrieben: \(error)")
            return nil
        }
    }

    private func store(_ url: URL, type: SharedMediaType, move: Bool) -> SharedMediaFile? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let target = freeTarget(for: url.lastPathComponent)
        do {
            if move, (try? FileManager.default.moveItem(at: url, to: target)) != nil {
                return shared(target, type: type)
            }
            try FileManager.default.copyItem(at: url, to: target)
            return shared(target, type: type)
        } catch {
            NSLog("Teilen: nicht kopiert: \(error)")
            return nil
        }
    }

    /// Ein eigener Unterordner je Anhang, so behält jede Datei ihren Namen.
    private func freeTarget(for name: String) -> URL {
        let own = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        return own.appendingPathComponent(name.isEmpty ? "file" : name)
    }

    /// Flutter erwartet den Pfad ohne URL-Kodierung, das Plugin am Anfang
    /// `file://`.
    private func shared(_ url: URL, type: SharedMediaType) -> SharedMediaFile {
        SharedMediaFile(path: "file://\(url.path)", mimeType: url.mimeType(), type: type)
    }
}
