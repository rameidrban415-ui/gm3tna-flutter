import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_menu_motion.dart';

void main() {
  test('room menu opens and closes with short smooth transitions', () {
    expect(roomMenuAnimationStyle.duration, const Duration(milliseconds: 95));
    expect(
      roomMenuAnimationStyle.reverseDuration,
      const Duration(milliseconds: 75),
    );
    expect(roomMenuAnimationStyle.curve, isNotNull);
    expect(roomMenuAnimationStyle.reverseCurve, isNotNull);
  });
}
