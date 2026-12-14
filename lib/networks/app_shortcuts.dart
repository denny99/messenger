import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

final _claudeWeb = Uri.parse('https://claude.ai/new');

/// Öffnet die Claude-App, als Abkürzung neben den Chats.
///
/// macOS: das URL-Schema claude://, das die Desktop-App registriert.
/// iOS und alles andere: der Universal Link auf claude.ai, der die App öffnet,
/// wenn sie installiert ist, sonst den Browser. canLaunchUrl für claude:// auf
/// iOS bräuchte LSApplicationQueriesSchemes, daher nicht.
Future<void> openClaudeApp() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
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

/// Öffnet die Telefon-App. macOS: phoneapp:// (registriert Phone.app);
/// iOS: mobilephone://, Rückfall tel: ohne Nummer.
Future<void> openPhoneApp(BuildContext context) =>
    _openFirst(context, 'Telefon', [
      if (defaultTargetPlatform == TargetPlatform.macOS) 'phoneapp://',
      if (defaultTargetPlatform == TargetPlatform.iOS) ...[
        'mobilephone://',
        'tel:',
      ],
    ]);

/// Öffnet die Nachrichten-App. macOS: messages://, Rückfall sms:;
/// iOS: sms: (öffnet die App ohne Empfänger).
Future<void> openMessagesApp(BuildContext context) => _openFirst(
  context,
  'Nachrichten',
  [if (defaultTargetPlatform == TargetPlatform.macOS) 'messages://', 'sms:'],
);

Future<void> _openFirst(
  BuildContext context,
  String app,
  List<String> urls,
) async {
  final messenger = ScaffoldMessenger.of(context);
  for (final url in urls) {
    try {
      if (await launchUrl(Uri.parse(url))) return;
    } catch (e, s) {
      Logs().w('$url ließ sich nicht öffnen', e, s);
    }
  }
  messenger.showSnackBar(
    SnackBar(content: Text('$app ließ sich nicht öffnen')),
  );
}
