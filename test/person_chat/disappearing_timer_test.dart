// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/disappearing_timer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Inhalte von `com.beeper.room_features`, wie sie die Bridges auf dem Server
// setzen (gekürzt auf das, was hier zählt).
const _whatsappDm = <String, Object?>{
  'id': 'fi.mau.whatsapp.capabilities.2026_10_01+ffmpeg+dm',
  'disappearing_timer': {
    'types': ['after_send'],
    'timers': [86400000, 604800000, 7776000000],
  },
};
const _signalGroup = <String, Object?>{
  'id': 'fi.mau.signal.capabilities.2026_10_21+ffmpeg',
  'disappearing_timer': {
    'types': ['after_read'],
  },
};
const _mail = <String, Object?>{'id': 'matrimail-email-v2'};

void main() {
  group('Fähigkeit aus den Raumfunktionen', () {
    test('WhatsApp: nach dem Senden, nur 24 h, 7 T, 90 T, Einzelchat', () {
      final cap = DisappearingCapability.fromRoomFeatures(_whatsappDm)!;
      expect(cap.type, 'after_send');
      expect(cap.isDirect, isTrue);
      expect(cap.presets, DisappearingPreset.values);
      expect(cap.supports(const Duration(days: 30)), isFalse);
      expect(cap.supports(Duration.zero), isTrue);
    });

    test('Signal: nach dem Lesen, jeder Wert, Gruppe', () {
      final cap = DisappearingCapability.fromRoomFeatures(_signalGroup)!;
      expect(cap.type, 'after_read');
      expect(cap.timers, isNull);
      expect(cap.isDirect, isFalse);
      expect(cap.supports(const Duration(days: 30)), isTrue);
      expect(cap.presets, DisappearingPreset.values);
    });

    test('Mail, Steam, leere Typen: nichts', () {
      expect(DisappearingCapability.fromRoomFeatures(_mail), isNull);
      expect(DisappearingCapability.fromRoomFeatures(const {}), isNull);
      expect(
        DisappearingCapability.fromRoomFeatures(const {
          'disappearing_timer': {'types': <String>[]},
        }),
        isNull,
      );
    });

    test('nur erlaubte Vorgaben im Menü', () {
      const cap = DisappearingCapability(
        types: ['after_send'],
        timers: [Duration(days: 7)],
      );
      expect(cap.presets, [DisappearingPreset.off, DisappearingPreset.days7]);
    });

    test('mehrere Bridges im Raum: die erste mit Timer', () {
      final cap = disappearingCapabilityFrom([_mail, _whatsappDm]);
      expect(cap?.type, 'after_send');
      expect(disappearingCapabilityFrom([_mail]), isNull);
    });
  });

  group('Zustand com.beeper.disappearing_timer', () {
    test('lesen: an, aus, Bridge-Variante mit exclude_from_timeline', () {
      expect(
        parseDisappearingTimer(const {
          'com.beeper.exclude_from_timeline': true,
          'timer': 7776000000,
          'type': 'after_send',
        }),
        const Duration(days: 90),
      );
      expect(
        parseDisappearingTimer(const {
          'com.beeper.exclude_from_timeline': true,
        }),
        isNull,
      );
      expect(parseDisappearingTimer(const {}), isNull);
      expect(parseDisappearingTimer(null), isNull);
      expect(
        parseDisappearingTimer(const {'type': 'after_read', 'timer': 0}),
        isNull,
      );
    });

    test('bauen: Typ der Bridge, Timer in ms, aus = {}', () {
      final wa = DisappearingCapability.fromRoomFeatures(_whatsappDm)!;
      final signal = DisappearingCapability.fromRoomFeatures(_signalGroup)!;
      expect(buildDisappearingTimerContent(wa, const Duration(days: 90)), {
        'type': 'after_send',
        'timer': 7776000000,
      });
      expect(buildDisappearingTimerContent(signal, const Duration(hours: 24)), {
        'type': 'after_read',
        'timer': 86400000,
      });
      expect(buildDisappearingTimerContent(wa, Duration.zero), isEmpty);
      // Hin und zurück.
      expect(
        parseDisappearingTimer(
          buildDisappearingTimerContent(wa, const Duration(days: 7)),
        ),
        const Duration(days: 7),
      );
    });
  });

  group('Vorauswahl und Texte', () {
    late L10n l10n;
    setUpAll(() async => l10n = await lookupL10n(const Locale('de')));

    const all = DisappearingPreset.values;

    test('Standard, solange aus; sonst der eingestellte Wert', () {
      expect(
        disappearingPreselection(
          all,
          current: null,
          standard: DisappearingPreset.days90,
        ),
        DisappearingPreset.days90,
      );
      expect(
        disappearingPreselection(
          all,
          current: const Duration(days: 7),
          standard: DisappearingPreset.days90,
        ),
        DisappearingPreset.days7,
      );
      // Unbekannter Wert (am Telefon gesetzt): Standard.
      expect(
        disappearingPreselection(
          all,
          current: const Duration(days: 30),
          standard: DisappearingPreset.hours24,
        ),
        DisappearingPreset.hours24,
      );
      // Standard nicht erlaubt: der längste angebotene.
      expect(
        disappearingPreselection(
          const [DisappearingPreset.off, DisappearingPreset.days7],
          current: null,
          standard: DisappearingPreset.days90,
        ),
        DisappearingPreset.days7,
      );
    });

    test('Einstellung in Tagen', () {
      expect(DisappearingPreset.ofDays(90), DisappearingPreset.days90);
      expect(DisappearingPreset.ofDays(1), DisappearingPreset.hours24);
      expect(DisappearingPreset.ofDays(0), DisappearingPreset.off);
      expect(DisappearingPreset.ofDays(5), DisappearingPreset.days90);
      expect(DisappearingPreset.hours24.days, 1);
    });

    test('Beschriftungen der Vorgaben, deutsch und englisch', () async {
      expect(
        [for (final p in DisappearingPreset.values) p.label(l10n)],
        ['Aus', '24 Stunden', '7 Tage', '90 Tage'],
      );
      expect(
        [for (final p in DisappearingPreset.values) p.afterLabel(l10n)],
        ['Aus', '24 Stunden', '7 Tagen', '90 Tagen'],
      );
      final en = await lookupL10n(const Locale('en'));
      expect(DisappearingPreset.days7.label(en), '7 days');
      expect(
        disappearingTooltip(en, const Duration(hours: 1)),
        'Messages disappear after 1 hour',
      );
    });

    test('Kurzform', () {
      expect(disappearingShortLabel(l10n, const Duration(days: 90)), '90 Tage');
      expect(disappearingShortLabel(l10n, const Duration(days: 7)), '7 Tage');
      expect(disappearingShortLabel(l10n, const Duration(hours: 24)), '24 Std');
      expect(
        disappearingShortLabel(l10n, const Duration(minutes: 30)),
        '30 Min',
      );
      expect(disappearingShortLabel(l10n, const Duration(seconds: 10)), '10 s');
    });

    test('Tooltip im Chatkopf', () {
      expect(
        disappearingTooltip(l10n, const Duration(days: 90)),
        'Nachrichten verschwinden nach 90 Tagen',
      );
      expect(
        disappearingTooltip(l10n, const Duration(hours: 24)),
        'Nachrichten verschwinden nach 24 Stunden',
      );
      expect(
        disappearingTooltip(l10n, const Duration(hours: 1)),
        'Nachrichten verschwinden nach 1 Stunde',
      );
      expect(
        disappearingTooltip(l10n, const Duration(minutes: 30)),
        'Nachrichten verschwinden nach 30 Minuten',
      );
      expect(
        disappearingTooltip(l10n, const Duration(seconds: 10)),
        'Nachrichten verschwinden nach 10 Sekunden',
      );
    });

    test('mehrere Netze: Liste, gemeinsame Dauern, gemeinsamer Timer', () {
      expect(joinAndList(l10n, ['WhatsApp']), 'WhatsApp');
      expect(joinAndList(l10n, ['WhatsApp', 'Signal']), 'WhatsApp und Signal');
      expect(
        joinAndList(l10n, ['WhatsApp', 'Signal', 'Telegram']),
        'WhatsApp, Signal und Telegram',
      );
      final wa = DisappearingCapability.fromRoomFeatures({
        'disappearing_timer': {
          'types': ['after_send'],
          'timers': [86400000, 604800000, 7776000000],
        },
      })!;
      final signal = DisappearingCapability.fromRoomFeatures({
        'disappearing_timer': {
          'types': ['after_read'],
        },
      })!;
      expect(commonDisappearingPresets([wa, signal]), wa.presets);
      expect(
        commonDisappearingTimer([
          const Duration(days: 90),
          const Duration(days: 90),
        ]),
        const Duration(days: 90),
      );
      expect(commonDisappearingTimer([null, Duration.zero]), Duration.zero);
      expect(commonDisappearingTimer([const Duration(days: 90), null]), isNull);
      final both = disappearingConfirmText(
        l10n,
        name: 'Marvin',
        network: joinAndList(l10n, ['WhatsApp', 'Signal']),
        isDirect: true,
        choice: DisappearingPreset.days90,
      );
      expect(both, startsWith('Marvin sieht in WhatsApp und Signal'));
    });

    test('Rückfrage sagt, dass der Kontakt es sieht', () {
      final on = disappearingConfirmText(
        l10n,
        name: 'Anna',
        network: 'WhatsApp',
        isDirect: true,
        choice: DisappearingPreset.days90,
      );
      expect(on, contains('Anna sieht in WhatsApp'));
      expect(on, contains('selbstlöschende Nachrichten eingeschaltet hast'));
      expect(on, contains('nach 90 Tagen'));
      final off = disappearingConfirmText(
        l10n,
        name: 'Familie',
        network: 'Signal',
        isDirect: false,
        choice: DisappearingPreset.off,
      );
      expect(off, startsWith('Alle in „Familie“ sehen in Signal'));
      expect(off, contains('ausgeschaltet'));
    });
  });

  group('aus dem Raum', () {
    late Client client;
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
      client = Client(
        'disappearing_timer_test',
        database: await MatrixSdkDatabase.init(
          'disappearing_timer_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
    });

    StrippedStateEvent state(
      String type,
      Map<String, Object?> content, [
      String stateKey = '',
    ]) => StrippedStateEvent(
      type: type,
      content: content,
      senderId: UserId('@whatsappbot:x'),
      stateKey: stateKey,
    );

    test('Raumfunktionen je Bridge-Schlüssel und Timer', () {
      final room = Room(id: RoomId('!wa:x'), client: client)
        ..setState(state(roomFeaturesStateType, _whatsappDm, 'x/whatsapp'))
        ..setState(
          state(disappearingTimerStateType, const {
            'type': 'after_send',
            'timer': 604800000,
          }),
        );
      expect(disappearingCapabilityOf(room)?.type, 'after_send');
      expect(disappearingTimerOf(room), const Duration(days: 7));
    });

    test('Mail-Raum: keine Fähigkeit, kein Timer', () {
      final room = Room(id: RoomId('!mail:x'), client: client)
        ..setState(state(roomFeaturesStateType, _mail, 'x/matrimail'));
      expect(disappearingCapabilityOf(room), isNull);
      expect(disappearingTimerOf(room), isNull);
    });
  });
}
