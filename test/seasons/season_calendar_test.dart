import 'dart:io';

import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Season on(int year, int month, int day) =>
      seasonFor(DateTime(year, month, day));

  group('easterSunday', () {
    test('kennt Ostern 2025 bis 2027', () {
      expect(easterSunday(2025), DateTime.utc(2025, 4, 20));
      expect(easterSunday(2026), DateTime.utc(2026, 4, 5));
      expect(easterSunday(2027), DateTime.utc(2027, 3, 28));
    });
  });

  group('seasonFor', () {
    test('Silvester 28.12. bis 2.1., davor Weihnachten, danach Winter', () {
      expect(on(2026, 12, 27), Season.christmas);
      expect(on(2026, 12, 28), Season.newyear);
      expect(on(2026, 12, 31), Season.newyear);
      expect(on(2027, 1, 1), Season.newyear);
      expect(on(2027, 1, 2), Season.newyear);
      expect(on(2027, 1, 3), Season.winter);
    });

    test('Jahreswechsel hängt nur am Datum, nicht an der Uhrzeit', () {
      expect(seasonFor(DateTime(2026, 12, 27, 23, 59, 59)), Season.christmas);
      expect(seasonFor(DateTime(2026, 12, 28)), Season.newyear);
      expect(seasonFor(DateTime(2026, 12, 31, 23, 59, 59)), Season.newyear);
      expect(seasonFor(DateTime(2027, 1, 2, 23, 59, 59)), Season.newyear);
      expect(seasonFor(DateTime(2027, 1, 3)), Season.winter);
    });

    test('Winter bis Ende Februar, auch im Schaltjahr', () {
      expect(on(2027, 2, 28), Season.winter);
      expect(on(2027, 3, 1), Season.spring);
      expect(on(2028, 2, 29), Season.winter);
      expect(on(2028, 3, 1), Season.spring);
    });

    test('Ostern 2026: Gründonnerstag 2.4. bis Ostermontag 6.4.', () {
      expect(on(2026, 4, 1), Season.spring);
      expect(on(2026, 4, 2), Season.easter);
      expect(on(2026, 4, 5), Season.easter);
      expect(on(2026, 4, 6), Season.easter);
      expect(on(2026, 4, 7), Season.spring);
    });

    test('Ostern 2027: Gründonnerstag 25.3. bis Ostermontag 29.3.', () {
      expect(on(2027, 3, 24), Season.spring);
      expect(on(2027, 3, 25), Season.easter);
      expect(on(2027, 3, 28), Season.easter);
      expect(on(2027, 3, 29), Season.easter);
      expect(on(2027, 3, 30), Season.spring);
    });

    test('Frühling März bis Mai, Sommer Juni bis August', () {
      expect(on(2026, 3, 1), Season.spring);
      expect(on(2026, 5, 31), Season.spring);
      expect(on(2026, 6, 1), Season.summer);
      expect(on(2026, 8, 31), Season.summer);
      expect(on(2026, 9, 1), Season.autumn);
    });

    test('Halloween 24. bis 31.10. mitten im Herbst', () {
      expect(on(2026, 10, 23), Season.autumn);
      expect(on(2026, 10, 24), Season.halloween);
      expect(on(2026, 10, 31), Season.halloween);
      expect(on(2026, 11, 1), Season.autumn);
    });

    test('Herbst bis 14.11., ab 15.11. Weihnachten', () {
      expect(on(2026, 11, 14), Season.autumn);
      expect(on(2026, 11, 15), Season.christmas);
      expect(on(2026, 12, 1), Season.christmas);
    });
  });

  group('seasonDir', () {
    test('ein Ordner je Saison', () {
      expect(seasonDir(Season.christmas), 'assets/seasons/christmas/');
      expect(seasonDir(Season.newyear), 'assets/seasons/newyear/');
    });

    // Die Szenen liefert ein eigener Schritt (Grafiken). Solange keine einzige da ist, wartet der Test; sobald die
    // erste Saison geliefert ist, muss jede ihre scene.json haben.
    final delivered = Season.values.any(
      (season) => File('${seasonDir(season)}scene.json').existsSync(),
    );
    test(
      'jede Saison hat eine scene.json',
      () {
        for (final season in Season.values) {
          final path = '${seasonDir(season)}scene.json';
          expect(File(path).existsSync(), isTrue, reason: path);
        }
      },
      skip: delivered
          ? false
          : 'Die Szenen unter assets/seasons/<saison>/ sind noch nicht geliefert',
    );
  });
}
