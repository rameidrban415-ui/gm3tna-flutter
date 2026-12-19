import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/camera_view.dart';

void main() {
  group('camera strip entries', () {
    test('includes remote cameras, local viewers, and pending requests', () {
      final entries = buildCameraStripEntries(
        remoteDevices: const ['remote-1'],
        localViewers: const ['viewer-1'],
        pendingDevices: const ['pending-1'],
      );

      expect(
        entries
            .map(
              (entry) =>
                  '${entry.deviceId}:${entry.isRemoteCamera}:${entry.isPendingRequest}',
            )
            .toList(),
        const [
          'remote-1:true:false',
          'viewer-1:false:false',
          'pending-1:false:true',
        ],
      );
    });

    test('deduplicates devices within each side and skips empty ids', () {
      final entries = buildCameraStripEntries(
        remoteDevices: const ['', 'remote-1', 'remote-1'],
        localViewers: const ['viewer-1', 'viewer-1'],
        pendingDevices: const ['', 'pending-1', 'pending-1'],
      );

      expect(entries, hasLength(3));
      expect(entries.first.deviceId, 'remote-1');
      expect(entries[1].deviceId, 'viewer-1');
      expect(entries.last.deviceId, 'pending-1');
      expect(entries.last.isPendingRequest, isTrue);
    });
  });
}
