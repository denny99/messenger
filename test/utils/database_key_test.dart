import 'dart:io';

import 'package:fluffychat/utils/matrix_sdk_extensions/flutter_matrix_dart_sdk_database/database_key.dart';
import 'package:flutter_test/flutter_test.dart';

/// Messenger: Ein Fehler beim Lesen des Schlüsselbunds darf nie den Schlüssel
/// oder die Datenbank löschen; neu angelegt wird nur, wo nichts verloren geht.
void main() {
  group('decideDatabaseKeyAction', () {
    const k = DatabaseKeyStatus.values;
    const expected = {
      // Schlüssel:                 keine Datei, unverschlüsselt, verschlüsselt
      DatabaseKeyStatus.found: [
        DatabaseKeyAction.useKey,
        DatabaseKeyAction.useKey,
        DatabaseKeyAction.useKey,
      ],
      DatabaseKeyStatus.missing: [
        DatabaseKeyAction.createKey,
        DatabaseKeyAction.createKey,
        DatabaseKeyAction.fail,
      ],
      DatabaseKeyStatus.error: [
        DatabaseKeyAction.unencrypted,
        DatabaseKeyAction.unencrypted,
        DatabaseKeyAction.fail,
      ],
      DatabaseKeyStatus.unsupported: [
        DatabaseKeyAction.unencrypted,
        DatabaseKeyAction.unencrypted,
        DatabaseKeyAction.fail,
      ],
    };

    for (final keyStatus in k) {
      for (final fileState in DatabaseFileState.values) {
        final action = expected[keyStatus]![fileState.index];
        test('${keyStatus.name} + ${fileState.name} → ${action.name}', () {
          expect(
            decideDatabaseKeyAction(keyStatus: keyStatus, fileState: fileState),
            action,
          );
        });
      }
    }

    test('ohne Schlüssel wird eine verschlüsselte Datenbank nie ersetzt', () {
      for (final keyStatus in k.where((s) => s != DatabaseKeyStatus.found)) {
        expect(
          decideDatabaseKeyAction(
            keyStatus: keyStatus,
            fileState: DatabaseFileState.encrypted,
          ),
          DatabaseKeyAction.fail,
        );
      }
    });
  });

  group('Datenbank-Datei erkennen', () {
    final plainHeader = 'SQLite format 3\u0000'.codeUnits;

    test('aus den ersten Bytes', () {
      expect(databaseFileStateFromHeader(null), DatabaseFileState.none);
      expect(databaseFileStateFromHeader([]), DatabaseFileState.none);
      expect(
        databaseFileStateFromHeader([...plainHeader, 1, 2, 3]),
        DatabaseFileState.plain,
      );
      expect(
        databaseFileStateFromHeader(List.generate(16, (i) => i * 13)),
        DatabaseFileState.encrypted,
      );
      expect(
        databaseFileStateFromHeader(plainHeader.sublist(0, 8)),
        DatabaseFileState.encrypted,
      );
    });

    test('aus einer Datei', () async {
      final dir = await Directory.systemTemp.createTemp('database_key_test');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/client.sqlite';

      expect(await readDatabaseFileState(path), DatabaseFileState.none);

      await File(path).writeAsBytes([]);
      expect(await readDatabaseFileState(path), DatabaseFileState.none);

      await File(path).writeAsBytes([...plainHeader, 0, 0, 0, 0]);
      expect(await readDatabaseFileState(path), DatabaseFileState.plain);

      await File(path).writeAsBytes(List.generate(4096, (i) => i % 251));
      expect(await readDatabaseFileState(path), DatabaseFileState.encrypted);
    });
  });

  group('readWithRetry', () {
    test('wiederholt bei Fehlern und liefert den ersten Erfolg', () async {
      var calls = 0;
      final value = await readWithRetry(() async {
        calls++;
        if (calls < 3) throw Exception('Schlüsselbund gesperrt');
        return 'key';
      }, delay: Duration.zero);
      expect(value, 'key');
      expect(calls, 3);
    });

    test('gibt nach den Versuchen den Fehler weiter', () async {
      var calls = 0;
      await expectLater(
        readWithRetry<String?>(() async {
          calls++;
          throw Exception('-34018');
        }, delay: Duration.zero),
        throwsException,
      );
      expect(calls, 4);
    });

    test('retryIf false: sofort weiter', () async {
      var calls = 0;
      await expectLater(
        readWithRetry<String?>(
          () async {
            calls++;
            throw UnsupportedError('kein Plugin');
          },
          delay: Duration.zero,
          retryIf: (e) => e is! UnsupportedError,
        ),
        throwsUnsupportedError,
      );
      expect(calls, 1);
    });
  });
}
