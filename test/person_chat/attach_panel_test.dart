import 'package:fluffychat/pages/chat/attachments/add_attachment_menu.dart';
import 'package:fluffychat/person_chat/attach_panel.dart';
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
}
