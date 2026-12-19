import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/member_drawer_gesture.dart';

void main() {
  group('member drawer finger drag', () {
    test('tracks horizontal movement and clamps to drawer bounds', () {
      expect(
        memberDrawerLeftForDrag(
          startingLeft: -300,
          deltaX: 110,
          drawerWidth: 300,
        ),
        -190,
      );
      expect(
        memberDrawerLeftForDrag(
          startingLeft: -300,
          deltaX: 500,
          drawerWidth: 300,
        ),
        0,
      );
      expect(
        memberDrawerLeftForDrag(
          startingLeft: 0,
          deltaX: -500,
          drawerWidth: 300,
        ),
        -300,
      );
    });

    test('settles by half-reveal distance when there is no fling', () {
      expect(
        shouldKeepMemberDrawerOpen(
          currentLeft: -140,
          drawerWidth: 300,
          velocityX: 0,
        ),
        isTrue,
      );
      expect(
        shouldKeepMemberDrawerOpen(
          currentLeft: -160,
          drawerWidth: 300,
          velocityX: 0,
        ),
        isFalse,
      );
    });

    test('a quick swipe settles in its direction', () {
      expect(
        shouldKeepMemberDrawerOpen(
          currentLeft: -280,
          drawerWidth: 300,
          velocityX: 300,
        ),
        isTrue,
      );
      expect(
        shouldKeepMemberDrawerOpen(
          currentLeft: -10,
          drawerWidth: 300,
          velocityX: -300,
        ),
        isFalse,
      );
    });
  });
}
