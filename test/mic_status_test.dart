import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/mic_status.dart';

void main() {
  group('micStatusText', () {
    test('hides open mode when nobody has an active microphone', () {
      expect(
        micStatusText(
          mode: 'open',
          activeMicCount: 0,
          holderId: '',
          holderName: '',
          selfDeviceId: 'self',
          secondsLeft: 0,
        ),
        isEmpty,
      );
    });

    test('shows open time for one active holder, not shared', () {
      expect(
        micStatusText(
          mode: 'open',
          activeMicCount: 1,
          holderId: 'peer',
          holderName: 'زيد',
          selfDeviceId: 'self',
          secondsLeft: 0,
        ),
        '🎙️ زيد · وقت مفتوح',
      );
    });

    test('shows shared only when two people are active', () {
      expect(
        micStatusText(
          mode: 'open',
          activeMicCount: 2,
          holderId: 'peer',
          holderName: 'زيد',
          selfDeviceId: 'self',
          secondsLeft: 0,
        ),
        '🎙️ المايك مشترك',
      );
    });

    test('shows only shared label and next person in queue', () {
      expect(
        micStatusText(
          mode: 'timed',
          activeMicCount: 2,
          holderId: 'peer',
          holderName: 'زيد',
          selfDeviceId: 'self',
          secondsLeft: 65,
          activeNames: const ['زيد', 'حيدر'],
          queueNames: const ['سيف', 'علي'],
        ),
        '🎙️ المايك مشترك · الدور: سيف',
      );
    });

    test('shows the first queued member when nobody currently has the mic', () {
      expect(
        micStatusText(
          mode: 'timed',
          activeMicCount: 0,
          holderId: '',
          holderName: '',
          selfDeviceId: 'self',
          secondsLeft: 0,
          queueNames: const ['سيف'],
        ),
        '⏳ انتظار: سيف',
      );
    });

    test('shows one countdown for a single timed mic holder', () {
      expect(
        micStatusText(
          mode: 'timed',
          activeMicCount: 1,
          holderId: 'peer',
          holderName: 'زيد',
          selfDeviceId: 'self',
          secondsLeft: 65,
        ),
        '🎙️ زيد · 01:05',
      );
    });

    test('shows shared instead of countdown when two people are active', () {
      expect(
        micStatusText(
          mode: 'timed',
          activeMicCount: 2,
          holderId: 'peer',
          holderName: 'زيد',
          selfDeviceId: 'self',
          secondsLeft: 65,
        ),
        '🎙️ المايك مشترك',
      );
    });
  });

  group('memberHasActiveMic', () {
    test('does not show a mic for a quiet member in open mode', () {
      expect(
        memberHasActiveMic(
          mode: 'open',
          deviceId: 'quiet',
          muted: true,
          stopped: false,
          holderId: '',
          sharedIds: const [],
        ),
        isFalse,
      );
    });

    test('shows a mic only while an open-mode member is unmuted', () {
      expect(
        memberHasActiveMic(
          mode: 'open',
          deviceId: 'speaker',
          muted: false,
          stopped: false,
          holderId: '',
          sharedIds: const [],
        ),
        isTrue,
      );
    });

    test('timed mode shows the holder and shared speakers only', () {
      bool active(String id) => memberHasActiveMic(
        mode: 'timed',
        deviceId: id,
        muted: false,
        stopped: false,
        holderId: 'holder',
        sharedIds: const ['shared'],
      );
      expect(active('holder'), isTrue);
      expect(active('shared'), isTrue);
      expect(active('waiting'), isFalse);
    });

    test('muted or stopped members never show the mic badge', () {
      bool active({required bool muted, required bool stopped}) =>
          memberHasActiveMic(
            mode: 'timed',
            deviceId: 'holder',
            muted: muted,
            stopped: stopped,
            holderId: 'holder',
            sharedIds: const [],
          );
      expect(active(muted: true, stopped: false), isFalse);
      expect(active(muted: false, stopped: true), isFalse);
    });
  });

  group('micStatusDisplay', () {
    test('shows the active speaker name and countdown on separate lines', () {
      final display = micStatusDisplay(
        mode: 'timed',
        activeMicCount: 1,
        holderId: 'peer',
        holderName: 'زيد',
        selfDeviceId: 'self',
        secondsLeft: 65,
      );
      expect(display.title, 'زيد');
      expect(display.subtitle, '01:05');
    });

    test('shows open instead of a countdown when the mic has no timer', () {
      final display = micStatusDisplay(
        mode: 'open',
        activeMicCount: 1,
        holderId: 'self',
        holderName: 'قديم',
        selfDeviceId: 'self',
        secondsLeft: 0,
        activeNames: const ['حيدر'],
      );
      expect(display.title, 'حيدر');
      expect(display.subtitle, 'وقت مفتوح');
    });

    test('never lists speaker names when the mic is shared', () {
      final display = micStatusDisplay(
        mode: 'timed',
        activeMicCount: 2,
        holderId: 'peer',
        holderName: 'زيد',
        selfDeviceId: 'self',
        secondsLeft: 65,
        activeNames: const ['زيد', 'حيدر'],
      );
      expect(display.title, 'المايك مشترك');
      expect(display.subtitle, '01:05');
    });

    /* «لمن شخص بحده وصعد شخص وياه مشترك الوقت يصير مفتوح مو يضل يعد»:
     * السيرفر (بناء 65859) يوقف العدّاد وهو مشترك ويرسل unlimited. */
    test('shared mic shows open time instead of a countdown', () {
      final display = micStatusDisplay(
        mode: 'timed',
        activeMicCount: 2,
        holderId: 'peer',
        holderName: 'زيد',
        selfDeviceId: 'self',
        secondsLeft: 0,
        activeNames: const ['زيد', 'حيدر'],
        unlimited: true,
      );
      expect(display.title, 'المايك مشترك');
      expect(display.subtitle, 'وقت مفتوح');
    });

    test('does not show open when open mode has no active speaker', () {
      final display = micStatusDisplay(
        mode: 'open',
        activeMicCount: 0,
        holderId: '',
        holderName: '',
        selfDeviceId: 'self',
        secondsLeft: 0,
      );
      expect(display.title, 'Mic Free');
      expect(display.subtitle, isEmpty);
    });

    test('shows the next queued name only when nobody has the timed mic', () {
      final display = micStatusDisplay(
        mode: 'timed',
        activeMicCount: 0,
        holderId: '',
        holderName: '',
        selfDeviceId: 'self',
        secondsLeft: 0,
        queueNames: const ['سيف'],
      );
      expect(display.title, 'بانتظار المايك');
      expect(display.subtitle, 'سيف');
    });
  });

  group('timed shared-mic permission', () {
    test('a newly shared member is allowed to auto-start their microphone', () {
      expect(
        shouldAutoStartTimedMic(
          selfDeviceId: 'shared',
          holderId: 'holder',
          sharedIds: const ['shared'],
          wasAllowed: false,
          micOn: false,
          stopped: false,
        ),
        isTrue,
      );
      expect(
        shouldForceOffTimedMic(
          selfDeviceId: 'shared',
          holderId: 'holder',
          sharedIds: const ['shared'],
          micOn: true,
        ),
        isFalse,
      );
    });

    test('an expired share forces off local capture without permission', () {
      expect(
        shouldForceOffTimedMic(
          selfDeviceId: 'former-shared',
          holderId: 'holder',
          sharedIds: const [],
          micOn: true,
        ),
        isTrue,
      );
    });

    test('does not restart a mic already shared or manually stopped', () {
      bool autoStart({required bool wasAllowed, required bool stopped}) =>
          shouldAutoStartTimedMic(
            selfDeviceId: 'shared',
            holderId: 'holder',
            sharedIds: const ['shared'],
            wasAllowed: wasAllowed,
            micOn: false,
            stopped: stopped,
          );
      expect(autoStart(wasAllowed: true, stopped: false), isFalse);
      expect(autoStart(wasAllowed: false, stopped: true), isFalse);
    });
  });
}
