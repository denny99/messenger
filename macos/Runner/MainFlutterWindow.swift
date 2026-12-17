import Cocoa
import Contacts
import FlutterMacOS
import UserNotifications
import WebKit
import webview_flutter_wkwebview

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Messenger: nicht schmaler als ein Handy (iPhone 393 pt); darunter
    // schieben sich Kopfzeile und Eingabe ineinander.
    self.contentMinSize = NSSize(width: 400, height: 520)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerWebCookiesChannel(
      messenger: flutterViewController.engine.binaryMessenger, registry: flutterViewController)
    registerBadgeChannel(messenger: flutterViewController.engine.binaryMessenger)
    registerFilesChannel(messenger: flutterViewController.engine.binaryMessenger)
    registerContactsChannel(messenger: flutterViewController.engine.binaryMessenger)
    MessengerLinks.shared.register(messenger: flutterViewController.engine.binaryMessenger)
    SharedItems.shared.register(messenger: flutterViewController.engine.binaryMessenger)
    AppIconMenu.shared.register(messenger: flutterViewController.engine.binaryMessenger)
    registerSeasonIconChannel(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  /// Messenger: Schließen (roter Knopf, Cmd-W) blendet die App nur aus, sonst
  /// kämen keine Mitteilungen mehr. Dock, Symbol in der Menüleiste, Cmd-Tab und
  /// Mitteilungen holen sie zurück, Cmd-Q beendet sie. Im Vollbild lässt sich eine App nicht ausblenden: dort
  /// verlässt der erste Klick nur das Vollbild.
  @objc func windowShouldClose(_ sender: NSWindow) -> Bool {
    if styleMask.contains(.fullScreen) {
      toggleFullScreen(nil)
    } else {
      NSApp.hide(nil)
    }
    return false
  }
}

/// Saison-Symbol (lib/seasons/season_icon.dart) im Dock: `setSeasonIcon` mit
/// dem Namen einer Saison setzt `NSApp.applicationIconImage` auf das Bild
/// `SeasonIcon-<saison>` aus dem Asset-Katalog (in der Mac-Form des AppIcon,
/// erzeugt von assets/logo/seasons/gen.py); nil stellt das normale Symbol her.
///
/// Grenze: Das wirkt nur, solange die App läuft. Ist sie beendet, zeigen Dock
/// und Finder wieder das Symbol aus dem Bundle. Das Bundle bleibt bewusst
/// unverändert: `NSWorkspace.setIcon` schriebe in die App und bräche ihre
/// Code-Signatur.
func registerSeasonIconChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/app_icon", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    guard call.method == "setSeasonIcon" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let season = call.arguments as? String else {
      NSApp.applicationIconImage = nil
      result(true)
      return
    }
    guard let image = NSImage(named: "SeasonIcon-\(season)") else {
      result(FlutterError(code: "unknown_season", message: season, details: nil))
      return
    }
    NSApp.applicationIconImage = image
    result(true)
  }
}

/// Zahl am Dock-Symbol (lib/utils/notifications/push_helper.dart). Eine Mitteilung mit
/// badgeNumber setzt sie über das Mitteilungssystem; dockTile.badgeLabel allein
/// räumt die dann nicht immer weg. Deshalb beides setzen.
func registerBadgeChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/badge", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    guard call.method == "set", let count = call.arguments as? Int else {
      result(FlutterMethodNotImplemented)
      return
    }
    NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    if #available(macOS 13.0, *) {
      UNUserNotificationCenter.current().setBadgeCount(count) { _ in }
    }
    result(nil)
  }
}

/// Messenger: gespeicherte Datei im Finder zeigen (lib/utils/reveal_file.dart).
/// Der Ort kommt aus dem Sichern-Dialog, die App darf ihn also anfassen.
func registerFilesChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/files", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    guard call.method == "reveal", let path = call.arguments as? String else {
      result(FlutterMethodNotImplemented)
      return
    }
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    result(nil)
  }
}

