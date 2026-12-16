import Cocoa
import UniformTypeIdentifiers

/// Messenger (Teilen auf dem Mac): „Teilen → Omnigram“ aus Finder, Fotos,
/// Safari & Co. Die Extension legt das Geteilte in den Briefkasten der App
/// Group (ShareInbox.swift), öffnet die App mit `omnigram-share://incoming`
/// und schließt sich. In der App geht es weiter wie beim Teilen auf dem
/// iPhone: Chat wählen, das Geteilte liegt dann in der Eingabe
/// (lib/utils/mac_share_inbox.dart).
///
/// Vorschläge (Personen in der oberen Reihe) gibt es auf dem Mac nicht:
/// `NSExtensionContext.intent` ist dort nicht verfügbar, die Extension
/// erführe also nicht, wen man gewählt hat.
///
/// Eigene Oberfläche: nur ein kleiner Kreisel, solange kopiert wird.
class ShareViewController: NSViewController {

  override func loadView() {
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 64))
    let spinner = NSProgressIndicator()
    spinner.style = .spinning
    spinner.controlSize = .small
    spinner.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(spinner)
    NSLayoutConstraint.activate([
      spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])
    spinner.startAnimation(nil)
    self.view = view
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let inputItems = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
    guard let dir = try? ShareInbox.newShareDirectory() else {
      cancel()
      return
    }
    collect(inputItems, into: dir) { [weak self] items in
      self?.finish(items, dir: dir)
    }
  }

  // MARK: Einsammeln

  /// Liest alle Anhänge (parallel), Ergebnis in der Reihenfolge des Teilens.
  private func collect(
    _ inputItems: [NSExtensionItem], into dir: URL,
    done: @escaping ([ShareInbox.Item]) -> Void
  ) {
    let providers = inputItems.flatMap { $0.attachments ?? [] }
    var slots = [ShareInbox.Item?](repeating: nil, count: providers.count)
    let lock = NSLock()
    let group = DispatchGroup()
    for (index, provider) in providers.enumerated() {
      group.enter()
      Self.load(provider, into: dir) { item in
        lock.lock()
        slots[index] = item
        lock.unlock()
        group.leave()
      }
    }
    group.notify(queue: .main) {
      var items = slots.compactMap { $0 }
      // Nur Text ohne Anhang (manche Apps geben ihn so mit).
      if items.isEmpty {
        for item in inputItems {
          if let text = item.attributedContentText?.string,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          {
            items.append(ShareInbox.Item(type: "text", text: text))
          }
        }
      }
      done(items)
    }
  }

  /// Ein Anhang: Datei aus dem Finder, Bild oder Film, Link, Text, sonst
  /// irgendwelche Daten als Datei.
  private static func load(
    _ provider: NSItemProvider, into dir: URL,
    completion: @escaping (ShareInbox.Item?) -> Void
  ) {
    let types = provider.registeredTypeIdentifiers
    func registered(_ type: UTType) -> String? {
      types.first { UTType($0)?.conforms(to: type) == true }
    }

    if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
      provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
        completion(urlOf(item).flatMap { copyFile($0, into: dir) })
      }
      return
    }
    if let type = registered(.image) ?? registered(.audiovisualContent) {
      loadData(provider, type: type, into: dir, completion: completion)
      return
    }
    if let type = registered(.url) {
      provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
        guard let url = urlOf(item) else { return completion(nil) }
        completion(
          url.isFileURL
            ? copyFile(url, into: dir)
            : ShareInbox.Item(type: "url", text: url.absoluteString))
      }
      return
    }
    // Text vor Daten: Text ist auch `public.data`.
    if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
      provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
        completion(textOf(item).map { ShareInbox.Item(type: "text", text: $0) })
      }
      return
    }
    if let type = registered(.data) {
      loadData(provider, type: type, into: dir, completion: completion)
      return
    }
    completion(nil)
  }

  /// Bild, Film oder sonstige Daten als Datei; ohne Datei-Abbild (etwa ein
  /// Bild, das nur im Speicher liegt) über `loadItem`.
  private static func loadData(
    _ provider: NSItemProvider, type: String, into dir: URL,
    completion: @escaping (ShareInbox.Item?) -> Void
  ) {
    let suggested = provider.suggestedName
    provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
      // Die Datei gibt es nur bis zum Ende dieses Blocks: gleich kopieren.
      if let url = url,
        let item = copyFile(
          url, into: dir, name: fileName(suggested: suggested, fallback: url, type: type))
      {
        return completion(item)
      }
      provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
        completion(writeData(item, into: dir, suggested: suggested, type: type))
      }
    }
  }

  // MARK: Hilfen

  private static func urlOf(_ item: NSSecureCoding?) -> URL? {
    if let url = item as? URL { return url }
    if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
    if let string = item as? String { return URL(string: string) }
    return nil
  }

  private static func textOf(_ item: NSSecureCoding?) -> String? {
    let text: String?
    if let string = item as? String {
      text = string
    } else if let attributed = item as? NSAttributedString {
      text = attributed.string
    } else if let data = item as? Data {
      text = String(data: data, encoding: .utf8)
    } else {
      text = nil
    }
    guard let text = text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    return text
  }

  private static func fileName(suggested: String?, fallback: URL?, type: String) -> String {
    let ext = UTType(type)?.preferredFilenameExtension ?? fallback?.pathExtension ?? ""
    if let suggested = suggested, !suggested.isEmpty {
      return (suggested as NSString).pathExtension.isEmpty && !ext.isEmpty
        ? "\(suggested).\(ext)" : suggested
    }
    if let fallback = fallback { return fallback.lastPathComponent }
    return ext.isEmpty ? "file" : "file.\(ext)"
  }

  private static func mimeType(of url: URL) -> String? {
    UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
  }

  /// Kopiert eine Datei in den Ordner des Teilens; Ordner werden übergangen.
  private static func copyFile(_ source: URL, into dir: URL, name: String? = nil)
    -> ShareInbox.Item?
  {
    let scoped = source.startAccessingSecurityScopedResource()
    defer { if scoped { source.stopAccessingSecurityScopedResource() } }
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDirectory),
      !isDirectory.boolValue
    else { return nil }
    let target = ShareInbox.freeFileURL(in: dir, name: name ?? source.lastPathComponent)
    do {
      try FileManager.default.copyItem(at: source, to: target)
    } catch {
      NSLog("Omnigram Share: Datei nicht kopiert: \(error)")
      return nil
    }
    return ShareInbox.Item(type: "file", file: target.lastPathComponent, mime: mimeType(of: target))
  }

  private static func writeData(
    _ item: NSSecureCoding?, into dir: URL, suggested: String?, type: String
  ) -> ShareInbox.Item? {
    if let url = urlOf(item), url.isFileURL {
      return copyFile(url, into: dir, name: fileName(suggested: suggested, fallback: url, type: type))
    }
    let data: Data
    let name: String
    if let raw = item as? Data {
      data = raw
      name = fileName(suggested: suggested, fallback: nil, type: type)
    } else if let image = item as? NSImage, let tiff = image.tiffRepresentation,
      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    {
      data = png
      name = fileName(suggested: suggested, fallback: nil, type: UTType.png.identifier)
    } else {
      return nil
    }
    let target = ShareInbox.freeFileURL(in: dir, name: name)
    do {
      try data.write(to: target)
    } catch {
      NSLog("Omnigram Share: Daten nicht geschrieben: \(error)")
      return nil
    }
    return ShareInbox.Item(type: "file", file: target.lastPathComponent, mime: mimeType(of: target))
  }

  // MARK: Abschluss

  private func finish(_ items: [ShareInbox.Item], dir: URL) {
    guard !items.isEmpty else {
      try? FileManager.default.removeItem(at: dir)
      cancel()
      return
    }
    do {
      try ShareInbox.writeManifest(
        ShareInbox.Manifest(created: Date().timeIntervalSince1970, items: items), to: dir)
    } catch {
      NSLog("Omnigram Share: Manifest nicht geschrieben: \(error)")
      try? FileManager.default.removeItem(at: dir)
      cancel()
      return
    }
    openApp { [weak self] in
      self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
  }

  private func cancel() {
    extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
  }

  /// Öffnet die App, in der diese Extension steckt
  /// (`Omnigram.app/Contents/PlugIns/Omnigram Share.appex`), damit das
  /// Geteilte nicht bei einer anderen Omnigram-Kopie landet.
  private func openApp(then done: @escaping () -> Void) {
    var components = URLComponents()
    components.scheme = ShareInbox.urlScheme
    components.host = "incoming"
    guard let url = components.url else { return done() }
    let app = Bundle.main.bundleURL
      .deletingLastPathComponent()  // PlugIns
      .deletingLastPathComponent()  // Contents
      .deletingLastPathComponent()  // Omnigram.app
    guard app.pathExtension == "app" else {
      NSWorkspace.shared.open(url)
      return done()
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration) {
      _, error in
      DispatchQueue.main.async {
        if let error = error {
          NSLog("Omnigram Share: App nicht direkt geöffnet: \(error)")
          NSWorkspace.shared.open(url)
        }
        done()
      }
    }
  }
}
