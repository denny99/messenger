import 'package:fluffychat/config/themes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FluffyThemes.bubbleMaxWidth', () {
    const narrow = FluffyThemes.columnWidth * 1.5;

    test('Handy und schmale Fenster wie bisher', () {
      expect(FluffyThemes.bubbleMaxWidth(390), narrow);
      expect(
        FluffyThemes.bubbleMaxWidth(FluffyThemes.maxTimelineWidth),
        narrow,
      );
      expect(FluffyThemes.bubbleMaxWidth(double.infinity), narrow);
    });

    test('breiter Verlauf: bis 65 %, nie schmaler als bisher', () {
      expect(FluffyThemes.bubbleMaxWidth(800), narrow);
      expect(FluffyThemes.bubbleMaxWidth(1400), closeTo(910, 0.001));
      expect(FluffyThemes.bubbleMaxWidth(2000), closeTo(1300, 0.001));
    });
  });
}
