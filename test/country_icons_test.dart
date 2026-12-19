import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/country_icons.dart';

/* v6.58.90 — «اختار ايقونة الدولة»: كل دول العالم إلها أيقونة مدوّرة بنفس
 * شكل الأصلية، تنختار من الاسم أو من الشبكة، وتنحفظ كإيموجي العلم. */
void main() {
  test('every catalog country has a round icon file', () {
    final codes = countryIconCatalog.map((icon) => icon.code).toList();
    expect(codes.toSet().length, codes.length);
    expect(codes.length, greaterThan(190));
    // الأصلية أول وبنفس ترتيب السيرفر.
    expect(codes.take(3), ['IQ', 'SA', 'AE']);
    for (final icon in countryIconCatalog) {
      expect(File(icon.asset).existsSync(), isTrue, reason: icon.code);
    }
    expect(countryIconAsset('IQ'), 'assets/room_icons/flag_IQ.png');
    expect(countryIconAsset('de'), 'assets/flags/DE.png');
    expect(countryIconAsset('X1'), isNull);
  });

  test('flag emoji and country code convert both ways', () {
    expect(countryFlagEmoji('DE'), '🇩🇪');
    expect(countryCodeFromFlagEmoji('🇩🇪'), 'DE');
    expect(countryCodeFromFlagEmoji('🌍'), '');
    expect(countryFlagEmoji('X1'), '');
    // دولة مضافة برمز مخصّص تاخذ أيقونتها من علمها.
    expect(countryIconAssetFor('X3', '🇺🇸'), 'assets/flags/US.png');
    expect(countryIconAssetFor('X3', '🌍'), isNull);
  });

  test('typing a country name picks its icon', () {
    expect(matchCountryIcon('ألمانيا')?.code, 'DE');
    expect(matchCountryIcon('المانيا')?.code, 'DE');
    expect(matchCountryIcon('امريكا')?.code, 'US');
    expect(matchCountryIcon('الولايات المتحدة')?.code, 'US');
    expect(matchCountryIcon('Germany')?.code, 'DE');
    expect(matchCountryIcon('السويد')?.code, 'SE');
    expect(matchCountryIcon('سويد')?.code, 'SE');
    expect(matchCountryIcon('بلد ما موجود'), isNull);
    expect(searchCountryIcons('كوريا').map((icon) => icon.code), containsAll(['KR', 'KP']));
  });
}
