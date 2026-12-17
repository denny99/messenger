import 'package:fluffychat/contacts/contact_merges.dart';
import 'package:matrix/matrix.dart';

/// Typ der Account-Daten mit den selbst vergebenen Namen.
///
/// Getrennt von [contactsAccountDataType]: eine ältere App auf einem anderen
/// Gerät schriebe die Zusammenführungen sonst ohne die Namen zurück.
const contactNamesAccountDataType = 'com.deltastone.contact_names';

/// Ob [sync] Zusammenführungen oder eigene Namen geändert hat.
bool changesContacts(SyncUpdate sync) =>
    sync.accountData?.any(
      (e) =>
          e.type == contactsAccountDataType ||
          e.type == contactNamesAccountDataType,
    ) ??
    false;

/// Messenger (Umbenennen): selbst vergebene Namen für Kontakte, nur in der
/// App. Adressbuch und Netze erfahren davon nichts.
///
/// Sie liegen in den Account-Daten, gelten also auf allen Geräten. Schlüssel
/// sind die von `ContactPerson.keys`; am Namen aus dem Adressbuch (`ab:…`)
/// hängt ein Name nur, wenn die Person keinen Chat hat, sonst träfe er auch
/// einen zweiten Eintrag gleichen Namens. Eine Gruppe hat die Raum-ID.
///
/// Form: `{"names": {"@whatsapp_49…:server": "Anna", …}}`. Die iPhone-
/// Extension liest dieselbe Form (NotificationText.customNames).
class ContactNames {
  final Map<String, String> names;

  const ContactNames(this.names);

  static const empty = ContactNames({});

  static final _cache = Expando<ContactNames>();

  factory ContactNames.of(Client client) {
    final event = client.accountData[contactNamesAccountDataType];
    if (event == null) return empty;
    // Wird für jeden angezeigten Namen gefragt, daher einmal je Stand lesen.
    return _cache[event] ??= ContactNames.fromJson(event.content);
  }

  factory ContactNames.fromJson(Map<String, Object?> json) {
    final names = json['names'];
    return ContactNames({
      if (names is Map)
        for (final MapEntry(:key, :value) in names.entries)
          if (key is String && value is String && value.trim().isNotEmpty)
            key: value.trim(),
    });
  }

  Map<String, Object?> toJson() => {'names': names};

  static Set<String> _usable(Iterable<String> keys) {
    final known = keys.where((k) => k != 'ab:').toSet();
    final ids = known.where((k) => !k.startsWith('ab:')).toSet();
    return ids.isEmpty ? known : ids;
  }

  /// Der eigene Name der Person mit den Schlüsseln [keys], null ohne.
  String? nameOf(Iterable<String> keys) {
    final all = keys.toSet();
    for (final key in {..._usable(all), ...all}) {
      final name = names[key];
      if (name != null) return name;
    }
    return null;
  }

  /// Gibt der Person mit den Schlüsseln [keys] den Namen [name]; leer oder
  /// null nimmt ihn zurück.
  ContactNames withName(Iterable<String> keys, String? name) {
    final all = keys.toSet();
    final trimmed = name?.trim() ?? '';
    return ContactNames({
      for (final MapEntry(:key, :value) in names.entries)
        if (!all.contains(key)) key: value,
      if (trimmed.isNotEmpty)
        for (final key in _usable(all)) key: trimmed,
    });
  }

  /// Nach einer Zusammenführung: hat ein Teil einer Gruppe einen eigenen
  /// Namen, bekommen ihn alle ihre Teile.
  ContactNames spreadOver(Iterable<Set<String>> groups) {
    var result = this;
    for (final group in groups) {
      final name = result.nameOf(group);
      if (name != null) result = result.withName(group, name);
    }
    return result;
  }

  /// Schreibt in die Account-Daten und sofort in den lokalen Stand (siehe
  /// [ContactMerges.save]); ohne Änderung passiert nichts.
  Future<void> save(Client client) async {
    final old = ContactNames.of(client).names;
    if (old.length == names.length &&
        names.entries.every((e) => old[e.key] == e.value)) {
      return;
    }
    final json = toJson();
    await client.setAccountData(
      client.userID!,
      contactNamesAccountDataType,
      json,
    );
    client.accountData[contactNamesAccountDataType] = BasicEvent(
      type: contactNamesAccountDataType,
      content: json,
    );
  }
}
