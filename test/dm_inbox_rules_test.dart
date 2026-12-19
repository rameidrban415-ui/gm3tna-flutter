import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/dm_inbox_rules.dart';

void main() {
  group('shouldShowDmInboxEntry', () {
    test('shows a deleted conversation again when a new message is unread', () {
      expect(
        shouldShowDmInboxEntry(
          deviceId: 'peer',
          selfDeviceId: 'self',
          deleted: {'peer'},
          unread: 1,
        ),
        isTrue,
      );
    });

    test(
      'keeps a deleted conversation hidden after it has no unread messages',
      () {
        expect(
          shouldShowDmInboxEntry(
            deviceId: 'peer',
            selfDeviceId: 'self',
            deleted: {'peer'},
            unread: 0,
          ),
          isFalse,
        );
      },
    );

    test('never shows a conversation with the local device', () {
      expect(
        shouldShowDmInboxEntry(
          deviceId: 'self',
          selfDeviceId: 'self',
          deleted: {},
          unread: 2,
        ),
        isFalse,
      );
    });
  });
}
