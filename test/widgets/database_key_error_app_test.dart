import 'package:fluffychat/utils/matrix_sdk_extensions/flutter_matrix_dart_sdk_database/database_key.dart';
import 'package:fluffychat/widgets/database_key_error_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger: Hinweis beim Start ohne Zugriff auf den Schlüssel der Datenbank.
void main() {
  testWidgets('Neuer Versuch: bei Fehler bleibt der Hinweis', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      DatabaseKeyErrorApp(
        locale: const Locale('de'),
        onRetry: () async {
          retries++;
          throw const DatabaseKeyUnavailableException(DatabaseKeyStatus.error);
        },
        onReset: () async => fail('nicht löschen ohne Nachfrage'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kein Zugriff auf den Schlüsselbund'), findsOneWidget);
    expect(
      find.text(
        'Deine Daten sind noch da. Starte die App neu oder entsperre den '
        'Schlüsselbund.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Immer noch kein Zugriff auf den Schlüsselbund.'),
      findsNothing,
    );

    await tester.tap(find.text('Neuer Versuch'));
    await tester.pumpAndSettle();

    expect(retries, 1);
    expect(
      find.text('Immer noch kein Zugriff auf den Schlüsselbund.'),
      findsOneWidget,
    );
  });

  testWidgets('Kommt die App nach vorn, versucht sie es still noch einmal', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      DatabaseKeyErrorApp(
        locale: const Locale('de'),
        onRetry: () async {
          retries++;
          throw const DatabaseKeyUnavailableException(DatabaseKeyStatus.error);
        },
        onReset: () async => fail('nicht löschen ohne Nachfrage'),
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(retries, 1);
    // Still: kein zusätzlicher Fehlerhinweis.
    expect(
      find.text('Immer noch kein Zugriff auf den Schlüsselbund.'),
      findsNothing,
    );
  });

  testWidgets('Lokale Daten löschen fragt erst nach', (tester) async {
    var resets = 0;
    await tester.pumpWidget(
      DatabaseKeyErrorApp(
        locale: const Locale('de'),
        onRetry: () async {},
        onReset: () async => resets++,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lokale Daten löschen und neu anmelden'));
    await tester.pumpAndSettle();
    expect(find.text('Lokale Daten löschen?'), findsOneWidget);

    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(resets, 0);

    await tester.tap(find.text('Lokale Daten löschen und neu anmelden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(resets, 1);
  });
}
