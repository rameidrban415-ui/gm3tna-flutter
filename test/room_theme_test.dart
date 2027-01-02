import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_theme.dart';

void main() {
  group('RoomTheme', () {
    test('uses the reference room colors when no settings are saved', () {
      final theme = RoomTheme.fromSettings(const <String, dynamic>{}, forDesktop: false);

      expect(theme.isRoomActive, isFalse);
      expect(theme.barColor.toARGB32(), defaultRoomBarColor.toARGB32());
      expect(theme.chatColor.toARGB32(), defaultRoomChatColor.toARGB32());
      expect(
        theme.highlightColor.toARGB32(),
        defaultRoomHighlightColor.toARGB32(),
      );
    });

    test('loads opaque room colors from the shared room settings', () {
      final theme = RoomTheme.fromSettings(<String, dynamic>{
        'roomColors': <String, int>{
          'bar': 0xFFC04BA6,
          'chat': 0xFFF2F9FF,
          'highlight': 0xFFDFF5E9,
        },
      }, forDesktop: false);

      expect(theme.barColor.toARGB32(), 0xFFC04BA6);
      // خلفية المحادثة بيضة دايماً مثل المرجع.
      expect(theme.chatColor.toARGB32(), defaultRoomChatColor.toARGB32());
      expect(theme.highlightColor.toARGB32(), 0xFFDFF5E9);
    });

    test('private inbox and messages inherit colors from the room theme', () {
      const theme = RoomTheme(
        barColor: Color(0xFFDA58B7),
        chatColor: Colors.white,
        highlightColor: Color(0xFFDFF5E9),
      );

      expect(theme.privateBackgroundColor, isNot(Colors.white));
      expect(theme.privateBackgroundColor.computeLuminance(), lessThan(0.95));
      expect(theme.outgoingDmColor, isNot(Colors.white));
      expect(theme.incomingDmColor, isNot(Colors.white));
    });

    test('system navigation follows app color outside and a lighter room color inside', () {
      const dark = RoomTheme(barColor: Color(0xFF101020), isRoomActive: true);
      const outside = RoomTheme(barColor: Colors.white);
      final lighterRoomColor = Color.alphaBlend(
        Colors.white.withValues(alpha: 0.12),
        dark.barColor,
      );

      expect(dark.notificationSurfaceColor, lighterRoomColor);
      expect(dark.systemNavigationSurfaceColor, lighterRoomColor);
      expect(dark.notificationSurfaceColor, dark.systemNavigationSurfaceColor);
      expect(
        dark.notificationSurfaceColor.computeLuminance(),
        greaterThan(dark.barColor.computeLuminance()),
      );
      expect(
        dark.systemOverlayStyle.systemNavigationBarColor,
        lighterRoomColor,
      );
      expect(
        outside.systemOverlayStyle.systemNavigationBarColor,
        defaultProgramColor,
      );
      expect(outside.notificationSurfaceColor, defaultProgramColor);
      expect(dark.systemOverlayStyle.statusBarIconBrightness, Brightness.light);
      expect(
        outside.systemOverlayStyle.systemNavigationBarIconBrightness,
        Brightness.dark,
      );
      expect(
        dark.systemOverlayStyle.systemNavigationBarContrastEnforced,
        false,
      );
      expect(outside.barTextColor, isNot(Colors.white));
    });

    test('falls back for invalid or transparent values', () {
      final theme = RoomTheme.fromSettings(<String, dynamic>{
        'roomColors': <String, dynamic>{
          'bar': 0x00C04BA6,
          'chat': 'not-a-color',
          'highlight': 0xFFFFE7D5,
        },
      }, forDesktop: false);

      expect(theme.barColor.toARGB32(), defaultRoomBarColor.toARGB32());
      expect(theme.chatColor.toARGB32(), defaultRoomChatColor.toARGB32());
      expect(theme.highlightColor.toARGB32(), 0xFFFFE7D5);
    });

    test('serializes all shared color roles as opaque integers', () {
      const theme = RoomTheme(
        barColor: Color(0xFF2699B2),
        chatColor: Color(0xFFFFF5FB),
        highlightColor: Color(0xFFDAF3FF),
      );

      expect(theme.toSettingsMap(), <String, int>{
        'bar': 0xFF2699B2,
        'chat': 0xFFFFF5FB,
        'highlight': 0xFFDAF3FF,
      });
    });
  });

  test('outside notifications and navigation keep the original app color', () {
    const theme = RoomTheme();

    expect(theme.interfaceColor, defaultProgramColor);
    expect(theme.notificationSurfaceColor, defaultProgramColor);
    expect(theme.notificationTextColor, theme.actionTextColor);
    expect(theme.systemNavigationSurfaceColor, defaultProgramColor);
    expect(theme.controlSurfaceColor, defaultProgramColor);
    expect(theme.lightActionSurfaceColor, defaultProgramColor);
    expect(theme.actionTextColor, Colors.white);
    expect(theme.roomMenuSurfaceColor, isNot(defaultProgramColor));
    expect(
      theme.roomMenuSurfaceColor,
      Color.alphaBlend(theme.barColor.withValues(alpha: 0.15), Colors.white),
    );
  });

  test('room notifications and system navigation use the same lightly lifted room color', () {
    const theme = RoomTheme(
      barColor: Color(0xFF171717),
      chatColor: Color(0xFFF2F9FF),
      isRoomActive: true,
    );

    expect(theme.interfaceColor, theme.barColor);
    expect(
      theme.notificationSurfaceColor,
      Color.alphaBlend(Colors.white.withValues(alpha: 0.12), theme.barColor),
    );
    expect(theme.systemNavigationSurfaceColor, theme.notificationSurfaceColor);
    expect(theme.controlSurfaceColor, theme.barColor);
    expect(theme.lightActionSurfaceColor, theme.barColor);
    expect(theme.actionTextColor, Colors.white);
    expect(theme.notificationTextColor, Colors.white);
    expect(theme.roomMenuSurfaceColor, isNot(theme.barColor));
    expect(
      theme.roomMenuSurfaceColor,
      Color.alphaBlend(theme.barColor.withValues(alpha: 0.15), Colors.white),
    );
    expect(theme.roomSurfaceColor.computeLuminance(), greaterThan(0.8));
  });

  test('removed-dialog text contrasts with its actual background surface', () {
    const theme = RoomTheme();

    expect(theme.textColorOnSurface(Colors.white), const Color(0xFF171717));
    expect(theme.textColorOnSurface(Colors.black), Colors.white);
  });
}
