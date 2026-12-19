import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/camera.dart';

void main() {
  group('RoomCamera ICE configuration', () {
    test('uses TURN credentials supplied by the room server', () {
      final camera = RoomCamera(
        onSend: (_, _) {},
        iceServersProvider: () => [
          {
            'urls': ['turn:turn.example.test:3478?transport=tcp'],
            'username': 'temporary-user',
            'credential': 'temporary-credential',
          },
        ],
      );

      expect(camera.debugIceServers, hasLength(1));
      expect(camera.debugIceServers.single['username'], 'temporary-user');
      expect(
        camera.debugIceServers.single['urls'],
        contains('turn:turn.example.test:3478?transport=tcp'),
      );
    });

    test('falls back to public STUN when no server list is available', () {
      final camera = RoomCamera(
        onSend: (_, _) {},
        iceServersProvider: () => const [],
      );

      expect(camera.debugIceServers, isNotEmpty);
      expect(
        camera.debugIceServers.single['urls'],
        contains('stun:stun.l.google.com:19302'),
      );
    });
  });

  test('camera startup has lower-resolution and unconstrained fallbacks', () {
    expect(RoomCamera.captureProfiles, hasLength(greaterThan(2)));
    final resolutions = RoomCamera.captureProfiles
        .where((profile) => profile['video'] is Map)
        .map((profile) => (profile['video'] as Map)['width'])
        .toList();
    expect(resolutions, contains(640));
    expect(resolutions, contains(320));
    expect(RoomCamera.captureProfiles.last['video'], isTrue);
  });

  test('accepts streamless remote video tracks on stricter WebRTC stacks', () {
    expect(
      RoomCamera.shouldCreateFallbackRemoteStream(
        streamCount: 0,
        trackKind: 'video',
      ),
      isTrue,
    );
    expect(
      RoomCamera.shouldCreateFallbackRemoteStream(
        streamCount: 0,
        trackKind: 'audio',
      ),
      isFalse,
    );
    expect(
      RoomCamera.shouldCreateFallbackRemoteStream(
        streamCount: 1,
        trackKind: 'video',
      ),
      isFalse,
    );
  });
}
