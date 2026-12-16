// Messenger: Entscheidung, wie die App beim Start mit dem Schlüssel der
// Datenbank umgeht.
//
// Kann die App den Schlüsselbund nicht lesen (z. B. errSecMissingEntitlement
// nach einer neuen Signatur, oder der Schlüsselbund ist kurz nach dem Start
// noch gesperrt), hat FluffyChat den Schlüssel und danach die Datenbank
// gelöscht – man war abgemeldet und alles lokal Gespeicherte war weg. Hier
// wird nur dann etwas neu angelegt, wenn dabei nichts verloren gehen kann.

import 'dart:io';

/// Was das Lesen des Schlüssels aus dem sicheren Speicher ergeben hat.
enum DatabaseKeyStatus {
  /// Schlüssel gelesen.
  found,

  /// Lesen ging, es ist aber kein Schlüssel gespeichert.
  missing,

  /// Lesen schlug fehl, auch nach dem Wiederholen.
  error,

  /// Die Plattform hat keinen sicheren Speicher (MissingPluginException,
  /// Snap ohne Freigabe für den Passwort-Dienst).
  unsupported,
}

/// Was an der Stelle der Datenbank-Datei liegt.
enum DatabaseFileState {
  /// Keine Datei oder eine leere Datei: nichts, was verloren gehen kann.
  none,

  /// Unverschlüsselte SQLite-Datenbank (alte Installation oder Plattform ohne
  /// sicheren Speicher). Zum Öffnen braucht es keinen Schlüssel.
  plain,

  /// Verschlüsselte Datenbank (oder eine Datei, die wir nicht erkennen). Ohne
  /// den passenden Schlüssel nicht zu öffnen.
  encrypted,
}

/// Wie es weitergeht.
enum DatabaseKeyAction {
  /// Mit dem gelesenen Schlüssel öffnen. Eine unverschlüsselte Datenbank
  /// verschlüsselt das SDK dabei (wie bei FluffyChat).
  useKey,

  /// Neuen Schlüssel anlegen und damit öffnen (erster Start oder alte,
  /// unverschlüsselte Datenbank).
  createKey,

  /// Ohne Schlüssel öffnen bzw. unverschlüsselt anlegen.
  unencrypted,

  /// Abbrechen mit [DatabaseKeyUnavailableException]: Es gibt Daten, die ohne
  /// den Schlüssel nicht zu öffnen sind. Nichts löschen, nichts neu anlegen.
  fail,
}

/// Die Entscheidungstabelle (Zeile = Schlüssel, Spalte = Datei):
///
/// | Schlüssel   | keine Datei | unverschlüsselt | verschlüsselt |
/// |-------------|-------------|-----------------|---------------|
/// | found       | useKey      | useKey          | useKey        |
/// | missing     | createKey   | createKey       | fail          |
/// | error       | unencrypted | unencrypted     | fail          |
/// | unsupported | unencrypted | unencrypted     | fail          |
DatabaseKeyAction decideDatabaseKeyAction({
  required DatabaseKeyStatus keyStatus,
  required DatabaseFileState fileState,
}) {
  if (keyStatus == DatabaseKeyStatus.found) return DatabaseKeyAction.useKey;
  // Eine verschlüsselte Datenbank ohne ihren Schlüssel: Ein neuer Schlüssel
  // oder eine leere Datenbank würde sie unbrauchbar machen.
  if (fileState == DatabaseFileState.encrypted) return DatabaseKeyAction.fail;
  return switch (keyStatus) {
    DatabaseKeyStatus.missing => DatabaseKeyAction.createKey,
    _ => DatabaseKeyAction.unencrypted,
  };
}

/// Kopf einer unverschlüsselten SQLite-Datei: "SQLite format 3" und ein
/// Null-Byte.
const _sqliteHeader = [
  0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66, //
  0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00,
];

/// Ordnet die ersten Bytes einer Datei ein; `null` heißt: keine Datei.
DatabaseFileState databaseFileStateFromHeader(List<int>? header) {
  if (header == null || header.isEmpty) return DatabaseFileState.none;
  if (header.length < _sqliteHeader.length) return DatabaseFileState.encrypted;
  for (var i = 0; i < _sqliteHeader.length; i++) {
    if (header[i] != _sqliteHeader[i]) return DatabaseFileState.encrypted;
  }
  return DatabaseFileState.plain;
}

/// Liest, was an [path] liegt.
Future<DatabaseFileState> readDatabaseFileState(String path) async {
  final file = File(path);
  if (!await file.exists()) return DatabaseFileState.none;
  final raf = await file.open();
  try {
    return databaseFileStateFromHeader(await raf.read(_sqliteHeader.length));
  } finally {
    await raf.close();
  }
}

/// Führt [read] aus und wiederholt es bei einem Fehler bis zu [attempts] Mal
/// mit [delay] dazwischen (der Schlüsselbund ist kurz nach dem Hochfahren
/// manchmal noch gesperrt). Fehler, für die [retryIf] `false` sagt, gehen
/// sofort weiter.
Future<T> readWithRetry<T>(
  Future<T> Function() read, {
  int attempts = 4,
  Duration delay = const Duration(seconds: 1),
  bool Function(Object error)? retryIf,
}) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return await read();
    } catch (e) {
      if (attempt >= attempts || !(retryIf?.call(e) ?? true)) rethrow;
      await Future.delayed(delay);
    }
  }
}

/// Der Schlüssel der Datenbank ist nicht zu bekommen, es gibt aber Daten, die
/// ohne ihn nicht zu öffnen sind. Es wurde nichts gelöscht.
class DatabaseKeyUnavailableException implements Exception {
  final DatabaseKeyStatus keyStatus;
  final Object? cause;

  const DatabaseKeyUnavailableException(this.keyStatus, [this.cause]);

  @override
  String toString() =>
      'DatabaseKeyUnavailableException(${keyStatus.name}): $cause';
}
