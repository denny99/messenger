import 'package:fluffychat/pages/chat/attachments/add_attachment_menu.dart';
import 'package:fluffychat/person_chat/attach_panel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('am Handy mit Kamera, Standort und Video, am Desktop ohne', () {
    expect(attachPanelItems(mobile: true).map((i) => i.label), [
      'Fotos',
      'Kamera',
      'Standort',
      'Dokument',
      'Abstimmung',
      'Video',
    ]);
    expect(attachPanelItems(mobile: false).map((i) => i.action), [
      AddPopupMenuActions.media,
      AddPopupMenuActions.file,
      AddPopupMenuActions.poll,
    ]);
  });

  testWidgets('vier je Reihe, ein Tipp meldet die Aktion', (tester) async {
    AddPopupMenuActions? picked;
    await tester.pumpWidget(
      MaterialApp(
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

    final fotos = tester.getTopLeft(find.text('Fotos'));
    expect(tester.getTopLeft(find.text('Dokument')).dy, fotos.dy);
    expect(
      tester.getTopLeft(find.text('Abstimmung')).dy,
      greaterThan(fotos.dy),
    );

    await tester.tap(find.text('Standort'));
    expect(picked, AddPopupMenuActions.location);
  });

  testWidgets('Kamera halten zeigt Video, Loslassen startet Video', (
    tester,
  ) async {
    AddPopupMenuActions? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              child: AttachPanel(mobile: true, onSelected: (a) => picked = a),
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.videocam), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Kamera')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));
    // Der Kamera-Knopf zeigt jetzt Video (dazu der eigene Video-Knopf).
    expect(find.text('Kamera'), findsNothing);
    expect(find.byIcon(Icons.videocam), findsNWidgets(2));
    expect(picked, isNull);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));
    expect(picked, AddPopupMenuActions.videoCamera);
    expect(find.text('Kamera'), findsOneWidget);

    await tester.tap(find.text('Kamera'));
    expect(picked, AddPopupMenuActions.photoCamera);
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
