// Messenger: erzeugt die Testvektoren für die Swift-Tests der Notification
// Service Extension (ios/NotificationServiceTests). Nicht Teil der normalen
// Test-Suite; Aufruf aus dem Repo-Wurzelordner:
//   fvm flutter test ios/NotificationServiceTests/Tools/generate_vectors_test.dart
// Lädt die macOS-Bibliothek von flutter_vodozemac aus dem pub-Cache.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption/utils/pickle_key.dart';
import 'package:vodozemac/vodozemac.dart' as vod;

const userId = '@denny:example.org';
const roomId = '!raum:example.org';

void main() {
  test('Testvektoren erzeugen', () async {
    final home = Platform.environment['HOME']!;
    await vod.init(
      libraryPath:
          '$home/.pub-cache/hosted/pub.dev/flutter_vodozemac-0.9.0/macos/flutter_vodozemac/flutter_vodozemac.xcframework/macos-arm64_x86_64/',
      stem: 'flutter_vodozemac',
    );

    final outbound = vod.GroupSession();
    final inbound = vod.InboundGroupSession(outbound.sessionKey);
    // Wie KeyManager.setInboundGroupSession im SDK: Schlüssel = User-ID.
    final pickle = inbound.toPickleEncrypted(userId.toPickleKey());

    String encrypt(Map<String, Object?> event) => outbound.encrypt(
      jsonEncode({...event, 'room_id': roomId}),
    );

    final messages = <Map<String, Object?>>[
      {
        'type': 'm.room.message',
        'content': {'msgtype': 'm.text', 'body': 'Hallo Denny, kommst du heute? 🍕'},
      },
      {
        'type': 'm.room.message',
        'content': {'msgtype': 'm.image', 'body': 'IMG_0001.jpg'},
      },
      {
        'type': 'm.room.message',
        'content': {
          'msgtype': 'm.audio',
          'body': 'Voice message.ogg',
          'org.matrix.msc3245.voice': <String, Object?>{},
        },
      },
    ];
    final ciphertexts = messages.map(encrypt).toList();

    final vectors = {
      'user_id': userId,
      'room_id': roomId,
      'session_id': outbound.sessionId,
      'pickle': pickle,
      'messages': [
        for (var i = 0; i < messages.length; i++)
          {
            'message_index': i,
            'ciphertext': ciphertexts[i],
            'plaintext_event': {...messages[i], 'room_id': roomId},
          },
      ],
    };
    File(
      'ios/NotificationServiceTests/Tests/NotificationCoreTests/Fixtures/megolm_vectors.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(vectors));
  });
}
