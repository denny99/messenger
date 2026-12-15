import 'package:fluffychat/utils/matrix_sdk_extensions/read_marker_extension.dart';
import 'package:flutter_test/flutter_test.dart';

ReadMarkerCandidate ev(
  String id, {
  bool synced = true,
  bool visible = true,
  bool inThread = false,
}) => (eventId: id, synced: synced, visible: visible, inThread: inThread);

void main() {
  group('readMarkerTargets ohne Ziel (alles gelesen)', () {
    test('leerer Verlauf: kein Ziel', () {
      expect(readMarkerTargets([]), isNull);
      expect(readMarkerTargets([ev(r'$p', synced: false)]), isNull);
    });

    test('Bestätigung auf die versteckte Reaktion, Lesemarke auf die '
        'letzte sichtbare Nachricht', () {
      final targets = readMarkerTargets([
        ev(r'$reaction', visible: false),
        ev(r'$message'),
      ]);
      expect(targets?.receipt, r'$reaction');
      expect(targets?.fullyRead, r'$message');
    });

    test('nicht gesendete Ereignisse zählen nicht', () {
      final targets = readMarkerTargets([
        ev(r'$sending', synced: false),
        ev(r'$message'),
      ]);
      expect(targets?.receipt, r'$message');
      expect(targets?.fullyRead, r'$message');
    });

    test('nur versteckte Ereignisse: beides auf das neueste', () {
      final targets = readMarkerTargets([
        ev(r'$r2', visible: false),
        ev(r'$r1', visible: false),
      ]);
      expect(targets?.receipt, r'$r2');
      expect(targets?.fullyRead, r'$r2');
    });

    test('#3697: Lesemarke nie auf eine Thread-Antwort', () {
      final targets = readMarkerTargets([
        ev(r'$threadReply', inThread: true),
        ev(r'$root'),
        ev(r'$older'),
      ]);
      expect(targets?.receipt, r'$threadReply');
      expect(targets?.fullyRead, r'$root');
    });
  });

  group('readMarkerTargets mit Ziel', () {
    test('Bestätigung rückt über direkt folgende versteckte Ereignisse', () {
      final targets = readMarkerTargets([
        ev(r'$newer'),
        ev(r'$r2', visible: false),
        ev(r'$r1', visible: false),
        ev(r'$target'),
      ], eventId: r'$target');
      expect(targets?.fullyRead, r'$target');
      expect(targets?.receipt, r'$r2');
    });

    test('sichtbare Nachricht danach: Bestätigung bleibt', () {
      final targets = readMarkerTargets([
        ev(r'$newer'),
        ev(r'$target'),
      ], eventId: r'$target');
      expect(targets?.receipt, r'$target');
    });

    test('Ziel nicht im Verlauf: beides auf das Ziel', () {
      final targets = readMarkerTargets([
        ev(r'$r', visible: false),
      ], eventId: r'$elsewhere');
      expect(targets?.fullyRead, r'$elsewhere');
      expect(targets?.receipt, r'$elsewhere');
    });
  });
}
