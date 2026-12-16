import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/phone_picker.dart';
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

/// Ob es Telefon und Nachrichten als Abkürzung gibt: auf dem Mac und dem
/// iPhone.
bool get hasPhoneShortcuts =>
    !kIsWeb &&
    {TargetPlatform.macOS, TargetPlatform.iOS}.contains(defaultTargetPlatform);

bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Telefon. macOS: die App (phoneapp://). iPhone: erst die Person wählen,
/// dann anrufen (siehe [showPhonePicker]); ohne Nummer öffnet iOS die App
/// für andere Apps nicht.
Future<void> openPhoneApp(BuildContext context) => _isIOS
    ? showPhonePicker(context, PhoneAction.call)
    : _openFirst(context, L10n.of(context).networkPhoneApp, ['phoneapp://']);

/// Nachrichten. macOS: die App bei der Liste der Gespräche (messages://).
/// iPhone: erst die Person wählen, dann öffnet sms:+… das Gespräch mit ihr.
Future<void> openMessagesApp(BuildContext context) => _isIOS
    ? showPhonePicker(context, PhoneAction.sms)
    : _openFirst(context, L10n.of(context).messages, ['messages://', 'sms:']);

Future<void> _openFirst(
  BuildContext context,
  String app,
  List<String> urls,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = L10n.of(context);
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
    SnackBar(content: Text(l10n.networkCouldNotOpen(app))),
  );
}
