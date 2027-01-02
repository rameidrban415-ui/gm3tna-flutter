import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/windows_direct_audio.dart';

void main() {
  test('no start until the server allows the mic and capture is ready', () {
    final turn = WindowsDirectAudioTurn();
    expect(turn.update(allowed: false, ready: true, busy: false), isNull);
    expect(turn.update(allowed: true, ready: false, busy: false), isNull);
    final generation = turn.update(allowed: true, ready: true, busy: false)!;
    expect(turn.isCurrent(generation), isTrue);
    expect(turn.update(allowed: true, ready: true, busy: false), isNull);
  });

  test('mic down, revoke, or disconnect invalidate a pending start', () {
    final turn = WindowsDirectAudioTurn();
    final original = turn.update(allowed: true, ready: true, busy: false)!;
    expect(turn.update(allowed: false, ready: true, busy: true), isNull);
    expect(turn.isCurrent(original), isFalse);
    expect(turn.update(allowed: true, ready: true, busy: true), isNull);
    final next = turn.update(allowed: true, ready: true, busy: false)!;
    expect(next, isNot(original));
    expect(turn.isCurrent(next), isTrue);
    expect(turn.isCurrent(original), isFalse);
  });

  test('repeated roster updates do not retry a failed device in the same turn', () {
    final turn = WindowsDirectAudioTurn();
    final attempt = turn.update(allowed: true, ready: true, busy: false);
    expect(attempt, isNotNull);
    for (var i = 0; i < 30; i++) {
      expect(turn.update(allowed: true, ready: true, busy: false), isNull);
    }
    turn.update(allowed: false, ready: true, busy: false);
    expect(turn.update(allowed: true, ready: true, busy: false), isNotNull);
  });
}
