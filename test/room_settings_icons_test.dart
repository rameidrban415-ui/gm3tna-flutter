import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all existing room-settings icons are bundled', () async {
    const icons = <String>[
      'rm0.png',
      'rm0s.png',
      'rm1.png',
      'rm1s.png',
      'rm2.png',
      'rm2s.png',
      'rm3.png',
      'rm3s.png',
      'rm4.png',
      'rm4s.png',
      'rm5.png',
      'rm5s.png',
      'back.png',
      'locked.png',
      'logs.png',
      'logsx.png',
      'manageusers.png',
      'manageusersx.png',
      'reports.png',
      'reportsx.png',
      'ban.png',
      'banx.png',
      'kick.png',
      'kickx.png',
      'broadcast.png',
      'broadcastx.png',
      'member.png',
      'memberx.png',
      'master.png',
      'cleartext.png',
      'cleartextx.png',
      'loc.png',
      'lin.png',
      'lout.png',
      'li.png',
      'lives in.png',
    ];

    for (final icon in icons) {
      final data = await rootBundle.load('assets/settings_icons/$icon');
      expect(data.lengthInBytes, greaterThan(8), reason: icon);
    }
  });

  test(
    'Lgana reference icons are bundled with original pixel dimensions',
    () async {
      const dimensions = <String, (int, int)>{
        'admin.png': (24, 24),
        'back.png': (64, 64),
        'ban.png': (24, 24),
        'banx.png': (24, 24),
        'locked.png': (24, 24),
        'logs.png': (24, 24),
        'logsx.png': (24, 24),
        'manageusers.png': (24, 24),
        'manageusersx.png': (24, 24),
        'master.png': (24, 24),
        'member.png': (24, 24),
        'memberx.png': (24, 24),
        'mic.png': (40, 40),
        'micmute.png': (64, 64),
        'reports.png': (24, 24),
        'reportsx.png': (24, 24),
        'room.png': (64, 64),
        'room1.png': (64, 64),
        'roomsc.png': (40, 40),
        'sroomsc.png': (40, 40),
        'settings.png': (24, 24),
        'settingsx.png': (24, 24),
        'superadmin.png': (24, 24),
        'unban.png': (24, 24),
        'unbanx.png': (24, 24),
        'unlocked.png': (24, 24),
        'userc.png': (40, 40),
        'suserc.png': (40, 40),
        'users.png': (64, 64),
        'xmic.png': (40, 40),
        'save.png': (48, 48),
        'btnadd.png': (68, 68),
        'btnaddx.png': (68, 68),
        'lin.png': (32, 32),
        'lout.png': (32, 32),
        'checked.png': (52, 52),
        'unchecked.png': (52, 52),
        'loc.png': (32, 32),
      };

      for (final entry in dimensions.entries) {
        final data = await rootBundle.load(
          'assets/settings_icons/${entry.key}',
        );
        expect(data.lengthInBytes, greaterThan(24), reason: entry.key);
        final header = ByteData.sublistView(data);
        expect(
          header.getUint32(16, Endian.big),
          entry.value.$1,
          reason: '${entry.key} width',
        );
        expect(
          header.getUint32(20, Endian.big),
          entry.value.$2,
          reason: '${entry.key} height',
        );
      }
    },
  );
}
