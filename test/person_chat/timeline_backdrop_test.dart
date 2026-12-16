// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/person_chat/timeline_widgets.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'timeline_backdrop_test',
      database: await MatrixSdkDatabase.init(
        'timeline_backdrop_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  tearDown(() async {
    await SeasonLook.setEnabled(false);
    await SeasonLook.setPreview(SeasonLook.auto);
  });

  testWidgets('Saison-Look schaltet den Chat-Hintergrund sofort um', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: TimelineBackdrop(client),
      ),
    );
    expect(TimelineBackdrop.isSet(client), isFalse);
    expect(find.byType(SeasonSceneView), findsNothing);
    expect(find.byType(TimelineWallpaper), findsOneWidget);

    await SeasonLook.setEnabled(true);
    await tester.pump();
    // Szene und Hintergrundbild blenden über, danach nur noch die Szene.
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(TimelineBackdrop.isSet(client), isTrue);
    final view = tester.widget<SeasonSceneView>(find.byType(SeasonSceneView));
    expect(view.season, seasonFor(DateTime.now()));
    expect(view.dark, isTrue);
    expect(find.byType(TimelineWallpaper), findsNothing);

    await SeasonLook.setPreview(Season.halloween.name);
    await tester.pump();
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(
      tester.widget<SeasonSceneView>(find.byType(SeasonSceneView)).season,
      Season.halloween,
    );

    await SeasonLook.setEnabled(false);
    await tester.pump();
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(find.byType(SeasonSceneView), findsNothing);
    expect(TimelineBackdrop.isSet(client), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Hintergrund liegt auch hinter der Eingabe', (tester) async {
    const composer = Key('composer');
    Widget area({required bool enabled}) => MaterialApp(
      home: Scaffold(
        body: TimelineBackdropArea(
          client: client,
          enabled: enabled,
          child: const Column(
            children: [
              Expanded(child: SizedBox.expand()),
              SizedBox(key: composer, height: 80, width: 300),
            ],
          ),
        ),
      ),
    );

    await SeasonLook.setEnabled(true);
    await tester.pumpWidget(area(enabled: true));
    final scene = tester.getRect(find.byType(SeasonSceneView));
    final input = tester.getRect(find.byKey(composer));
    // Die Szene reicht bis unter die Eingabe, die Eingabe liegt darüber.
    expect(scene.bottom, input.bottom);
    expect(scene.contains(input.center), isTrue);
    expect(
      tester.getRect(find.byType(TimelineBackdropArea)),
      scene,
      reason: 'füllt den ganzen Chatbereich',
    );

    // Einladung: kein Hintergrund.
    await tester.pumpWidget(area(enabled: false));
    // Der Hintergrund blendet aus.
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(find.byType(TimelineBackdrop), findsNothing);
    expect(find.byKey(composer), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  test('seasonAt: feste Wahl vor dem Kalender, Unbekanntes wie auto', () async {
    final christmasDay = DateTime(2026, 12, 24);
    expect(SeasonLook.seasonAt(christmasDay), Season.christmas);
    await SeasonLook.setPreview(Season.easter.name);
    expect(SeasonLook.seasonAt(christmasDay), Season.easter);
    await SeasonLook.setPreview('gibtsnicht');
    expect(SeasonLook.previewSeason, isNull);
    expect(SeasonLook.seasonAt(christmasDay), Season.christmas);
  });
}
