import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_settings_ui_metrics.dart';

void main() {
  test('room settings section labels are larger than field labels', () {
    expect(roomSettingsSectionTitleFontSize, 16);
    expect(roomSettingsLabelFontSize, 15);
    expect(
      roomSettingsSectionTitleFontSize,
      greaterThan(roomSettingsLabelFontSize),
    );
  });

  test('settings rows, fields, and save controls have safe touch heights', () {
    expect(roomSettingsOptionRowHeight, 30);
    expect(roomSettingsInputHeight, 42);
    expect(roomSettingsSaveBarHeight, 52);
    expect(roomSettingsSaveButtonHeight, 36);
    expect(roomSettingsInputHeight, greaterThan(roomSettingsOptionRowHeight));
    expect(
      roomSettingsSaveBarHeight,
      greaterThan(roomSettingsSaveButtonHeight),
    );
  });

  test('settings navigation icons are centered and larger', () {
    expect(roomSettingsTabBarHeight, 46);
    expect(roomSettingsTabIconSize, 34);
    expect(roomSettingsTabItemWidth, greaterThan(roomSettingsTabIconSize));
  });

  test('account permission icons align below the account name', () {
    expect(roomSettingsAccountRowHeight, 54);
    expect(roomSettingsAccountPermissionRowHeight, 21);
    expect(roomSettingsAccountPermissionIndent, 0);
    expect(roomSettingsAccountPermissionIconSize, 18);
    expect(
      roomSettingsAccountRankIconSize,
      greaterThan(roomSettingsAccountPermissionIconSize),
    );
  });
}
