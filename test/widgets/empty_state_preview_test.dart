// Messenger (Leere Seiten): Vorschaubilder der leeren Seiten und des
// Partyhuts, hell und dunkel. Läuft nur mit Zielordner:
//   fvm flutter test --no-pub test/widgets/empty_state_preview_test.dart \
//     --dart-define=EMPTY_STATE_PREVIEW=/pfad/zum/ordner
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/birthday.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/empty_state.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('EMPTY_STATE_PREVIEW');
const _fonts = String.fromEnvironment(
  'EMPTY_STATE_PREVIEW_FONTS',
  defaultValue: 'fvm/versions/3.50.3/bin/cache/artifacts/material_fonts',
);

const _assets = [
  EmptyState.faceAwake,
  EmptyState.faceCurious,
  EmptyState.faceAsleep,
  EmptyState.magnifier,
  EmptyState.letterZ,
  PartyHat.asset,
];

Future<void> _loadFonts() async {
  final dir = _fonts.startsWith('/')
      ? _fonts
      : '${Platform.environment['HOME']}/$_fonts';
  Future<ByteData> bytes(String name) async =>
      ByteData.sublistView(File('$dir/$name').readAsBytesSync());
  await (FontLoader('Roboto')
        ..addFont(bytes('Roboto-Regular.ttf'))
        ..addFont(bytes('Roboto-Medium.ttf')))
      .load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(bytes('MaterialIcons-Regular.otf'))).load();
}

ContactPerson _person(String name, Color color) {
  final today = DateTime.now();
  return ContactPerson.fromEntry(
    ContactBookEntry(
      id: name,
      displayName: name,
      phones: const [],
      emails: const [],
      thumbnail: _avatarPng[color],
      birthday: ContactBirthday(month: today.month, day: today.day),
    ),
  );
}

final _avatarPng = <Color, Uint8List>{};

Future<Uint8List> _solid(Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(
    recorder,
  ).drawRect(const Rect.fromLTWH(0, 0, 64, 64), Paint()..color = color);
  final image = await recorder.endRecording().toImage(64, 64);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('Vorschau der leeren Seiten', (tester) async {
    await tester.runAsync(_loadFonts);
    const colors = [
      Color(0xFF7FB3D5), // theme-ok: Testbild
      Color(0xFFE59866), // theme-ok: Testbild
      Color(0xFF82E0AA), // theme-ok: Testbild
    ];
    await tester.runAsync(() async {
      for (final c in colors) {
        _avatarPng[c] = await _solid(c);
      }
    });
    tester.view.physicalSize = const Size(1500, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final brightness in Brightness.values) {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          debugShowCheckedModeBanner: false,
          home: Builder(
            builder: (context) => Theme(
              data: FluffyThemes.buildTheme(
                context,
                brightness,
                const Color(0xFF3B25B5), // theme-ok: Testfarbe
              ),
              child: Builder(
                builder: (context) {
                  final l10n = L10n.of(context);
                  return MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(disableAnimations: true),
                    child: RepaintBoundary(
                      key: key,
                      child: Scaffold(
                        body: Column(
                          children: [
                            SizedBox(
                              height: 440,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: EmptyState(
                                      kind: EmptyStateKind.empty,
                                      text: l10n.emptyStateNoChats,
                                      detail: l10n.emptyStateNoChatsDetail,
                                    ),
                                  ),
                                  Expanded(
                                    child: EmptyState(
                                      kind: EmptyStateKind.noResults,
                                      text: l10n.emptyStateNothingFound,
                                    ),
                                  ),
                                  Expanded(
                                    child: EmptyState(
                                      kind: EmptyStateKind.offline,
                                      text: l10n.emptyStateOffline,
                                      detail: l10n.emptyStateOfflineDetail(
                                        'Omnigram',
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: EmptyState(
                                      kind: EmptyStateKind.empty,
                                      text: l10n.personChatNoMessagesWith(
                                        'Anna',
                                      ),
                                      detail: l10n.emptyStateSayHello,
                                      framed: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(),
                            const SizedBox(height: 60),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (final (i, size) in [
                                  36.0,
                                  44.0,
                                  80.0,
                                ].indexed)
                                  Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: PersonAvatar(
                                      _person('Anna', colors[i]),
                                      size: size,
                                    ),
                                  ),
                                const SizedBox(width: 24),
                                SizedBox(
                                  width: 420,
                                  child: ListTile(
                                    leading: PersonAvatar(
                                      _person('Anna', colors[0]),
                                    ),
                                    title: const Row(
                                      children: [
                                        Expanded(child: Text('Anna Beispiel')),
                                        BirthdayHint(),
                                      ],
                                    ),
                                    subtitle: const Text('Bis später!'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final context = tester.element(find.byType(Scaffold));
      await tester.runAsync(() async {
        for (final asset in _assets) {
          await precacheImage(AssetImage(asset), context);
        }
        for (final png in _avatarPng.values) {
          await precacheImage(MemoryImage(png), context);
        }
      });
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(_out).createSync(recursive: true);
        File(
          '$_out/empty_states_${brightness.name}.png',
        ).writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
  }, skip: _out.isEmpty);
}
