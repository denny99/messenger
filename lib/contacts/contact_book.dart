import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/permission_queue.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import 'birthday.dart';

/// Ob die App das Adressbuch lesen darf.
enum ContactBookStatus { authorized, limited, denied, notDetermined }

/// Eine Telefonnummer aus dem Adressbuch, mit dem lokalisierten Etikett
/// („Mobil“, „Privat“ …).
class ContactPhone {
  final String label;
  final String value;

  const ContactPhone({required this.label, required this.value});
}

/// Ein Profil in einem sozialen Netz („WhatsApp: +49157…“). Hier legt die App
/// beim Ergänzen die Chats ab, und beim Lesen erkennt sie sie daran wieder.
class ContactSocialProfile {
  final String service;
  final String username;
  final String url;

  const ContactSocialProfile({
    required this.service,
    this.username = '',
    this.url = '',
  });

  Map<String, String> toMap() => {
    'service': service,
    'username': username,
    'url': url,
  };
}

/// Eine Internetadresse mit Etikett. Der Link „Messenger“
/// (matrix:u/…?action=chat) öffnet den Chat in dieser App.
class ContactUrl {
  final String label;
  final String value;

  /// Lesbare Beschreibung für die Vorschau („Link zum WhatsApp-Chat in
  /// Messenger“); wird nicht ins Adressbuch geschrieben.
  final String? description;

  const ContactUrl({
    required this.label,
    required this.value,
    this.description,
  });

  Map<String, String> toMap() => {'label': label, 'value': value};
}

/// Ein Eintrag aus dem Adressbuch des Geräts.
class ContactBookEntry {
  final String id;
  final String displayName;
  final List<ContactPhone> phones;
  final List<String> emails;
  final List<ContactSocialProfile> socialProfiles;
  final List<ContactUrl> urls;

  /// Das Konto, in dem der Kontakt liegt („iCloud“, ein Google-Konto …),
  /// damit die App vor dem Schreiben sagen kann, wohin es geht.
  final String containerName;

  /// local, exchange, cardDAV oder unassigned (CNContainerType), unter Android
  /// auch google.
  final String containerType;
  final Uint8List? thumbnail;

  /// Messenger (Geburtstag): aus dem Adressbuch, sonst null.
  final ContactBirthday? birthday;

  const ContactBookEntry({
    required this.id,
    required this.displayName,
    required this.phones,
    required this.emails,
    this.socialProfiles = const [],
    this.urls = const [],
    this.containerName = '',
    this.containerType = '',
    this.thumbnail,
    this.birthday,
  });
}

/// Was die App einem Kontakt hinzufügt oder womit sie einen neuen anlegt.
/// Nur Hinzufügen: der Kanal löscht und überschreibt nie etwas.
class ContactAddition {
  final String givenName;
  final String familyName;
  final List<String> phones;
  final List<String> emails;
  final List<ContactSocialProfile> socialProfiles;
  final List<ContactUrl> urls;

  const ContactAddition({
    this.givenName = '',
    this.familyName = '',
    this.phones = const [],
    this.emails = const [],
    this.socialProfiles = const [],
    this.urls = const [],
  });

  /// Dieselben Felder mit anderem Namen (der Nutzer hat ihn im Dialog
  /// geändert).
  ContactAddition withName(String givenName, String familyName) =>
      ContactAddition(
        givenName: givenName,
        familyName: familyName,
        phones: phones,
        emails: emails,
        socialProfiles: socialProfiles,
        urls: urls,
      );

  bool get isEmpty =>
      phones.isEmpty &&
      emails.isEmpty &&
      socialProfiles.isEmpty &&
      urls.isEmpty;

  int get length =>
      phones.length + emails.length + socialProfiles.length + urls.length;

  /// Eine Zeile je Feld, für die Vorschau vor dem Schreiben.
  List<String> describe(L10n l10n) => [
    for (final phone in phones) l10n.addressBookPhoneEntry(phone),
    for (final email in emails) l10n.addressBookEmailEntry(email),
    for (final profile in socialProfiles)
      l10n.addressBookProfileEntry(profile.service, profile.username),
    for (final url in urls)
      url.description ?? l10n.addressBookLinkEntry(url.label, url.value),
  ];

