import 'package:fluffychat/person_chat/composer_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const desktop = [ComposerTab.emojis, ComposerTab.stickers, ComposerTab.gifs];
  const mobile = [ComposerTab.stickers, ComposerTab.gifs];

  test('ohne Gemerktes der erste Tab', () {
    expect(initialComposerTabIndex(desktop), 0);
    expect(initialComposerTabIndex(mobile), 0);
  });

  test('gemerkter Tab nach Namen, auch wenn Emojis fehlen', () {
    expect(initialComposerTabIndex(desktop, savedName: 'gifs'), 2);
    expect(initialComposerTabIndex(mobile, savedName: 'gifs'), 1);
    expect(initialComposerTabIndex(mobile, savedName: 'stickers'), 0);
  });

  test('Emojis gemerkt, am Handy gibt es sie nicht: erster Tab', () {
    expect(initialComposerTabIndex(mobile, savedName: 'emojis'), 0);
    expect(initialComposerTabIndex(mobile, legacyIndex: 0), 0);
  });

  test('alte Nummer aus der Folge Emojis, Sticker, GIFs', () {
    expect(initialComposerTabIndex(mobile, legacyIndex: 2), 1);
    expect(initialComposerTabIndex(desktop, legacyIndex: 1), 1);
    expect(initialComposerTabIndex(desktop, legacyIndex: 7), 0);
  });

  test('der Name geht vor der alten Nummer', () {
    expect(
      initialComposerTabIndex(desktop, savedName: 'stickers', legacyIndex: 2),
      1,
    );
  });
}
