import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/pages/chat/attachments/add_attachment_menu.dart';
import 'package:fluffychat/person_chat/attach_panel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('am Handy mit Kamera, Standort und Video, am Desktop ohne', () {
    expect(attachPanelItems(L10nDe(), mobile: true).map((i) => i.label), [
      'Fotos',
      'Kamera',
      'Standort',
      'Dokument',
      'Abstimmung',
      'Video',
    ]);
    expect(attachPanelItems(L10nDe(), mobile: false).map((i) => i.action), [
      AddPopupMenuActions.media,
      AddPopupMenuActions.file,
      AddPopupMenuActions.poll,
    ]);
  });

  testWidgets('vier je Reihe, ein Tipp meldet die Aktion', (tester) async {
    AddPopupMenuActions? picked;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 360,
              child: AttachPanel(mobile: true, onSelected: (a) => picked = a),
            ),
          ),
        ),
      ),
    );
    // Übersetzungen laden asynchron.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final fotos = tester.getTopLeft(find.text('Fotos'));
    expect(tester.getTopLeft(find.text('Dokument')).dy, fotos.dy);
    expect(
      tester.getTopLeft(find.text('Abstimmung')).dy,
      greaterThan(fotos.dy),
    );

    await tester.tap(find.text('Standort'));
    expect(picked, AddPopupMenuActions.location);
  });

  testWidgets('Kamera neben der Eingabe: Tippen Foto, Halten Video', (
    tester,
  ) async {
    final taken = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CameraHoldButton(
              onPhoto: () => taken.add('foto'),
              onVideo: () => taken.add('video'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.camera_alt_outlined));
    expect(taken, ['foto']);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.camera_alt_outlined)),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byIcon(Icons.videocam), findsOneWidget);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));
    expect(taken, ['foto', 'video']);
    expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);
  });
}
