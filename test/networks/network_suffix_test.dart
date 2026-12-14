import 'package:flutter_test/flutter_test.dart';

import 'package:fluffychat/networks/room_display_name.dart';

void main() {
  test('Netz-Endungen fallen weg, anderes bleibt', () {
    expect(withoutNetworkSuffix('Laura Preis (WA)'), 'Laura Preis');
    expect(withoutNetworkSuffix('Paul Schult (Signal)'), 'Paul Schult');
    expect(withoutNetworkSuffix('Carsten (Google Chat): Ok'), 'Carsten: Ok');
    expect(
      withoutNetworkSuffix('Kathi (WA) hat ein Bild gesendet'),
      'Kathi hat ein Bild gesendet',
    );
    expect(withoutNetworkSuffix('Bot (bot)'), 'Bot (bot)');
    expect(withoutNetworkSuffix('Termin (WAL)'), 'Termin (WAL)');
  });
}
