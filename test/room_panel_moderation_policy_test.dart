import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_panel_moderation_policy.dart';

void main() {
  test('room panel can moderate guests and room members', () {
    expect(
      canPanelModerateRoomMember(rank: 0, deviceId: 'guest-device'),
      isTrue,
    );
    expect(
      canPanelModerateRoomMember(rank: 1, deviceId: 'member-device'),
      isTrue,
    );
  });

  test('room panel cannot moderate owner/support ranks or missing devices', () {
    for (final rank in [6, 7, 8, 9]) {
      expect(
        canPanelModerateRoomMember(rank: rank, deviceId: 'protected-device'),
        isFalse,
      );
    }
    expect(canPanelModerateRoomMember(rank: 0, deviceId: '  '), isFalse);
  });
}
