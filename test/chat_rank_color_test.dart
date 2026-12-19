import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/main.dart'
    show
        chatMemberForSender,
        memberIsCurrentlyOnMic,
        rankColorFor,
        rankGlowShadows,
        rankNameFor,
        roomWelcomeForViewer;
import 'package:rooh_voice/voice_client.dart';

void main() {
  test('chat sender is matched by server member id, not device id', () {
    final admin = Member(
      id: 'server-session-42',
      name: 'ادمن',
      muted: false,
      speaking: true,
      role: 2,
      deviceId: 'android-device-42',
    );

    expect(chatMemberForSender([admin], 'server-session-42')?.role, 2);
    expect(chatMemberForSender([admin], 'android-device-42'), isNull);
    // ألوان صور المرجع (بالبكسل).
    expect(rankColorFor(2), const Color(0xFF1408B4));
    expect(rankColorFor(0), const Color(0xFF000000));
    expect(rankColorFor(1), const Color(0xFF92499E));
    expect(rankColorFor(6), const Color(0xFFD20000));
    expect(rankColorFor(7), const Color(0xFFFF9A00), reason: 'ROOT orange');
    expect(rankColorFor(9), const Color(0xFFFF7A00));
    expect(rankGlowShadows(9), isNotEmpty);
    expect(rankGlowShadows(8), isNotEmpty);
    expect(rankGlowShadows(7), isEmpty);
    expect(rankNameFor(1), 'ممبر');
    expect(rankNameFor(0), 'زائر');
  });

  test('open room keeps mic badge visible during silence', () {
    bool active({required bool speaking, bool muted = false}) =>
        memberIsCurrentlyOnMic(
          mode: 'open',
          deviceId: 'peer-device',
          muted: muted,
          stopped: false,
          speaking: speaking,
          holderId: '',
          sharedIds: const [],
        );

    expect(active(speaking: false), isTrue);
    expect(active(speaking: false, muted: true), isFalse);
    expect(active(speaking: true), isTrue);
    expect(active(speaking: true, muted: true), isFalse);
  });

  test('welcome %NAME% shows the viewer\'s own name', () {
    expect(
      roomWelcomeForViewer('|♫♥(  %NAME%  )♥♫|♡⚜•أهـلًا بيـك', 'سيف'),
      '|♫♥(  سيف  )♥♫|♡⚜•أهـلًا بيـك',
    );
    expect(roomWelcomeForViewer('هلا %name% و %Name%', 'Ali'), 'هلا Ali و Ali');
    expect(roomWelcomeForViewer('بلا اسم', 'Ali'), 'بلا اسم');
  });
}
