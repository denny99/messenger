// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/person_chat/scheduled_messages.dart';
import 'package:fluffychat/person_chat/scheduled_messages_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Prüft die Anfragen des [ScheduledMessagesService] gegen einen
/// nachgebauten Server (unverschlüsselter Raum, ohne vodozemac).
void main() {
  final requests = <http.Request>[];
  final pending = <Map<String, Object?>>[];

  Future<http.Response> server(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    if (request.method == 'PUT' && path.contains('/send/')) {
      final delay = int.parse(
        request.url.queryParameters['org.matrix.msc4140.delay']!,
      );
      pending.add({
        'delay_id': 'syd_1',
        'room_id': '!r:x',
        'type': 'm.room.message',
        'delay_ms': delay,
        'delayed_since_ts': DateTime.now().millisecondsSinceEpoch,
        'content': jsonDecode(request.body),
      });
      return http.Response(jsonEncode({'delay_id': 'syd_1'}), 200);
    }
    if (request.method == 'GET' && path.endsWith('/delayed_events')) {
      return http.Response(jsonEncode({'delayed_events': pending}), 200);
    }
    if (request.method == 'POST' && path.endsWith('/cancel')) {
      pending.removeWhere((e) => path.contains('/${e['delay_id']}/'));
      return http.Response('{}', 200);
    }
    return http.Response('{"errcode":"M_UNRECOGNIZED"}', 404);
  }

  late Client client;
  late Room room;
  late ScheduledMessagesService service;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    client = Client(
      'scheduled_messages_test',
      httpClient: MockClient(server),
      database: await MatrixSdkDatabase.init(
        'scheduled_messages_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    client.homeserver = Uri.parse('https://matrix.example.org');
    client.accessToken = 'test';
    room = Room(id: RoomId('!r:x'), client: client);
    service = ScheduledMessagesService(
      client,
      await SharedPreferences.getInstance(),
    );
  });

  test('planen, auflisten, abbrechen', () async {
    final sendAt = DateTime.now().add(const Duration(hours: 1));
    final delayId = await service.schedule(
      room,
      buildScheduledTextContent('Später'),
      l10n: L10nDe(),
      text: 'Später',
      sendAt: sendAt,
    );
    expect(delayId, 'syd_1');
    final put = requests.single;
    expect(put.method, 'PUT');
    expect(
      put.url.path,
      startsWith('/_matrix/client/v3/rooms/!r%3Ax/send/m.room.message/'),
    );
    final delay = int.parse(
      put.url.queryParameters['org.matrix.msc4140.delay']!,
    );
    expect(delay, closeTo(3600000, 5000));
    expect(jsonDecode(put.body), {'msgtype': 'm.text', 'body': 'Später'});

    final listed = await service.load({'!r:x'});
    expect(listed.single.text, 'Später');
    expect(listed.single.textKnown, isTrue);
    expect(await service.load({'!anderer:x'}), isEmpty);

    await service.act(delayId, DelayedEventAction.cancel);
    expect(
      requests.last.url.path,
      '/_matrix/client/unstable/org.matrix.msc4140/delayed_events/syd_1/cancel',
    );
    expect(await service.load({'!r:x'}), isEmpty);
  });
}