/// Kanal für den Netz-Login (lib/networks/web_cookies.dart): liest und löscht
/// die Cookies der eingebetteten Webansicht. Googles Anmelde-Cookies sind
/// HttpOnly und per JavaScript nicht erreichbar.
func registerWebCookiesChannel(messenger: FlutterBinaryMessenger, registry: FlutterPluginRegistry) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/web_cookies", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    let store = WKWebsiteDataStore.default()
    switch call.method {
    case "getAll":
      store.httpCookieStore.getAllCookies { cookies in
        result(cookies.map {
          ["name": $0.name, "value": $0.value, "domain": $0.domain, "path": $0.path]
        })
      }
    case "clear":
      store.removeData(
        ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: Date.distantPast
      ) { result(nil) }
    case "hidePasskeys":
      guard let id = call.arguments as? Int,
        let webView = FWFWebViewFlutterWKWebViewExternalAPI.webView(
          forIdentifier: Int64(id), withPluginRegistry: registry)
      else {
        result(FlutterError(code: "web_cookies", message: "web view not found", details: nil))
        return
      }
      webView.configuration.userContentController.addUserScript(hidePasskeysScript)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Läuft in der Google-Anmeldung vor jedem Seitenaufruf (WebCookies.hidePasskeys).
/// Ohne WebAuthn bietet Google das Passwort an, statt auf einen Passkey zu
/// warten, den Apple einer eingebetteten Webansicht nicht gibt.
let hidePasskeysScript = WKUserScript(
  source: """
    delete window.PublicKeyCredential;
    if (navigator.credentials) {
      const unavailable = () => Promise.reject(new DOMException('', 'NotAllowedError'));
      navigator.credentials.get = unavailable;
      navigator.credentials.create = unavailable;
    }
    """,
  injectionTime: .atDocumentStart, forMainFrameOnly: false)

/// matrix:-Links (lib/contacts/messenger_links.dart), etwa der Link
/// „Messenger“ aus dem Adressbuch. Auf iOS reicht Flutter geöffnete URLs selbst
/// an den Router, auf macOS nicht: hier kommen sie über
/// FlutterAppDelegate.application(_:open:) an. Bis die App mit takePending
/// abholt (Kaltstart), bleiben sie liegen.
final class MessengerLinks: NSObject, FlutterAppLifecycleDelegate {
  static let shared = MessengerLinks()
  private var channel: FlutterMethodChannel?
  private var pending: [String] = []
  private var ready = false

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.deltastone.chat/links", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self, call.method == "takePending" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.ready = true
      result(self.pending)
      self.pending.removeAll()
    }
    self.channel = channel
    (NSApplication.shared.delegate as? FlutterAppDelegate)?.addApplicationLifecycleDelegate(self)
  }

  func handleOpen(_ urls: [URL]) -> Bool {
    let links = urls.filter { $0.scheme == "matrix" }.map { $0.absoluteString }
    if links.isEmpty { return false }
    if ready {
      links.forEach { channel?.invokeMethod("open", arguments: $0) }
    } else {
      pending.append(contentsOf: links)
    }
    return true
  }
}

/// Teilen auf dem Mac: Die Share Extension „Omnigram Share“ legt das
/// Geteilte in den Briefkasten der App Group (Omnigram Share/ShareInbox.swift)
/// und öffnet die App mit `omnigram-share://incoming`. Die App kommt nach
/// vorn und meldet `shared`; Dart holt mit `takeSharedItems` ab
/// (lib/utils/mac_share_inbox.dart). Beim Kaltstart holt Dart von selbst ab,
/// sobald die Chatliste steht.
final class SharedItems: NSObject, FlutterAppLifecycleDelegate {
  static let shared = SharedItems()
  private var channel: FlutterMethodChannel?
  private var ready = false

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.deltastone.chat/share", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "takeSharedItems" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.ready = true
      result(ShareInbox.takeAll())
    }
    self.channel = channel
    (NSApplication.shared.delegate as? FlutterAppDelegate)?.addApplicationLifecycleDelegate(self)
  }

  func handleOpen(_ urls: [URL]) -> Bool {
    guard urls.contains(where: { $0.scheme == ShareInbox.urlScheme }) else { return false }
    NSApp.unhide(nil)
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first { $0 is MainFlutterWindow }?.makeKeyAndOrderFront(nil)
    if ready {
      channel?.invokeMethod("shared", arguments: nil)
    }
    return true
  }
}