  Map<String, Object> toMap({String? containerId}) => {
    'containerId': ?containerId,
    'givenName': givenName,
    'familyName': familyName,
    'phones': phones,
    'emails': emails,
    'socialProfiles': [for (final p in socialProfiles) p.toMap()],
    'urls': [for (final u in urls) u.toMap()],
  };
}

/// Warum [ContactBook.load] keine Einträge liefert; die Seite zeigt dazu einen
/// Hinweis ([message]).
enum ContactBookProblem {
  /// Kein Zugriff erlaubt.
  denied,

  /// Kein Adressbuch auf diesem Gerät (andere Plattform).
  unavailable,

  /// Lesen fehlgeschlagen.
  unreadable;

  String message(L10n l10n) => switch (this) {
    denied => l10n.contactsBookDenied,
    unavailable => l10n.contactsBookUnavailable,
    unreadable => l10n.contactsBookUnreadable,
  };
}

/// Ergebnis von [ContactBook.load]: die Einträge und, wenn es keine gibt, der
/// Grund dafür.
class ContactBookLoad {
  final List<ContactBookEntry> entries;
  final ContactBookProblem? problem;

  const ContactBookLoad(this.entries, [this.problem]);
}

/// Zugriff auf das Adressbuch über einen eigenen Kanal:
/// macos/Runner/MainFlutterWindow.swift, ios/Runner/AppDelegate.swift
/// (CNContactStore) und ContactsChannel.kt (ContactsContract).
///
/// Kein Paket, weil die App nur wenige Methoden braucht und ein Plugin mehr
/// Abhängigkeiten brächte als Nutzen. Auf anderen Plattformen wirft der
/// Kanal [MissingPluginException]; die Seite Kontakte zeigt dann nur die Chats.
abstract final class ContactBook {
  static const _channel = MethodChannel('com.deltastone.chat/contacts');

  /// Das zuletzt gelesene Adressbuch, damit die Seite mit den Vorschlägen
  /// nicht noch einmal alles lesen muss.
  static ContactBookLoad? _cache;

  static ContactBookLoad? get cached => _cache;

  /// Zählt hoch, sobald ein Adressbuch gelesen wurde (etwa auf der Seite
  /// Kontakte): Der Personen-Index baut sich dann neu.
  static final loaded = ValueNotifier<int>(0);

  static bool _watching = false;
  static Timer? _reloadTimer;

