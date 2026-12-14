import UIKit
import Contacts
import Flutter
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WebCookies") {
      registerWebCookiesChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Contacts") {
      registerContactsChannel(messenger: registrar.messenger())
    }
    
    // From https://pub.dev/packages/flutter_local_notifications#-ios-setup
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate  }
}

/// Kanal für den Netz-Login (lib/networks/web_cookies.dart): liest und löscht
/// die Cookies der eingebetteten Webansicht. Googles Anmelde-Cookies sind
/// HttpOnly und per JavaScript nicht erreichbar.
func registerWebCookiesChannel(messenger: FlutterBinaryMessenger) {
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
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Kanal für die Kontakte (lib/contacts/contact_book.dart): liest das
/// Adressbuch, damit die App die Chats aus allen Netzen den Personen zuordnen
/// und Anrufe und SMS starten kann. Gefragt wird erst, wenn die Seite Kontakte
/// aufgeht, nie beim Start.
func registerContactsChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/contacts", binaryMessenger: messenger)
  let store = CNContactStore()
  channel.setMethodCallHandler { call, result in
    switch call.method {
    case "status":
      result(contactsAuthorizationStatus())
    case "requestAccess":
      store.requestAccess(for: .contacts) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "getAll":
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let contacts = try fetchAllContacts(store: store)
          DispatchQueue.main.async { result(contacts) }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "contacts", message: error.localizedDescription, details: nil))
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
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

private func fetchAllContacts(store: CNContactStore) throws -> [[String: Any]] {
  let keys: [CNKeyDescriptor] = [
    CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
    CNContactIdentifierKey as CNKeyDescriptor,
    CNContactOrganizationNameKey as CNKeyDescriptor,
    CNContactPhoneNumbersKey as CNKeyDescriptor,
    CNContactEmailAddressesKey as CNKeyDescriptor,
    CNContactThumbnailImageDataKey as CNKeyDescriptor,
  ]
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
    var map: [String: Any] = [
      "id": contact.identifier,
      "displayName": fullName.isEmpty ? contact.organizationName : fullName,
      "phones": phones,
      "emails": contact.emailAddresses.map { $0.value as String },
    ]
    if let data = contact.thumbnailImageData {
      map["thumbnail"] = FlutterStandardTypedData(bytes: data)
    }
    list.append(map)
  }
  return list
}
