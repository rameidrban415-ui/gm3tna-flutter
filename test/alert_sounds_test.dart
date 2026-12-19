import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/alert_sounds.dart';

void main() {
  test('each alert uses the sound the user asked for', () {
    expect(RoohAlertSounds.asset(RoohAlert.join), 'assets/sounds/add.mp3');
    expect(RoohAlertSounds.asset(RoohAlert.leave), 'assets/sounds/leave.mp3');
    expect(RoohAlertSounds.asset(RoohAlert.micUp), 'assets/sounds/talk.mp3');
    expect(RoohAlertSounds.asset(RoohAlert.micDown), 'assets/sounds/bump.mp3');
    expect(
      RoohAlertSounds.asset(RoohAlert.mention),
      'assets/sounds/mention.mp3',
    );
    expect(
      RoohAlertSounds.asset(RoohAlert.privateMessage),
      'assets/sounds/im.mp3',
    );
  });

  test('every alert sound file ships with the app', () {
    for (final alert in RoohAlert.values) {
      final file = File(RoohAlertSounds.asset(alert));
      expect(file.existsSync(), isTrue, reason: file.path);
      expect(file.lengthSync(), greaterThan(500), reason: file.path);
    }
  });

  test('join/leave sounds use a fresh, default-on setting', () {
    // المفتاح القديم انحفظ «مطفي» عند أغلب الناس ويا أي حفظ للإعدادات.
    expect(RoohAlertSounds.entryExitPrefKey, isNot('ui.entryExit'));
    expect(RoohAlertSounds.entryExitPrefKey, startsWith('ui.'));
  });

  test('mic up/down sounds have their own default-on setting', () {
    // «لاغي الاشعارات الصوتية … او المايك ودتظهر» (6.59.16).
    expect(RoohAlertSounds.micPrefKey, 'ui.micSound');
    expect(RoohAlertSounds.micPrefKey, isNot(RoohAlertSounds.entryExitPrefKey));
  });
}