/// Menü am Dock-Symbol und am Symbol in der Menüleiste
/// (lib/utils/app_icon_menu.dart): „Alles als gelesen markieren“ und die
/// ungelesenen Chats; in der Menüleiste dazu „Fenster öffnen“ und „Beenden“
/// wie im Tray unter Linux (linux/runner/tray_icon.cc). Das Symbol dort zeigt
/// die Zahl der ungelesenen Chats. Die App schickt die Liste nach jedem
/// Sync, dazu die festen Texte in ihrer Sprache (`labels`); bis dahin gelten
/// die Texte aus Runner/Localizable.xcstrings in der Sprache des Systems.
/// Eine Auswahl geht als `read_all` oder `room:<id>` zurück und bringt
/// die App nach vorn.
final class AppIconMenu: NSObject, NSMenuDelegate {
  static let shared = AppIconMenu()
  private static let maxRooms = 15
  private var channel: FlutterMethodChannel?
  private var rooms: [(id: String, title: String, count: Int)] = []
  private var labels: [String: String] = [:]
  private var pending: String?
  private var ready = false
  private var statusItem: NSStatusItem?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.deltastone.chat/app_menu", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "setItems":
        let args = call.arguments as? [String: Any] ?? [:]
        let list = args["rooms"] as? [[String: Any]] ?? []
        self.labels = args["labels"] as? [String: String] ?? [:]
        self.rooms = list.compactMap { item in
          guard let id = item["id"] as? String else { return nil }
          return (id, item["title"] as? String ?? id, item["count"] as? Int ?? 1)
        }
        self.updateStatusItem()
        result(nil)
      case "takePending":
        self.ready = true
        result(self.pending)
        self.pending = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
    installStatusItem()
  }

  func dockMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    addRoomItems(to: menu)
    return menu
  }

  /// Symbol in der Menüleiste. Das Menü baut menuNeedsUpdate bei jedem Öffnen
  /// neu, damit es die Chats vom letzten Sync zeigt.
  private func installStatusItem() {
    guard statusItem == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let button = item.button {
      // Logo als Template (Assets.xcassets/StatusBarIcon, aus
      // assets/logo/vector/logo_statusbar.svg): macOS färbt es passend zur
      // Menüleiste.
      let image = NSImage(named: "StatusBarIcon")
      image?.isTemplate = true
      image?.size = NSSize(width: 18, height: 18)
      image?.accessibilityDescription = "Omnigram"
      button.image = image
      button.imagePosition = .imageLeading
    }
    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.delegate = self
    item.menu = menu
    statusItem = item
    updateStatusItem()
  }

  private func updateStatusItem() {
    statusItem?.button?.title = rooms.isEmpty ? "" : " \(rooms.count)"
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    let open = NSMenuItem(
      title: labels["openWindow"]
        ?? String(localized: "Open window", comment: "Menu bar icon: show the window"),
      action: #selector(openWindow), keyEquivalent: "")
    open.target = self
    menu.addItem(open)
    menu.addItem(.separator())
    addRoomItems(to: menu)
    menu.addItem(.separator())
    let quit = NSMenuItem(
      title: labels["quit"]
        ?? String(localized: "Quit", comment: "Menu bar icon: quit the app"),
      action: #selector(quit), keyEquivalent: "")
    quit.target = self
    menu.addItem(quit)
  }

  @objc private func openWindow() { showWindow() }

  @objc private func quit() { NSApp.terminate(nil) }

  private func showWindow() {
    NSApp.unhide(nil)
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first { $0 is MainFlutterWindow }?.makeKeyAndOrderFront(nil)
  }

  private func addRoomItems(to menu: NSMenu) {
    let readAll = NSMenuItem(
      title: labels["readAll"]
        ?? String(localized: "Mark all as read", comment: "Dock menu item"),
      action: #selector(readAll),
      keyEquivalent: "")
    readAll.target = self
    readAll.isEnabled = !rooms.isEmpty
    menu.addItem(readAll)
    if rooms.isEmpty { return }
    menu.addItem(.separator())
    let header = NSMenuItem(
      title: labels["unread"] ?? String(localized: "Unread", comment: "Dock menu header"),
      action: nil, keyEquivalent: "")
    header.isEnabled = false
    menu.addItem(header)
    for room in rooms.prefix(Self.maxRooms) {
      let item = NSMenuItem(
        title: "\(room.title) (\(room.count))", action: #selector(openRoom(_:)),
        keyEquivalent: "")
      item.target = self
      item.representedObject = room.id
      item.indentationLevel = 1
      menu.addItem(item)
    }
    if rooms.count > Self.maxRooms {
      let more = NSMenuItem(
        title: labels["more"]
          ?? String(
            localized: "… and \(rooms.count - Self.maxRooms) more",
            comment: "Dock menu: chats not listed"),
        action: nil,
        keyEquivalent: "")
      more.isEnabled = false
      more.indentationLevel = 1
      menu.addItem(more)
    }
  }

  @objc private func readAll() { send("read_all", activate: false) }

  @objc private func openRoom(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    send("room:\(id)", activate: true)
  }

  private func send(_ action: String, activate: Bool) {
    if activate { showWindow() }
    if ready {
      channel?.invokeMethod("action", arguments: action)
    } else {
      pending = action
    }
  }
}

/// Kanal für die Kontakte (lib/contacts/contact_book.dart): liest das
/// Adressbuch, damit die App die Chats aus allen Netzen den Personen zuordnen
/// und Anrufe und SMS starten kann, und ergänzt Kontakte um die Chats. Gefragt
/// wird erst, wenn die Seite Kontakte aufgeht, nie beim Start.
///
/// Schreiben nur hinzufügend: addToContact und createContact legen Nummern,
/// Profile und Links an, die noch fehlen, und löschen oder überschreiben nie.
func registerContactsChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/contacts", binaryMessenger: messenger)
  let store = CNContactStore()
  // Ändert sich das Adressbuch (Kontakte-App, iCloud, diese App selbst),
  // liest Dart es neu; vorher sah man einen neuen Namen erst nach einem
  // Neustart. iOS stellt die Meldung beim Zurückkehren in die App zu.
  NotificationCenter.default.addObserver(
    forName: .CNContactStoreDidChange, object: nil, queue: .main
  ) { _ in
    channel.invokeMethod("changed", arguments: nil)
  }
  channel.setMethodCallHandler { call, result in
    switch call.method {
    case "status":
      result(contactsAuthorizationStatus())
    case "requestAccess":
      store.requestAccess(for: .contacts) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "getAll":
      replyInBackground(result) { try fetchAllContacts(store: store) }
    case "addToContact":
      let args = call.arguments as? [String: Any] ?? [:]
      replyInBackground(result) {
        try addToContact(
          store: store, id: args["id"] as? String ?? "",
          payload: args["payload"] as? [String: Any] ?? [:])
      }
    case "createContact":
      let payload = call.arguments as? [String: Any] ?? [:]
      replyInBackground(result) { try createContact(store: store, payload: payload) }
    case "defaultContainer":
      replyInBackground(result) { try defaultContainer(store: store) }
    case "containers":
      replyInBackground(result) { try listContainers(store: store) }
    case "openContact":
      // Kontakte-App öffnen, beim Kontakt mit dieser Kennung.
      let id = call.arguments as? String ?? ""
      guard !id.isEmpty, let url = URL(string: "addressbook://\(id)") else {
        result(false)
        return
      }
      result(NSWorkspace.shared.open(url))
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Arbeitet im Hintergrund (das Adressbuch kann groß sein) und antwortet auf
/// dem Hauptthread; Fehler gehen als FlutterError "contacts" zurück.
private func replyInBackground(
  _ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?
) {
  DispatchQueue.global(qos: .userInitiated).async {
    do {
      let value = try work()
      DispatchQueue.main.async { result(value) }
    } catch {
      DispatchQueue.main.async {
        result(FlutterError(code: "contacts", message: error.localizedDescription, details: nil))
      }
    }
  }
}

private func contactsAuthorizationStatus() -> String {
  let status = CNContactStore.authorizationStatus(for: .contacts)
  switch status {
  case .authorized: return "authorized"
  case .notDetermined: return "notDetermined"
  case .denied, .restricted: return "denied"
  default:
    // .limited (rawValue 4) gibt es erst ab iOS 18, das Deployment-Ziel ist älter.
    return status.rawValue == 4 ? "limited" : "denied"
  }
}

private func containerTypeName(_ type: CNContainerType) -> String {
  switch type {
  case .local: return "local"
  case .exchange: return "exchange"
  case .cardDAV: return "cardDAV"
  default: return "unassigned"
  }
}

/// Konto je Kontakt, damit die App vor dem Schreiben sagen kann, wohin es
/// geht (iCloud, Google …). Ein Abruf je Konto statt einer Abfrage je Kontakt.
private func containersByContact(store: CNContactStore) -> [String: CNContainer] {
  var map: [String: CNContainer] = [:]
  let containers = (try? store.containers(matching: nil)) ?? []
  for container in containers {
    let predicate = CNContact.predicateForContactsInContainer(
      withIdentifier: container.identifier)
    let contacts =
      (try? store.unifiedContacts(
        matching: predicate, keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])) ?? []
    for contact in contacts where map[contact.identifier] == nil {
      map[contact.identifier] = container
    }
  }
  return map
}

private func fetchAllContacts(store: CNContactStore) throws -> [[String: Any]] {
  let keys: [CNKeyDescriptor] = [
    CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
    CNContactIdentifierKey as CNKeyDescriptor,
    CNContactOrganizationNameKey as CNKeyDescriptor,
    CNContactPhoneNumbersKey as CNKeyDescriptor,
    CNContactEmailAddressesKey as CNKeyDescriptor,
    CNContactSocialProfilesKey as CNKeyDescriptor,
    CNContactUrlAddressesKey as CNKeyDescriptor,
    CNContactThumbnailImageDataKey as CNKeyDescriptor,
    CNContactBirthdayKey as CNKeyDescriptor,
  ]
  let containers = containersByContact(store: store)
  let request = CNContactFetchRequest(keysToFetch: keys)
  request.sortOrder = .userDefault
  var list: [[String: Any]] = []
  try store.enumerateContacts(with: request) { contact, _ in
    let fullName = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
    let phones: [[String: String]] = contact.phoneNumbers.map { phone in
      [
        "label": phone.label.map { CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: $0) }
          ?? "",
        "value": phone.value.stringValue,
      ]
    }
    let profiles: [[String: String]] = contact.socialProfiles.map { profile in
      [
        "service": profile.value.service,
        "username": profile.value.username,
        "url": profile.value.urlString,
      ]
    }
    let urls: [[String: String]] = contact.urlAddresses.map { url in
      [
        "label": url.label.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? "",
        "value": url.value as String,
      ]
    }
    let container = containers[contact.identifier]
    var map: [String: Any] = [
      "id": contact.identifier,
      "displayName": fullName.isEmpty ? contact.organizationName : fullName,
      "phones": phones,
      "emails": contact.emailAddresses.map { $0.value as String },
      "socialProfiles": profiles,
      "urls": urls,
      "containerName": container?.name ?? "",
      "containerType": container.map { containerTypeName($0.type) } ?? "",
    ]
    if let data = contact.thumbnailImageData {
      map["thumbnail"] = FlutterStandardTypedData(bytes: data)
    }
    // Messenger (Geburtstag): Monat und Tag, das Jahr nur, wenn es eingetragen ist.
    if let birthday = contact.birthday, let month = birthday.month, let day = birthday.day {
      var date: [String: Int] = ["month": month, "day": day]
      if let year = birthday.year { date["year"] = year }
      map["birthday"] = date
    }
    list.append(map)
  }
  return list
}

/// Gleiche Nummer, wenn die letzten Ziffern übereinstimmen („0157…“ und
/// „+49157…“).
private func samePhone(_ a: String, _ b: String) -> Bool {
  let da = a.filter { $0.isNumber }
  let db = b.filter { $0.isNumber }
  let k = min(da.count, db.count, 9)
  return k >= 6 && da.suffix(k) == db.suffix(k)
}

/// Hängt an, was noch fehlt; liefert die Zahl der neuen Felder.
private func applyContactPayload(_ contact: CNMutableContact, _ payload: [String: Any]) -> Int {
  var added = 0
  for phone in payload["phones"] as? [String] ?? []
  where !contact.phoneNumbers.contains(where: { samePhone($0.value.stringValue, phone) }) {
    contact.phoneNumbers.append(
      CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: phone)))
    added += 1
  }
  for email in payload["emails"] as? [String] ?? []
  where !contact.emailAddresses.contains(where: {
    ($0.value as String).lowercased() == email.lowercased()
  }) {
    contact.emailAddresses.append(CNLabeledValue(label: CNLabelHome, value: email as NSString))
    added += 1
  }
  for profile in payload["socialProfiles"] as? [[String: String]] ?? [] {
    let service = profile["service"] ?? ""
    let username = profile["username"] ?? ""
    let url = profile["url"] ?? ""
    let present = contact.socialProfiles.contains(where: {
      $0.value.service.lowercased() == service.lowercased()
        && ((!url.isEmpty && $0.value.urlString == url)
          || $0.value.username.lowercased() == username.lowercased())
    })
    if service.isEmpty || present { continue }
    contact.socialProfiles.append(
      CNLabeledValue(
        label: nil,
        value: CNSocialProfile(
          urlString: url.isEmpty ? nil : url, username: username, userIdentifier: nil,
          service: service)))
    added += 1
  }
  for link in payload["urls"] as? [[String: String]] ?? [] {
    let value = link["value"] ?? ""
    if value.isEmpty || contact.urlAddresses.contains(where: { ($0.value as String) == value }) {
      continue
    }
    contact.urlAddresses.append(CNLabeledValue(label: link["label"], value: value as NSString))
    added += 1
  }
  return added
}

