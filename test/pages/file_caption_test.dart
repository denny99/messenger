// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/file_caption.dart';
import 'package:fluffychat/utils/file_description.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeMatrix extends MatrixState {
  final Client fake;
  final SharedPreferences fakeStore;
  _FakeMatrix(this.fake, this.fakeStore);
  @override
  Client get client => fake;
  @override
  SharedPreferences get store => fakeStore;
}

void main() {
  test('Bild mit Text: bis 400 breit, nie schmaler als 256', () {
    expect(captionedImageSize(double.infinity), 400);
    expect(captionedImageSize(1200), 400);
    expect(captionedImageSize(430), 318);
    expect(captionedImageSize(320), 256);
  });

  testWidgets('Bildtext aus WhatsApp: fett statt **', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await AppSettings.init(loadWebConfigFile: false);
    final client = await tester.runAsync(
      () async => Client(
        'file_caption_test',
        database: await MatrixSdkDatabase.init(
          'file_caption_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final room = Room(
      id: RoomId('!chat:x'),
      client: client!,
      membership: Membership.join,
    );
    final event = Event(
      content: {
        'msgtype': 'm.image',
        'filename': 'image.jpg',
        'body': '*Zwei Tage G20:* Im Mittelpunkt',
        'format': 'org.matrix.custom.html',
        'formatted_body': '<strong>Zwei Tage G20:</strong> Im Mittelpunkt',
        'url': 'mxc://x/bild',
      },
      type: EventTypes.Message,
      eventId: EventId(r'$bild'),
      senderId: UserId('@a:x'),
      originServerTs: DateTime(2026, 12, 16),
      room: room,
    );
    // So kam es bisher an: das SDK macht aus <strong> sichtbare Sterne.
    expect(event.fileDescription, contains('**Zwei Tage G20:**'));

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: FileCaption(
              event: event,
              text: event.fileDescription!,
              textColor: Colors.white,
              linkColor: Colors.blue,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final texts = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((t) => t.text.toPlainText())
        .join(' ');
    expect(texts, contains('Zwei Tage G20:'));
    expect(texts, isNot(contains('*')));
    var bold = false;
    void walk(InlineSpan span, TextStyle? inherited) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span is TextSpan) {
        if ((span.text ?? '').contains('Zwei Tage') &&
            style?.fontWeight == FontWeight.bold) {
          bold = true;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          walk(child, style);
        }
      }
    }

    for (final t in tester.widgetList<RichText>(find.byType(RichText))) {
      walk(t.text, null);
    }
    expect(bold, isTrue);
  });
}