  /// Liest das Adressbuch neu, sobald es sich ändert: Die native Seite meldet
  /// `changed` bei `CNContactStoreDidChange` (Kontakte-App, iCloud-Abgleich,
  /// eigene Änderungen). Ohne das sah die Chatliste einen neuen Namen erst
  /// nach einem Neustart. Mehrfacher Aufruf schadet nicht.
  static void watchChanges() {
    if (_watching) return;
    _watching = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') scheduleReload();
    });
  }

  /// Liest nach kurzer Pause neu, damit eine Reihe von Änderungen (etwa ein
  /// iCloud-Abgleich) nur einmal liest. Nur, wenn schon einmal gelesen wurde:
  /// Ohne Zugriff fragt das nicht nach.
  static void scheduleReload({
    Duration delay = const Duration(milliseconds: 300),
  }) {
    if (_cache == null) return;
    final seenAt = DateTime.now();
    _reloadTimer?.cancel();
    _reloadTimer = Timer(delay, () {
      // Die Meldung zu einer eigenen Änderung kommt nach dem sofortigen
      // Neulesen in [_reloadNow]: dann nicht noch einmal lesen.
      final last = _loadedAt;
      if (last != null && last.isAfter(seenAt)) return;
      load(force: true);
    });
  }

  static DateTime? _loadedAt;

  /// Nach einer Änderung aus der App selbst sofort neu lesen, damit Chatliste,
  /// Chat und Kontakte den neuen Namen zeigen, sobald der Aufruf zurück ist.
  static Future<void> _reloadNow() async {
    _reloadTimer?.cancel();
    if (_cache == null) return;
    await load(force: true);
  }

  static Future<ContactBookStatus> status() async {
    final status = await _channel.invokeMethod<String>('status');
    return ContactBookStatus.values.firstWhere(
      (s) => s.name == status,
      orElse: () => ContactBookStatus.denied,
    );
  }

  /// Zeigt die Systemabfrage (nur beim ersten Mal, danach liefert das System
  /// sofort die alte Antwort).
  static Future<bool> requestAccess() => permissionQueue.synchronized(
    () async => await _channel.invokeMethod<bool>('requestAccess') ?? false,
  );

  /// Fragt bei Bedarf nach dem Zugriff und liest alles. Fehler werden zum
  /// Hinweis, damit die Seite trotzdem die Chats zeigt.
  static Future<ContactBookLoad> load({bool force = false}) async {
    final cached = _cache;
    if (cached != null && !force) return cached;
    ContactBookLoad load;
    try {
      var status = await ContactBook.status();
      if (status == ContactBookStatus.notDetermined) {
        status = await ContactBook.requestAccess()
            ? ContactBookStatus.authorized
            : ContactBookStatus.denied;
      }
      load = status == ContactBookStatus.denied
          ? const ContactBookLoad([], ContactBookProblem.denied)
          : ContactBookLoad(await getAll());
    } on MissingPluginException {
      load = const ContactBookLoad([], ContactBookProblem.unavailable);
    } catch (e, s) {
      Logs().w('Adressbuch nicht lesbar', e, s);
      return const ContactBookLoad([], ContactBookProblem.unreadable);
    }
    _cache = load;
    _loadedAt = DateTime.now();
    loaded.value++;
    return load;
  }

  static Future<List<ContactBookEntry>> getAll() async {
    final list = await _channel.invokeListMethod<Map>('getAll') ?? const [];
    return [
      for (final map in list)
        ContactBookEntry(
          id: map['id'] as String,
          displayName: map['displayName'] as String? ?? '',
          phones: [
            for (final phone in map['phones'] as List? ?? const [])
              ContactPhone(
                label: (phone as Map)['label'] as String? ?? '',
                value: phone['value'] as String? ?? '',
              ),
          ],
          emails: [
            for (final email in map['emails'] as List? ?? const [])
              email as String,
          ],
          socialProfiles: [
            for (final p in map['socialProfiles'] as List? ?? const [])
              ContactSocialProfile(
                service: (p as Map)['service'] as String? ?? '',
                username: p['username'] as String? ?? '',
                url: p['url'] as String? ?? '',
              ),
          ],
          urls: [
            for (final u in map['urls'] as List? ?? const [])
              ContactUrl(
                label: (u as Map)['label'] as String? ?? '',
                value: u['value'] as String? ?? '',
              ),
          ],
          containerName: map['containerName'] as String? ?? '',
          containerType: map['containerType'] as String? ?? '',
          thumbnail: map['thumbnail'] as Uint8List?,
          birthday: ContactBirthday.fromMap(map['birthday']),
        ),
    ];
  }

  /// Ergänzt einen Kontakt um alles aus [addition], was er noch nicht hat.
  /// Liefert die Zahl der hinzugefügten Felder.
  ///
  /// Liest danach sofort neu (siehe [_reloadNow]), außer mit
  /// `reload: false` für viele Änderungen am Stück, die einmal am Ende lesen.
  static Future<int> addToContact(
    String id,
    ContactAddition addition, {
    bool reload = true,
  }) async {
    final added =
        await _channel.invokeMethod<int>('addToContact', {
          'id': id,
          'payload': addition.toMap(),
        }) ??
        0;
    if (reload) await _reloadNow();
    return added;
  }

  /// Legt einen neuen Kontakt an, im Konto [containerId] oder sonst im
  /// Standardkonto, und liefert seine Kennung.
  static Future<String?> createContact(
    ContactAddition addition, {
    String? containerId,
    bool reload = true,
  }) async {
    final id = await _channel.invokeMethod<String>(
      'createContact',
      addition.toMap(containerId: containerId),
    );
    if (reload) await _reloadNow();
    return id;
  }

  /// Ob [openContact] hier geht; am iPhone nicht.
  static bool get canOpen => PlatformInfos.isMacOS || PlatformInfos.isAndroid;

  /// Zeigt den Kontakt in der Kontakte-App, zum Bearbeiten von Name, Foto
  /// und allem anderen ([canOpen]).
  static Future<bool> openContact(String id) async =>
      await _channel.invokeMethod<bool>('openContact', id) ?? false;

  /// Alle Konten des Adressbuchs (iCloud, Google, „Auf meinem Mac“ …).
  static Future<List<ContactContainer>> containers() async {
    final list = await _channel.invokeListMethod<Object?>('containers') ?? [];
    return [
      for (final item in list.whereType<Map>())
        ContactContainer(
          id: item['id'] as String? ?? '',
          name: item['name'] as String? ?? '',
          type: item['type'] as String? ?? '',
          isDefault: item['isDefault'] as bool? ?? false,
        ),
    ].where((c) => c.id.isNotEmpty).toList();
  }

  static const _containerKey = 'com.deltastone.contacts.container';

  /// Konto für neue Kontakte: das zuletzt gewählte, sonst iCloud, sonst ein
  /// privates Konto, erst zuletzt das Standardkonto des Systems (das ist oft
  /// ein Google- oder Firmenkonto). Null, wenn die Konten nicht lesbar sind.
  static Future<ContactContainer?> preferredContainer(
    List<ContactContainer> containers,
  ) async {
    if (containers.isEmpty) return null;
    final saved = AppSettings.store.getString(_containerKey);
    return containers.firstWhereOrNull((c) => c.id == saved) ??
        containers.firstWhereOrNull(
          (c) => c.name.toLowerCase().contains('icloud'),
        ) ??
        containers.firstWhereOrNull(
          (c) =>
              (c.type == 'cardDAV' || c.type == 'google') &&
              !isCompanyContainer(c.name, c.type),
        ) ??
        containers.firstWhereOrNull((c) => c.isDefault) ??
        containers.first;
  }

  /// Merkt sich das Konto, das beim nächsten Anlegen vorgewählt ist.
  static Future<void> rememberContainer(ContactContainer container) =>
      AppSettings.store.setString(_containerKey, container.id);

  /// Name und Typ des Standardkontos, in dem neue Kontakte landen.
  static Future<({String name, String type})> defaultContainer() async {
    final map = await _channel.invokeMapMethod<String, Object?>(
      'defaultContainer',
    );
    return (
      name: map?['name'] as String? ?? '',
      type: map?['type'] as String? ?? '',
    );
  }
}

