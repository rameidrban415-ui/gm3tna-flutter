import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_ui_metrics.dart';

void main() {
  test('room toolbar icons use consistent reference-sized targets', () {
    expect(roomHeaderActionIconSize, 34);
    expect(roomComposerActionIconSize, 35);
    expect(roomMediaActionIconSize, 28);
    expect(roomComposerActionIconSize, lessThanOrEqualTo(35));
  });

  test('message composer controls and input are slightly taller', () {
    expect(roomComposerControlWidth, 42);
    expect(roomComposerControlHeight, 46);
    expect(roomComposerFieldHeight, 40);
    expect(roomComposerFieldRadius, 10);
    expect(roomComposerFieldBorderWidth, 1.2);
    expect(roomComposerControlHeight, greaterThan(roomComposerActionIconSize));
  });

  test('member status icons fit together without overlapping', () {
    expect(roomMemberStateIconSize, 24);
    expect(
      roomMemberStateIconSize * 2 + 2,
      lessThanOrEqualTo(roomMemberStateMultipleSlotWidth),
    );
  });

  test('general chat sender name and avatar are slightly larger', () {
    expect(roomChatAuthorNameFontSize, 17);
    expect(roomChatAuthorAvatarSize, 22);
    expect(roomChatTimestampFontSize, 12);
  });

  test('welcome and presence messages use plain text and chat separators', () {
    expect(roomWelcomeTextFontSize, 18);
    expect(roomSystemMessageFontSize, 16.5);
    expect(roomChatAccentRailWidth, 4);
    expect(roomChatDividerArgb, 0xFFD0D0D0);
  });

  test('mic status cards share one responsive size across room interfaces', () {
    expect(roomMicStatusCardMinWidth, 120);
    expect(roomMicStatusCardHeight, 42);
    expect(roomMicStatusCardHorizontalPadding, 8);
    expect(roomMicStatusCardLeadingWidth, 28);
    expect(roomMicStatusCardLeadingGap, 8);
    expect(roomMicStatusTitleFontSize, 15);
    expect(roomMicStatusSubtitleFontSize, 12);
  });

  test('member presence and mute marks are one step bigger', () {
    expect(roomMemberPresenceIconSize, greaterThan(17));
    expect(roomMemberMuteBadgeSize, greaterThan(13));
    expect(roomMemberPresenceIconSize, lessThanOrEqualTo(roomMemberPresenceBoxSize));
    expect(roomMemberMuteBadgeSize, lessThan(roomMemberPresenceIconSize));
  });
}
