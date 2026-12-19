import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/member_camera_action.dart';

void main() {
  group('member camera watch action', () {
    test('is offered for another member with an active camera', () {
      expect(
        canOfferCameraWatch(
          cameraOn: true,
          isSelf: false,
          deviceId: 'camera-peer-1',
        ),
        isTrue,
      );
    });

    test('is not offered when the camera is closed', () {
      expect(
        canOfferCameraWatch(
          cameraOn: false,
          isSelf: false,
          deviceId: 'camera-peer-1',
        ),
        isFalse,
      );
    });

    test('is not offered for my own camera', () {
      expect(
        canOfferCameraWatch(
          cameraOn: true,
          isSelf: true,
          deviceId: 'my-device',
        ),
        isFalse,
      );
    });

    test('is not offered without a target device id', () {
      expect(
        canOfferCameraWatch(cameraOn: true, isSelf: false, deviceId: '  '),
        isFalse,
      );
    });
  });
}
