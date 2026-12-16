import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:fluffychat/widgets/escape_to_close.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/toast.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Dialog-Stil): Dialoge, Popups und Toasts sehen auf iPhone und
/// Mac aus wie die eigenen Popups, nicht wie Cupertino.
void main() {
  // Setzt debugDefaultTargetPlatformOverride je Durchlauf auf iOS bzw. macOS.
  final apple = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  });
  final navigatorKey = GlobalKey<NavigatorState>();

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (outer) => MaterialApp(
          navigatorKey: navigatorKey,
          theme: FluffyThemes.buildTheme(
            outer,
            Brightness.light,
            const Color(0xFF5625BA),
          ),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          locale: const Locale('en'),
          builder: (context, child) =>
              EscapeToClose(rootNavigatorKey: navigatorKey, child: child!),
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold(body: Text('Seite'));
            },
          ),
        ),
      ),
    );
    // Die Übersetzungen laden asynchron.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return context;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void expectNoCupertino() {
    expect(find.byType(CupertinoAlertDialog), findsNothing);
    expect(find.byType(CupertinoActionSheet), findsNothing);
    expect(find.byType(CupertinoDialogAction), findsNothing);
    expect(find.byType(CupertinoButton), findsNothing);
    expect(find.byType(CupertinoTextField), findsNothing);
    expect(find.byType(CupertinoActivityIndicator), findsNothing);
  }

  const okKey = Key('ok_cancel_alert_dialog_ok_button');
  const cancelKey = Key('ok_cancel_alert_dialog_cancel_button');

  testWidgets('Rückfrage: eigene Karte, OK und Abbrechen', (tester) async {
    final context = await pumpApp(tester);

    var result = showOkCancelAlertDialog(
      context: context,
      title: 'Delete chat?',
      message: 'This cannot be undone.',
      okLabel: 'Delete',
      isDestructive: true,
    );
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    expectNoCupertino();
    expect(find.text('Delete chat?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    // Bestätigen als FilledButton, destruktiv in error.
    final ok = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(okKey),
        matching: find.byType(FilledButton),
      ),
    );
    final colorScheme = Theme.of(context).colorScheme;
    expect(
      ok.style?.backgroundColor?.resolve(<WidgetState>{}),
      colorScheme.error,
    );
    await tester.tap(find.byKey(okKey));
    await settle(tester);
    expect(await result, OkCancelResult.ok);
    expect(find.byType(AppDialog), findsNothing);

    result = showOkCancelAlertDialog(context: context, title: 'Sure?');
    await settle(tester);
    await tester.tap(find.byKey(cancelKey));
    await settle(tester);
    expect(await result, OkCancelResult.cancel);
  }, variant: apple);

  testWidgets('Enter bestätigt, Esc bricht ab', (tester) async {
    final context = await pumpApp(tester);

    var result = showOkCancelAlertDialog(context: context, title: 'Sure?');
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(await result, OkCancelResult.ok);

    result = showOkCancelAlertDialog(context: context, title: 'Sure?');
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);
    expect(await result, isNull);
    expect(find.text('Seite'), findsOneWidget);
  }, variant: apple);

  testWidgets('Eingabe: Enter liefert den Text, Prüfung hält den Dialog', (
    tester,
  ) async {
    final context = await pumpApp(tester);

    final result = showTextInputDialog(
      context: context,
      title: 'Rename',
      validator: (input) => input.isEmpty ? 'Empty' : null,
    );
    await settle(tester);
    expectNoCupertino();
    expect(find.byType(TextField), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('Empty'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(await result, 'Hallo');
    expect(find.byType(AppDialog), findsNothing);
  }, variant: apple);

  testWidgets('Aktions-Popup: Einträge mit Icon, kein Action-Sheet', (
    tester,
  ) async {
    final context = await pumpApp(tester);

    final result = showModalActionPopup<String>(
      context: context,
      title: 'Chat',
      cancelLabel: 'Cancel',
      actions: [
        AdaptiveModalAction(
          label: 'Archive',
          value: 'archive',
          icon: const Icon(Icons.archive_outlined),
        ),
        AdaptiveModalAction(
          label: 'Delete',
          value: 'delete',
          icon: const Icon(Icons.delete_outlined),
          isDestructive: true,
        ),
      ],
    );
    await settle(tester);
    expectNoCupertino();
    expect(find.byIcon(Icons.archive_outlined), findsOneWidget);
    final deleteText = tester.widget<Text>(find.text('Delete'));
    expect(deleteText.style?.color, Theme.of(context).colorScheme.error);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(await result, 'delete');
  }, variant: apple);

  testWidgets('Ladedialog: kleine Karte, Esc schließt ihn nicht', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    var done = false;
    final result = showFutureLoadingDialog(
      context: context,
      future: () async {
        while (!done) {
          await Future.delayed(const Duration(milliseconds: 50));
        }
        return 42;
      },
    );
    await settle(tester);
    expectNoCupertino();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    done = true;
    await settle(tester);
    expect((await result).result, 42);
    expect(find.byType(AppDialog), findsNothing);
  }, variant: apple);

  testWidgets('Toast zeigt Icon und Aktion', (tester) async {
    final context = await pumpApp(tester);
    var revealed = false;
    showToast(
      context,
      'Saved',
      icon: Icons.download_done_rounded,
      action: SnackBarAction(
        label: 'Show in Finder',
        onPressed: () => revealed = true,
      ),
    );
    await settle(tester);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.duration, const Duration(seconds: 8));
    // Aussehen aus dem Theme: schwebend, Fläche der Karten.
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(
      material.color,
      Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    await tester.tap(find.text('Show in Finder'));
    await settle(tester);
    expect(revealed, isTrue);
  }, variant: apple);

  testWidgets('Toast mit Aktion geht nach der Zeit von selbst', (tester) async {
    final context = await pumpApp(tester);
    showToast(
      context,
      'Chat cleared',
      action: SnackBarAction(label: 'Undo', onPressed: () {}),
    );
    // Die Uhr der SnackBar läuft erst, wenn sie ganz eingeblendet ist.
    await tester.pumpAndSettle();
    expect(find.text('Chat cleared'), findsOneWidget);
    // Ohne `persist: false` bliebe eine SnackBar mit Aktion für immer.
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('Chat cleared'), findsNothing);
  });

  testWidgets('Fehler-Toast mit Fehler-Symbol', (tester) async {
    final context = await pumpApp(tester);
    showToast(context, 'Failed', error: true);
    await settle(tester);
    final icon = tester.widget<Icon>(find.byIcon(Icons.error_outline_rounded));
    expect(icon.color, Theme.of(context).colorScheme.error);
  });
}
