import 'package:flutter/foundation.dart';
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
