import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/support_ban_policy.dart';

void main() {
  test('only support or app-owner can be offered server ban', () {
    expect(
      canOfferServerBanAction(
        actorRank: 8,
        actorDeviceId: 'support-device',
        targetDeviceId: 'member-device',
      ),
      isTrue,
    );
    expect(
      canOfferServerBanAction(
        actorRank: 9,
        actorDeviceId: 'owner-device',
        targetDeviceId: 'member-device',
      ),
      isTrue,
    );
    for (final rank in [1, 2, 3, 4, 5, 6, 7]) {
      expect(
        canOfferServerBanAction(
          actorRank: rank,
          actorDeviceId: 'room-device',
          targetDeviceId: 'member-device',
        ),
        isFalse,
      );
    }
  });

  test('server-ban menu hides for self and missing target device', () {
    expect(
      canOfferServerBanAction(
        actorRank: 8,
        actorDeviceId: 'same-device',
        targetDeviceId: 'same-device',
      ),
      isFalse,
    );
    expect(
      canOfferServerBanAction(
        actorRank: 8,
        actorDeviceId: 'support-device',
        targetDeviceId: '  ',
      ),
      isFalse,
    );
  });
}
