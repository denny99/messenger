import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_icon.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final midDecember = DateTime(2026, 12, 16);
  final newYearsEve = DateTime(2026, 12, 31, 18);
  final july = DateTime(2027, 7, 1);

  group('SeasonIcon.seasonOf', () {
    test('Kalender-Saison nur, wenn Saison-Look und Saison-Symbol an sind', () {
      Season? of(bool look, bool icon, DateTime now) =>
          SeasonIcon.seasonOf(lookOn: look, iconOn: icon, now: now);
      expect(of(true, true, midDecember), Season.christmas);
      expect(of(true, true, newYearsEve), Season.newyear);
      expect(of(true, true, july), Season.summer);
      expect(of(false, true, midDecember), isNull);
      expect(of(true, false, midDecember), isNull);
      expect(of(false, false, july), isNull);
    });
  });

  group('SeasonIcon.apply', () {
    final sent = <Object?>[];
    var reply = true;

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      await AppSettings.init(loadWebConfigFile: false);
    });

    setUp(() async {
      sent.clear();
      reply = true;
      SeasonIcon.resetForTest();
      await SeasonLook.setEnabled(true);
      await SeasonLook.setPreview(SeasonLook.auto);
      await AppSettings.seasonIcon.setItem(true);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SeasonIcon.channel, (call) async {
            expect(call.method, 'setSeasonIcon');
            sent.add(call.arguments);
            return reply;
          });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SeasonIcon.channel, null);
    });

    test('Saison-Symbol ist standardmäßig an', () {
      expect(AppSettings.seasonIcon.defaultValue, isTrue);
    });

    test('schickt die Saison des Kalenders, nicht die der Vorschau', () async {
      await SeasonLook.setPreview(Season.halloween.name);
      await SeasonIcon.apply(now: midDecember);
      expect(sent, ['christmas']);
    });

    test(
      'schickt null für das normale Symbol, wenn eins der beiden aus ist',
      () async {
        await SeasonLook.setEnabled(false);
        await SeasonIcon.apply(now: midDecember);
        await SeasonLook.setEnabled(true);
        await AppSettings.seasonIcon.setItem(false);
        await SeasonIcon.apply(now: midDecember);
        // Das zweite null ist schon bestätigt und geht nicht noch einmal hinaus.
        expect(sent, [null]);
      },
    );

    test('schickt nur, wenn sich das Symbol ändert', () async {
      await SeasonIcon.apply(now: midDecember);
      await SeasonIcon.apply(now: DateTime(2026, 12, 20));
      await SeasonIcon.apply(now: newYearsEve);
      expect(sent, ['christmas', 'newyear']);
    });

    test(
      'versucht es erneut, solange die native Seite nicht bestätigt',
      () async {
        reply = false; // iOS: App nicht aktiv
        await SeasonIcon.apply(now: july);
        reply = true;
        await SeasonIcon.apply(now: july);
        await SeasonIcon.apply(now: july);
        expect(sent, ['summer', 'summer']);
      },
    );

    test('Ausschalten des Schalters stellt das normale Symbol her', () async {
      await SeasonIcon.apply(now: midDecember);
      await SeasonIcon.setEnabled(false);
      expect(sent, ['christmas', null]);
    });

    test(
      'auch am Mac und unter Linux, nicht auf anderen Plattformen',
      () async {
        for (final platform in [TargetPlatform.macOS, TargetPlatform.linux]) {
          debugDefaultTargetPlatformOverride = platform;
          await SeasonIcon.apply(now: july);
          expect(sent, ['summer']);
          SeasonIcon.resetForTest();
          sent.clear();
        }
        for (final platform in [
          TargetPlatform.android,
          TargetPlatform.windows,
        ]) {
          debugDefaultTargetPlatformOverride = platform;
          expect(SeasonIcon.supported, isFalse);
          await SeasonIcon.apply(now: july);
        }
        expect(sent, isEmpty);
      },
    );
  });
}
