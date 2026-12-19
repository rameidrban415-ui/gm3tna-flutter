import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/music_recovery.dart';

void main() {
  group('MusicRecoveryGate', () {
    test('allows only one recovery attempt until playback resumes', () {
      final gate = MusicRecoveryGate();

      expect(gate.acquire(), isTrue);
      expect(gate.isHeld, isTrue);
      expect(gate.acquire(), isFalse);

      // The player-state stream releases the gate as soon as playback starts.
      gate.release();
      expect(gate.isHeld, isFalse);
      expect(gate.acquire(), isTrue);
    });
  });

  group('musicRecoveryPosition', () {
    test('seeks to the shared clock when local playback ended early', () {
      expect(
        musicRecoveryPosition(
          startedAtMillis: 10_000,
          nowMillis: 40_000,
          total: const Duration(minutes: 2),
        ),
        const Duration(seconds: 30),
      );
    });

    test('clamps a future start time to the beginning of the track', () {
      expect(
        musicRecoveryPosition(
          startedAtMillis: 50_000,
          nowMillis: 49_000,
          total: const Duration(seconds: 60),
        ),
        Duration.zero,
      );
    });

    test('treats the track as naturally complete within the end tolerance', () {
      expect(
        musicRecoveryPosition(
          startedAtMillis: 10_000,
          nowMillis: 69_500,
          total: const Duration(minutes: 1),
        ),
        isNull,
      );
    });

    test('does not guess a position when duration is unavailable', () {
      expect(
        musicRecoveryPosition(
          startedAtMillis: 10_000,
          nowMillis: 20_000,
          total: Duration.zero,
        ),
        isNull,
      );
    });
  });
}
