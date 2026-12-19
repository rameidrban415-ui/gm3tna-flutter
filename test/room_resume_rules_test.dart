import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/room_resume_rules.dart';

void main() {
  group('shouldResumeSavedRoom', () {
    test('resumes a valid saved room when the previous session was active', () {
      expect(
        shouldResumeSavedRoom(
          wasInRoom: true,
          roomId: 'room-123',
          displayName: 'سارة',
        ),
        isTrue,
      );
    });

    test('does not resume after the user explicitly left the room', () {
      expect(
        shouldResumeSavedRoom(
          wasInRoom: false,
          roomId: 'room-123',
          displayName: 'سارة',
        ),
        isFalse,
      );
    });

    test('does not resume without a saved room or a valid name', () {
      expect(
        shouldResumeSavedRoom(
          wasInRoom: true,
          roomId: ' ',
          displayName: 'سارة',
        ),
        isFalse,
      );
      expect(
        shouldResumeSavedRoom(
          wasInRoom: true,
          roomId: 'room-123',
          displayName: 'أ',
        ),
        isFalse,
      );
    });
  });
}
