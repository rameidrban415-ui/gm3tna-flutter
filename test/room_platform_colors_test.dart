import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_theme.dart';

void main() {
  test('Windows color save requires the server to return each changed value', () {
    const expected = {'bar': 0xFF27565B, 'frame': 0xFF234567};
    expect(windowsRoomColorsConfirmed({}, expected), isFalse);
    expect(windowsRoomColorsConfirmed({'windowsRoomColors': {'bar': 0xFF27565B}}, expected), isFalse);
    expect(windowsRoomColorsConfirmed({'windowsRoomColors': {
      'bar': 0xFF27565B, 'frame': 0xFF234568,
    }}, expected), isFalse);
    expect(windowsRoomColorsConfirmed({'windowsRoomColors': {
      ...expected, 'chat': 0xFFFFFFFF,
    }}, expected), isTrue);
    expect(windowsRoomColorsConfirmed({'windowsRoomColors': {}}, {}), isFalse);
  });
  test('Windows and Android colors are independent', () {
    final settings = <String, dynamic>{
      'roomColors': {'bar': 0xFFB23456, 'chat': 0xFFFFFFFF},
      'windowsRoomColors': {
        'frame': 0xFF454545, 'bar': 0xFFB4D9AA,
        'uiText': 0xFF222222, 'chat': 0xFFEEDDCC,
        'chatText': 0xFF332211, 'composer': 0xFF112233,
        'composerText': 0xFFAABBCC,
      },
    };
    final android = RoomTheme.fromSettings(settings, forDesktop: false);
    final windows = RoomTheme.fromSettings(settings, forDesktop: true);
    expect(android.barColor, const Color(0xFFB23456));
    expect(android.chatColor, const Color(0xFFFFFFFF));
    expect(windows.frameColor, const Color(0xFF454545));
    expect(windows.barColor, const Color(0xFFB4D9AA));
    expect(windows.barTextColor, const Color(0xFF222222));
    expect(windows.chatColor, const Color(0xFFEEDDCC));
    expect(windows.composerColor, const Color(0xFF112233));
    expect(windows.messageTextColor(0xFF111827), const Color(0xFF332211));
    expect(windows.inputTextColor(0xFF111827), const Color(0xFFAABBCC));
    expect(windows.messageTextColor(0xFFFF0000), const Color(0xFFFF0000));
    expect(android.messageTextColor(0xFF111827), const Color(0xFF111827));
    expect(windows.copyWith(isRoomActive: true).composerColor, windows.composerColor);
    expect(windows.copyWith(), windows);
  });

  test('Legacy settings keep Android color and branded Windows defaults', () {
    final settings = <String, dynamic>{'roomColors': {'bar': 0xFFCCAA22}};
    expect(RoomTheme.fromSettings(settings, forDesktop: false).barColor,
        const Color(0xFFCCAA22));
    expect(RoomTheme.fromSettings(settings, forDesktop: true).barColor,
        const Color(0xFF27565B));
    expect(windowsRoomColors({'windowsRoomColors': {'frame': 4}})['frame'],
        0xFF143E45);
  });
}
