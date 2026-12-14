import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

/// Erinnerung, WhatsApp und Signal auf dem iPhone zu öffnen: Sonst trennen
/// die Apps nach etwa 14 Tagen die verknüpften Geräte, und die Bridges
/// verlieren die Verbindung. Alle 9 Tage um 19:00, gezählt ab dem
/// 14.12.2026 (Bridge-Login); je eine Mitteilung, ein Tipp öffnet die App.
///
/// Lokale Mitteilungen, bei jedem Start neu geplant (die nächsten vier
/// Termine), damit es auch ohne Server und ohne Push klappt.
class MessengerKeepalive {
  MessengerKeepalive._();

  static final _anchor = DateTime(2026, 12, 14);
  static const _intervalDays = 9;
  static const _hour = 19;
  static const _upcoming = 4;
  static const _firstId = 9100;

  /// Präfix der Payload; der Rest ist die Adresse der App.
  static const payloadPrefix = 'open-url:';

  static const _apps = [
    (
      title: '🟢 WhatsApp öffnen',
      body:
          'Tippen öffnet WhatsApp. Einmal kurz reinschauen, damit die Bridge verbunden bleibt.',
      url: 'whatsapp://',
    ),
    (
      title: '🔵 Signal öffnen',
      body:
          'Tippen öffnet Signal. Einmal kurz reinschauen, damit die Bridge verbunden bleibt.',
      url: 'sgnl://',
    ),
  ];

  /// Die nächsten [count] Termine ab [now], Ortszeit.
  static List<DateTime> nextDates(DateTime now, {int count = _upcoming}) {
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(_anchor).inDays;
    // Erster Termin: heute, wenn fällig und vor 19 Uhr, sonst der nächste.
    var k = days <= 0 ? 1 : (days / _intervalDays).ceil();
    if (k * _intervalDays == days && now.hour >= _hour) k++;
    if (k == 0) k = 1;
    return [
      for (var i = 0; i < count; i++)
        DateTime(
          _anchor.year,
          _anchor.month,
          _anchor.day + (k + i) * _intervalDays,
          _hour,
        ),
    ];
  }

  /// Plant die Mitteilungen neu (nur iPhone).
  static Future<void> schedule(FlutterLocalNotificationsPlugin plugin) async {
    if (!PlatformInfos.isIOS) return;
    try {
      tzdata.initializeTimeZones();
      for (var i = 0; i < _upcoming * _apps.length; i++) {
        await plugin.cancel(id: _firstId + i);
      }
      final dates = nextDates(DateTime.now());
      var id = _firstId;
      for (final date in dates) {
        for (final app in _apps) {
          await plugin.zonedSchedule(
            id: id++,
            title: app.title,
            body: app.body,
            scheduledDate: tz.TZDateTime.from(date.toUtc(), tz.UTC),
            notificationDetails: const NotificationDetails(
              iOS: DarwinNotificationDetails(threadIdentifier: 'erinnerung'),
            ),
            androidScheduleMode: AndroidScheduleMode.inexact,
            payload: '$payloadPrefix${app.url}',
          );
        }
      }
      Logs().i('Messenger-Erinnerung geplant ab ${dates.first}');
    } catch (e, s) {
      Logs().w('Messenger-Erinnerung nicht geplant', e, s);
    }
  }

  /// Öffnet die App aus der Payload einer Erinnerung. False, wenn die
  /// Payload keine Erinnerung ist.
  static Future<bool> handleTap(String? payload) async {
    if (payload == null || !payload.startsWith(payloadPrefix)) return false;
    final url = Uri.parse(payload.substring(payloadPrefix.length));
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e, s) {
      Logs().w('$url ließ sich nicht öffnen', e, s);
    }
    return true;
  }
}