/// Ein Konto des Adressbuchs.
class ContactContainer {
  final String id;
  final String name;
  final String type;
  final bool isDefault;

  const ContactContainer({
    required this.id,
    required this.name,
    required this.type,
    this.isDefault = false,
  });

  String label(L10n l10n) => name.isNotEmpty
      ? name
      : type == 'local'
      ? l10n.addressBookOnThisDevice
      : l10n.contactsAddressBook;

  bool get isCompany => isCompanyContainer(name, type);
}

/// Ob ein Konto nach Firma aussieht (Exchange, Google): dorthin schreibt die
/// App private Chat-Daten nur nach Rückfrage, und beim Übernehmen aller
/// Kontakte lässt sie es zunächst aus.
///
/// Unter Android (`google`) liegt auch das private Adressbuch bei Google; nach
/// Firma sieht dort nur ein Konto mit eigener Domain aus.
bool isCompanyContainer(String name, String type) {
  if (type == 'exchange') return true;
  final n = name.toLowerCase();
  if (type == 'google') {
    return !n.endsWith('@gmail.com') && !n.endsWith('@googlemail.com');
  }
  return n.contains('google') ||
      n.contains('gmail') ||
      n.contains('exchange') ||
      n.contains('outlook') ||
      n.contains('office') ||
      n.contains('workspace') ||
      (n.contains('@') && !n.contains('icloud'));
}
