import 'package:matrix/matrix.dart';

/// Typ der Account-Daten, in denen die bestätigten Zusammenführungen liegen.
const contactsAccountDataType = 'com.deltastone.contacts';

/// Von Hand bestätigte Zusammenführungen und abgelehnte Vorschläge.
///
/// Sie liegen in den Matrix-Account-Daten, damit Mac und iPhone dasselbe
/// sehen. Schlüssel sind deshalb Matrix-IDs und, für Adressbuch-Einträge,
/// `ab:<Name>` (der normalisierte Name, siehe contactNameKey); die
/// CNContact-Kennungen sind auf jedem Gerät andere und taugen dafür nicht.
///
/// Form: `{"groups": [[key, key, …], …], "rejected": [[keyA, keyB], …]}`.
/// Eine Gruppe ist eine Person; ein abgelehntes Paar wird nie wieder
/// vorgeschlagen.
class ContactMerges {
  final List<Set<String>> groups;
  final List<(String, String)> rejected;

  const ContactMerges(this.groups, this.rejected);

  static const empty = ContactMerges([], []);

  factory ContactMerges.of(Client client) {
    final content = client.accountData[contactsAccountDataType]?.content;
    if (content == null) return empty;
    return ContactMerges(
      [
        for (final group in content['groups'] as List? ?? const [])
          if (group is List) group.whereType<String>().toSet(),
      ].where((g) => g.length > 1).toList(),
      [
        for (final pair in content['rejected'] as List? ?? const [])
          if (pair is List && pair.length == 2)
            (pair[0].toString(), pair[1].toString()),
      ],
    );
  }

  /// Fügt eine Gruppe hinzu und verschmilzt sie mit allen Gruppen, die einen
  /// Schlüssel mit ihr teilen, damit jede Person nur einmal vorkommt.
  ContactMerges withGroup(Iterable<String> keys) {
    var merged = keys.toSet();
    final rest = <Set<String>>[];
    for (final group in groups) {
      if (group.any(merged.contains)) {
        merged = {...merged, ...group};
      } else {
        rest.add(group);
      }
    }
    return ContactMerges([...rest, merged], rejected);
  }

  ContactMerges withRejected(Iterable<(String, String)> pairs) =>
      ContactMerges(groups, [...rejected, ...pairs]);

  /// Messenger (Trennen): löst [key] aus der Person mit den Schlüsseln
  /// [personKeys]. Er verlässt jede Gruppe, und mit jedem anderen Schlüssel
  /// der Person wird er ein abgelehntes Paar; das hält auch die
  /// automatische Zusammenführung (Nummer, Adressbuch) auf Abstand.
  ContactMerges withSplit(String key, Iterable<String> personKeys) =>
      ContactMerges(
        [
          for (final group in groups)
            if (group.difference({key}).length > 1) group.difference({key}),
        ],
        [
          ...rejected,
          for (final other in personKeys)
            if (other != key) (key, other),
        ],
      );

  /// Für eine Zusammenführung von Hand: abgelehnte Paare zwischen [a] und
  /// [b] fallen weg, sonst hielte eine frühere Trennung sie auseinander.
  ContactMerges withoutRejectedBetween(Set<String> a, Set<String> b) =>
      ContactMerges(groups, [
        for (final r in rejected)
          if (!((a.contains(r.$1) && b.contains(r.$2)) ||
              (a.contains(r.$2) && b.contains(r.$1))))
            r,
      ]);

  /// Ob ein Paar aus den Schlüsseln zweier Personen abgelehnt wurde.
  bool isRejected(Set<String> a, Set<String> b) => rejected.any(
    (r) =>
        (a.contains(r.$1) && b.contains(r.$2)) ||
        (a.contains(r.$2) && b.contains(r.$1)),
  );

  Map<String, Object?> toJson() => {
    'groups': [for (final g in groups) g.toList()..sort()],
    'rejected': [
      for (final r in rejected) [r.$1, r.$2],
    ],
  };

  /// Schreibt in die Account-Daten und sofort auch in den lokalen Stand, damit
  /// die Liste nicht auf den nächsten Sync warten muss.
  Future<void> save(Client client) async {
    final json = toJson();
    await client.setAccountData(client.userID!, contactsAccountDataType, json);
    client.accountData[contactsAccountDataType] = BasicEvent(
      type: contactsAccountDataType,
      content: json,
    );
  }
}
