import 'package:flutter_test/flutter_test.dart';

import 'package:fluffychat/utils/messenger_keepalive.dart';

void main() {
  test('Termine alle 9 Tage um 19 Uhr ab dem 14.12.2026', () {
    expect(MessengerKeepalive.nextDates(DateTime(2026, 12, 14, 21), count: 2), [
      DateTime(2026, 12, 23, 19),
      DateTime(2027, 1, 1, 19),
    ]);
    // Am fälligen Tag vor 19 Uhr: heute.
    expect(
      MessengerKeepalive.nextDates(DateTime(2026, 12, 23, 8), count: 1),
      [DateTime(2026, 12, 23, 19)],
    );
    // Danach: der nächste.
    expect(
      MessengerKeepalive.nextDates(DateTime(2026, 12, 23, 19, 30), count: 1),
      [DateTime(2027, 1, 1, 19)],
    );
  });
}
