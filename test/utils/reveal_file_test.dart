import 'package:dbus/dbus.dart';
import 'package:fluffychat/utils/reveal_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ShowItems bekommt die Datei als URI (as) und eine leere ID', () {
    final args = fileManagerShowItemsArgs('/home/a/Downloads/Mein Bild.png');
    expect(args.map((v) => v.signature.value).join(), 'ass');
    expect(
      args.first,
      DBusArray.string(['file:///home/a/Downloads/Mein%20Bild.png']),
    );
    expect(args.last, const DBusString(''));
  });
}
