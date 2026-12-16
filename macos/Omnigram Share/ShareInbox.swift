import Foundation

/// Messenger (Teilen auf dem Mac): der Briefkasten zwischen der Share
/// Extension „Omnigram Share“ und der App. Gehört zu beiden Targets.
///
/// Die Extension legt je Teilen einen Ordner `Shared/<uuid>/` im Container der
/// App Group an, kopiert die Dateien hinein und schreibt zuletzt
/// `manifest.json` (was geteilt wurde, in der Reihenfolge des Teilens). Dann
/// öffnet sie die App mit `omnigram-share://incoming`. Die App holt alle
/// Manifeste ab (`takeAll`, Kanal `com.deltastone.chat/share` in
/// MainFlutterWindow.swift) und löscht sie dabei; die Dateien bleiben liegen,
/// bis sie gesendet sind, und gehen beim Abholen einen Tag später weg.
enum ShareInbox {
  /// App Group beider Targets, mit Team-Präfix: die Erweiterung braucht
  /// dafür kein eigenes Profil, und das Profil der App deckt sie über
  /// `E59CLLVNGE.*` ab, seit die Capability App Groups im Projekt steht.
  /// Eine App-Gruppe, die das Profil der App nicht abdeckt, sperrt ihr den
  /// Schlüsselbund (-34018) und damit den Schlüssel der Datenbank.
  static let appGroup = "E59CLLVNGE.com.deltastone.chat-dev"

  /// Schema, mit dem die Extension die App öffnet (Runner/Info.plist).
  static let urlScheme = "omnigram-share"

  static let manifestName = "manifest.json"

  /// So lange bleiben die Dateien eines Teilens liegen.
  static let keepFor: TimeInterval = 24 * 60 * 60

  /// Ein geteiltes Stück: `file` (Datei im Ordner des Teilens), `text` oder `url`.
  struct Item: Codable {
    var type: String
    var file: String?
    var mime: String?
    var text: String?
  }

  struct Manifest: Codable {
    var created: Double
    var items: [Item]
  }

  static var root: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("Shared", isDirectory: true)
  }

  /// Neuer, leerer Ordner für ein Teilen.
  static func newShareDirectory() throws -> URL {
    guard let root = root else { throw CocoaError(.fileNoSuchFile) }
    let dir = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// Zuletzt geschrieben: erst mit dem Manifest gilt ein Teilen als fertig.
  static func writeManifest(_ manifest: Manifest, to dir: URL) throws {
    let data = try JSONEncoder().encode(manifest)
    try data.write(to: dir.appendingPathComponent(manifestName), options: .atomic)
  }

  /// Ein freier Dateiname im Ordner (bei gleichen Namen mit „-2“, „-3“ …).
  static func freeFileURL(in dir: URL, name: String) -> URL {
    let cleaned = name.replacingOccurrences(of: "/", with: "-")
    let base = cleaned.isEmpty ? "file" : cleaned
    var url = dir.appendingPathComponent(base)
    var n = 2
    while FileManager.default.fileExists(atPath: url.path) {
      let ext = (base as NSString).pathExtension
      let stem = (base as NSString).deletingPathExtension
      url = dir.appendingPathComponent(ext.isEmpty ? "\(stem)-\(n)" : "\(stem)-\(n).\(ext)")
      n += 1
    }
    return url
  }

  /// App: alle fertigen Teilen, das älteste zuerst, als Liste für Dart
  /// (`type`, `path` mit absolutem Pfad, `mimeType`, `text`). Die Manifeste
  /// sind danach weg; alte Ordner räumt der Aufruf mit auf.
  static func takeAll() -> [[String: String]] {
    guard let root = root else { return [] }
    let fm = FileManager.default
    let dirs =
      (try? fm.contentsOfDirectory(
        at: root, includingPropertiesForKeys: [.contentModificationDateKey],
        options: [.skipsHiddenFiles])) ?? []
    var manifests: [(dir: URL, manifest: Manifest)] = []
    let now = Date()
    for dir in dirs {
      let manifestURL = dir.appendingPathComponent(manifestName)
      if let data = try? Data(contentsOf: manifestURL),
        let manifest = try? JSONDecoder().decode(Manifest.self, from: data)
      {
        try? fm.removeItem(at: manifestURL)
        if now.timeIntervalSince1970 - manifest.created < keepFor {
          manifests.append((dir, manifest))
          continue
        }
      }
      // Abgeholt (oder liegen geblieben) und älter als einen Tag: weg damit.
      let modified =
        (try? dir.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate ?? now
      if now.timeIntervalSince(modified) > keepFor {
        try? fm.removeItem(at: dir)
      }
    }
    manifests.sort { $0.manifest.created < $1.manifest.created }
    var result: [[String: String]] = []
    for (dir, manifest) in manifests {
      for item in manifest.items {
        var entry: [String: String] = ["type": item.type]
        if let file = item.file {
          entry["path"] = dir.appendingPathComponent(file).path
        }
        if let mime = item.mime { entry["mimeType"] = mime }
        if let text = item.text { entry["text"] = text }
        result.append(entry)
      }
    }
    return result
  }
}
