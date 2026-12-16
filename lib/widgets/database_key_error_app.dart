// Messenger: Hinweis beim Start, wenn die App den Schlüssel der Datenbank
// nicht aus dem Schlüsselbund lesen kann. Statt der Anmeldung (FluffyChat hat
// die Datenbank verworfen) bleiben die Daten liegen; man kann es erneut
// versuchen oder ausdrücklich neu anfangen.

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

class DatabaseKeyErrorApp extends StatelessWidget {
  /// Startet die App erneut. Wirft, wenn es wieder nicht klappt.
  final Future<void> Function() onRetry;

  /// Löscht die lokalen Datenbanken und startet die App erneut.
  final Future<void> Function() onReset;

  final Locale? locale;

  const DatabaseKeyErrorApp({
    required this.onRetry,
    required this.onReset,
    this.locale,
    super.key,
  });

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppConfig.appName,
    debugShowCheckedModeBanner: false,
    locale: locale,
    theme: FluffyThemes.buildTheme(context, Brightness.light),
    darkTheme: FluffyThemes.buildTheme(context, Brightness.dark),
    localizationsDelegates: [
      ...L10n.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: L10n.supportedLocales,
    home: _DatabaseKeyErrorPage(onRetry: onRetry, onReset: onReset),
  );
}

class _DatabaseKeyErrorPage extends StatefulWidget {
  final Future<void> Function() onRetry;
  final Future<void> Function() onReset;

  const _DatabaseKeyErrorPage({required this.onRetry, required this.onReset});

  @override
  State<_DatabaseKeyErrorPage> createState() => _DatabaseKeyErrorPageState();
}

class _DatabaseKeyErrorPageState extends State<_DatabaseKeyErrorPage>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _stillFailing = false;

  // Am Mac klappte der Zugriff nach dem Austausch der App oft erst, sobald
  // das Fenster vorn war: dann still noch einmal versuchen, ohne Tipp.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) {
      _run(widget.onRetry, quiet: true);
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool quiet = false,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e, s) {
      Logs().w('Start after database key error failed', e, s);
      if (!mounted) return;
      // Der stille Versuch beim Zurückkehren zeigt keinen neuen Fehler.
      if (!quiet) setState(() => _stillFailing = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final l10n = L10n.of(context);
    final result = await showOkCancelAlertDialog(
      context: context,
      title: l10n.resetLocalDataQuestion,
      message: l10n.resetLocalDataWarning,
      okLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      isDestructive: true,
    );
    if (result != OkCancelResult.ok) return;
    await _run(widget.onReset);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.key_off_outlined,
                    size: 56,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.databaseKeyUnavailableTitle,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.databaseKeyUnavailableBody,
                    textAlign: TextAlign.center,
                  ),
                  if (_stillFailing) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.databaseKeyStillUnavailable,
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : () => _run(widget.onRetry),
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(l10n.tryAgain),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy ? null : _reset,
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    child: Text(l10n.resetLocalData),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
