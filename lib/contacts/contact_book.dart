import 'package:flutter/services.dart';

/// Ob die App das Adressbuch lesen darf.
enum ContactBookStatus { authorized, limited, denied, notDetermined }

/// Eine Telefonnummer aus dem Adressbuch, mit dem lokalisierten Etikett
/// („Mobil“, „Privat“ …).
class ContactPhone {
  final String label;
  final String value;

  const ContactPhone({required this.label, required this.value});
}

/// Ein Eintrag aus dem Adressbuch des Geräts.
class ContactBookEntry {
  final String id;
  final String displayName;
  final List<ContactPhone> phones;
  final List<String> emails;
  final Uint8List? thumbnail;

  const ContactBookEntry({
    required this.id,
    required this.displayName,
    required this.phones,
    required this.emails,
    this.thumbnail,
  });
}

/// Zugriff auf das Adressbuch (CNContactStore) über einen eigenen Kanal:
/// macos/Runner/MainFlutterWindow.swift und ios/Runner/AppDelegate.swift.
///
/// Kein Paket, weil die App nur lesen muss und ein Plugin für drei Methoden
/// mehr Abhängigkeiten brächte als Nutzen. Auf anderen Plattformen wirft der
/// Kanal [MissingPluginException]; die Seite Kontakte zeigt dann nur die Chats.
abstract final class ContactBook {
  static const _channel = MethodChannel('com.deltastone.chat/contacts');

  static Future<ContactBookStatus> status() async {
    final status = await _channel.invokeMethod<String>('status');
    return ContactBookStatus.values.firstWhere(
      (s) => s.name == status,
      orElse: () => ContactBookStatus.denied,
    );
  }

  /// Zeigt die Systemabfrage (nur beim ersten Mal, danach liefert das System
  /// sofort die alte Antwort).
  static Future<bool> requestAccess() async =>
      await _channel.invokeMethod<bool>('requestAccess') ?? false;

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
          thumbnail: map['thumbnail'] as Uint8List?,
        ),
    ];
  }
}