private func addToContact(store: CNContactStore, id: String, payload: [String: Any]) throws
  -> Int
{
  let keys: [CNKeyDescriptor] = [
    CNContactPhoneNumbersKey as CNKeyDescriptor,
    CNContactEmailAddressesKey as CNKeyDescriptor,
    CNContactSocialProfilesKey as CNKeyDescriptor,
    CNContactUrlAddressesKey as CNKeyDescriptor,
  ]
  let contact = try store.unifiedContact(withIdentifier: id, keysToFetch: keys)
  guard let mutable = contact.mutableCopy() as? CNMutableContact else { return 0 }
  let added = applyContactPayload(mutable, payload)
  if added > 0 {
    let request = CNSaveRequest()
    request.update(mutable)
    try store.execute(request)
  }
  return added
}

private func createContact(store: CNContactStore, payload: [String: Any]) throws -> String {
  let contact = CNMutableContact()
  contact.givenName = payload["givenName"] as? String ?? ""
  contact.familyName = payload["familyName"] as? String ?? ""
  _ = applyContactPayload(contact, payload)
  let request = CNSaveRequest()
  let containerId = (payload["containerId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
  request.add(contact, toContainerWithIdentifier: containerId)
  try store.execute(request)
  return contact.identifier
}

/// Alle Konten des Adressbuchs (iCloud, Google, Exchange, „Auf meinem Mac“),
/// damit die App fragen kann, wohin ein neuer Kontakt kommt.
private func listContainers(store: CNContactStore) throws -> [[String: Any]] {
  let defaultId = store.defaultContainerIdentifier()
  return try store.containers(matching: nil).map { container in
    [
      "id": container.identifier,
      "name": container.name,
      "type": containerTypeName(container.type),
      "isDefault": container.identifier == defaultId,
    ]
  }
}

private func defaultContainer(store: CNContactStore) throws -> [String: String] {
  let id = store.defaultContainerIdentifier()
  let containers = try store.containers(
    matching: CNContainer.predicateForContainers(withIdentifiers: [id]))
  guard let container = containers.first else { return ["name": "", "type": ""] }
  return ["name": container.name, "type": containerTypeName(container.type)]
}
