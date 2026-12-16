// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/person_chat/timeline_widgets.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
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
    expect(TimelineBackdrop.isSet(client), isTrue);
    final view = tester.widget<SeasonSceneView>(find.byType(SeasonSceneView));
    expect(view.season, seasonFor(DateTime.now()));
    expect(view.dark, isTrue);
    expect(find.byType(TimelineWallpaper), findsNothing);

    await SeasonLook.setPreview(Season.halloween.name);
    await tester.pump();
    expect(
      tester.widget<SeasonSceneView>(find.byType(SeasonSceneView)).season,
      Season.halloween,
    );

    await SeasonLook.setEnabled(false);
    await tester.pump();
    expect(find.byType(SeasonSceneView), findsNothing);
    expect(TimelineBackdrop.isSet(client), isFalse);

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
