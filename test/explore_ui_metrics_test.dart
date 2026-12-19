import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/explore_ui_metrics.dart';

void main() {
  test('country and room primary names use the same readable size', () {
    expect(exploreListTitleFontSize, 18);
  });

  test('room rows use tighter spacing while keeping room controls clear', () {
    expect(exploreCountryRowMinHeight, 52);
    expect(exploreRoomRowMinHeight, 42);
    expect(exploreRoomRowVerticalPadding, 2);
    expect(exploreRoomDividerThickness, 0.7);
  });

  test('room icon, name, member count, and favorite are easier to see', () {
    expect(exploreRoomIconSize, 32);
    expect(exploreRoomIconSize, greaterThan(24));
    expect(exploreRoomNameFontSize, 18.5);
    expect(exploreRoomNameFontSize, greaterThan(exploreListTitleFontSize));
    expect(exploreFavoriteIconSize, 23);
    // رقم الغرفة مثل لقانا (قياس نفس التلفون): أصغر وبعمود أضيق.
    expect(exploreRoomCountFontSize, 14.6);
    expect(exploreRoomCountWidth, 26);
    expect(exploreFavoriteBoxWidth, greaterThan(exploreFavoriteIconSize));
  });

  test('bottom tabs are a little larger and more options use smaller text', () {
    expect(exploreBottomNavIconSize, 30);
    expect(exploreMoreOptionFontSize, 18);
    expect(exploreMoreOptionHeight, 71);
  });

  test('secondary list stats stay subordinate and row separators visible', () {
    // الرقم والكلمة نفس الحجم واللون مثل لقانا.
    expect(exploreStatValueFontSize, 14.7);
    expect(exploreStatLabelFontSize, exploreStatValueFontSize);
    expect(exploreStatLabelFontSize, lessThan(exploreListTitleFontSize));
    expect(exploreStatColorArgb, 0xFF878787);
    expect(exploreCountryRowHeight, 56);
    expect(exploreListDividerArgb, 0xFFCCCCCC);
  });

  test('featured rooms require an explicit support-set marker', () {
    expect(isFeaturedRoom({'featured': true}), isTrue);
    expect(isFeaturedRoom({'featured': false}), isFalse);
    expect(isFeaturedRoom({'isDefault': true}), isFalse);
    expect(isFeaturedRoomsCategory({'code': 'featured'}), isTrue);
    expect(isFeaturedRoomsCategory({'code': 'IQ'}), isFalse);
  });

  test('featured rooms appear in featured and own-country categories', () {
    final rooms = <Map<String, dynamic>>[
      {'id': 'regular-1', 'country': 'IQ', 'featured': false},
      {'id': 'featured-1', 'country': 'IQ', 'featured': true},
      {'id': 'foreign-featured', 'country': 'US', 'featured': true},
      {'id': 'legacy-room', 'country': 'IQ'},
    ];

    expect(
      roomsForExploreCategory(rooms, {'code': 'featured'}).map((r) => r['id']),
      ['featured-1', 'foreign-featured'],
    );
    expect(roomsForExploreCategory(rooms, {'code': 'iq'}).map((r) => r['id']), [
      'regular-1',
      'featured-1',
      'legacy-room',
    ]);
  });
}
