import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Messenger: „Teilen → Omnigram“ auf dem Mac (Finder, Fotos, Safari …).
///
/// `receive_sharing_intent` kann kein macOS. Dort legt die Share Extension
/// „Omnigram Share“ (macos/Omnigram Share/) das Geteilte in den Container der
/// App Group und öffnet die App; macos/Runner/MainFlutterWindow.swift
/// (`SharedItems`) meldet das über diesen Kanal, und [MacShareInbox.take]
/// holt es ab. Heraus kommen dieselben [SharedMediaFile]s wie beim Teilen auf
/// dem iPhone, damit der Rest gleich bleibt (Chat wählen, das Geteilte liegt
/// in der Eingabe).
///
/// Unter Linux kommen über denselben Kanal die Dateien, die man der App als
/// Argument gibt (Dolphin: „Öffnen mit → Omnigram“); linux/runner/
/// desktop_channels.cc liefert sie im selben Format.
abstract final class MacShareInbox {
  static const channel = MethodChannel('com.deltastone.chat/share');

  /// Aus dem initState der Chatliste: holt ab, was beim Start schon wartet,
  /// und danach jedes neue Teilen. Mehrfaches Aufrufen ersetzt nur den
  /// Empfänger.
  static void listen(void Function(List<SharedMediaFile> files) onShared) {
    if (!PlatformInfos.isMacOS && !PlatformInfos.isLinux) return;
    Future<void> deliver() async {
      final files = await take();
      if (files.isNotEmpty) onShared(files);
    }

    channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') await deliver();
    });
    deliver();
  }

  /// Alles, was im Briefkasten liegt (danach ist er leer).
  static Future<List<SharedMediaFile>> take() async {
    try {
      final raw = await channel.invokeListMethod<Object?>('takeSharedItems');
      return sharedMediaFilesOf(raw);
    } catch (e, s) {
      Logs().w('Geteiltes vom Mac nicht abholbar', e, s);
      return [];
    }
  }
}

/// Einträge des Briefkastens (`type`: `file`, `text` oder `url`; `path`,
/// `mimeType`, `text`) als [SharedMediaFile]s; Unbrauchbares fällt weg.
/// Wie beim Plugin steht bei Text und Link der Inhalt in `path`.
List<SharedMediaFile> sharedMediaFilesOf(List<Object?>? raw) => [
  for (final entry in raw ?? const <Object?>[])
    if (entry is Map) ?_sharedMediaFileOf(entry),
];

SharedMediaFile? _sharedMediaFileOf(Map entry) {
  final type = entry['type'];
  final mimeType = entry['mimeType'] is String
      ? entry['mimeType'] as String
      : null;
  switch (type) {
    case 'text' || 'url':
      final text = entry['text'];
      if (text is! String || text.trim().isEmpty) return null;
      return SharedMediaFile(
        path: text,
        type: type == 'url' ? SharedMediaType.url : SharedMediaType.text,
      );
    case 'file':
      final path = entry['path'];
      if (path is! String || path.isEmpty) return null;
      return SharedMediaFile(
        path: path,
        mimeType: mimeType,
        type: switch (mimeType?.split('/').first) {
          'image' => SharedMediaType.image,
          'video' => SharedMediaType.video,
          _ => SharedMediaType.file,
        },
      );
  }
  return null;
}
