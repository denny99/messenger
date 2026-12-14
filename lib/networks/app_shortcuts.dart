import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

final _claudeWeb = Uri.parse('https://claude.ai/');

/// Öffnet die Claude-App, als Abkürzung neben den Chats, ohne einen neuen
/// Chat anzulegen.
///
/// Zuerst das URL-Schema claude://, das die App auf dem Mac und dem iPhone
/// registriert (öffnen geht ohne LSApplicationQueriesSchemes, nur canLaunch
/// bräuchte es). Sonst claude.ai: der Universal Link öffnet die App, wenn
/// sie installiert ist, sonst den Browser.
Future<void> openClaudeApp() async {
  if (!kIsWeb &&
      {
        TargetPlatform.macOS,
        TargetPlatform.iOS,
      }.contains(defaultTargetPlatform)) {
    try {
      if (await launchUrl(Uri.parse('claude://'))) return;
    } catch (e, s) {
      Logs().w('claude:// ließ sich nicht öffnen', e, s);
    }
  }
  try {
    if (await launchUrl(_claudeWeb, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (e, s) {
    Logs().w('Claude-App ließ sich nicht öffnen', e, s);
  }
  // Rückfall: claude.ai im Browser.
  try {
    await launchUrl(_claudeWeb);
  } catch (e, s) {
    Logs().w('claude.ai ließ sich nicht öffnen', e, s);
  }
}

/// Ob es Telefon und Nachrichten als Abkürzung gibt: nur auf den Apple-Geräten,
/// wo die Apps über ein URL-Schema erreichbar sind.
bool get hasPhoneShortcuts =>
    !kIsWeb &&
    {TargetPlatform.macOS, TargetPlatform.iOS}.contains(defaultTargetPlatform);

/// Öffnet die Telefon-App. macOS: phoneapp:// (registriert Phone.app).
/// iOS: die Schemata der Telefon-App, nie tel: ohne Nummer, das nur die
/// Rückfrage „Anruf“ zeigt statt die App zu öffnen.
Future<void> openPhoneApp(BuildContext context) =>
    _openFirst(context, 'Telefon', [
      if (defaultTargetPlatform == TargetPlatform.macOS) 'phoneapp://',
      if (defaultTargetPlatform == TargetPlatform.iOS) ...[
        'mobilephone://',
        'mobilephone-recents://',
        'vmshow://',
      ],
    ]);

/// Öffnet die Nachrichten-App bei der Liste der Gespräche: messages:// gibt
/// es auf dem Mac und dem iPhone (MobileSMS registriert „Messages“). sms:
/// nur als Rückfall, es legt eine neue Nachricht an.
Future<void> openMessagesApp(BuildContext context) =>
    _openFirst(context, 'Nachrichten', ['messages://', 'sms:']);

Future<void> _openFirst(
  BuildContext context,
  String app,
  List<String> urls,
) async {
  final messenger = ScaffoldMessenger.of(context);
  for (final url in urls) {
    try {
      if (await launchUrl(Uri.parse(url))) {
        Logs().i('App-Abkürzung über $url geöffnet');
        return;
      }
    } catch (e, s) {
      Logs().w('$url ließ sich nicht öffnen', e, s);
    }
  }
  messenger.showSnackBar(
    SnackBar(content: Text('$app ließ sich nicht öffnen')),
  );
}
