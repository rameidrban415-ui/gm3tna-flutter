import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/camera.dart';

void main() {
  group('RoomCamera remote closure', () {
    test('keeps a closed-camera notice in the viewer frame', () {
      final sent = <(String, Map<String, dynamic>)>[];
      final camera = RoomCamera(
        onSend: (type, payload) => sent.add((type, payload)),
      );

      camera.requestWatch('peer-1');
      camera.onRemoteClosed('peer-1', 'تم غلق الكامرة — سيف');

      expect(camera.remoteStreams.containsKey('peer-1'), isFalse);
      expect(camera.remoteClosed['peer-1'], 'تم غلق الكامرة — سيف');
      expect(camera.visibleRemoteDevices, contains('peer-1'));
      expect(sent.single.$1, 'camera.watch');
    });

    test('ignores closure notices for cameras that were not watched', () {
      final camera = RoomCamera(onSend: (_, _) {});

      camera.onRemoteClosed('someone-else', 'تم غلق الكامرة');

      expect(camera.remoteClosed, isEmpty);
      expect(camera.visibleRemoteDevices, isEmpty);
    });

    test('approval arriving after closure cannot reopen the viewer', () async {
      final sent = <String>[];
      final camera = RoomCamera(onSend: (type, _) => sent.add(type));
      camera.requestWatch('peer-1');
      camera.onRemoteClosed('peer-1', 'تم غلق الكامرة');
      await camera.onApproved('peer-1');
      expect(camera.remoteClosed['peer-1'], 'تم غلق الكامرة');
      expect(sent, ['camera.watch']);
    });

    test('a new watch request clears the previous closed notice', () {
      final camera = RoomCamera(onSend: (_, _) {});
      camera.requestWatch('peer-1');
      camera.onRemoteClosed('peer-1', 'تم غلق الكامرة');

      camera.requestWatch('peer-1');

      expect(camera.remoteClosed, isEmpty);
      expect(camera.visibleRemoteDevices, isEmpty);
    });

    test('viewer must ask for permission again after unwatching', () async {
      final sent = <(String, Map<String, dynamic>)>[];
      final camera = RoomCamera(
        onSend: (type, payload) => sent.add((type, payload)),
      );

      camera.approve('peer-1');
      await camera.onViewerLeft('peer-1');
      final previousSendCount = sent.length;
      camera.onWatchRequest('peer-1', 'Sami', 'room-1');

      expect(camera.pendingRequests.map((r) => r.deviceId), contains('peer-1'));
      expect(sent, hasLength(previousSendCount));
    });

    test('kick message is sent and shown to the viewer', () async {
      final sent = <(String, Map<String, dynamic>)>[];
      final ownerCamera = RoomCamera(
        onSend: (type, payload) => sent.add((type, payload)),
      );
      ownerCamera.approve('peer-1');
      await ownerCamera.kickViewer('peer-1');

      final denied = sent.last;
      expect(denied.$1, 'camera.deny');
      expect(denied.$2['reason'], 'kicked');
      expect(denied.$2['message'], 'تم الفصل.');

      final viewerCamera = RoomCamera(onSend: (_, _) {});
      await viewerCamera.onRemoteDenied(
        'camera-owner',
        reason: 'kicked',
        message: 'تم طردك من الكامرة',
      );
      // مثل المرجع: «تم الفصل.» حتى لو صاحب الكامرة نسخة قديمة.
      expect(viewerCamera.remoteClosed['camera-owner'], 'تم الفصل.');
    });

    test('ignoring a camera request resolves the viewer pending state', () {
      final sent = <(String, Map<String, dynamic>)>[];
      final camera = RoomCamera(
        onSend: (type, payload) => sent.add((type, payload)),
      );
      camera.onWatchRequest('peer-2', 'سيف', 'room-1');

      camera.dismiss('peer-2');

      expect(camera.pendingRequests, isEmpty);
      expect(sent.last.$1, 'camera.deny');
      expect(sent.last.$2['reason'], 'ignored');
      expect(sent.last.$2['message'], 'تم تجاهل طلب مشاهدة الكامرة');
    });
  });
}
