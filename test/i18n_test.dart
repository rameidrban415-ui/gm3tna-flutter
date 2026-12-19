import 'package:material_ui/material_ui.dart' as m;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/i18n.dart';
import 'package:rooh_voice/i18n_en.dart';
import 'package:rooh_voice/rooh_text.dart';

void main() {
  tearDown(() => roohLanguage.value = kRoohLangArabic);

  test('arabic mode leaves every text as written', () {
    roohLanguage.value = kRoohLangArabic;
    expect(tr('الاعدادات'), 'الاعدادات');
    expect(tr('علي دخل الغرفة'), 'علي دخل الغرفة');
  });

  test('english mode translates exact UI strings', () {
    roohLanguage.value = kRoohLangEnglish;
    expect(tr('الاعدادات'), 'Settings');
    expect(tr('حفظ'), 'Save');
    expect(tr('  حفظ  '), '  Save  ');
  });

  test('english mode fills names into templates', () {
    roohLanguage.value = kRoohLangEnglish;
    expect(tr('علي دخل الغرفة'), 'علي joined the room');
    expect(
      tr('هل تريد حذف المحادثة مع «Ali» ؟'),
      'Do you want to delete the conversation with "Ali"?',
    );
    expect(tr('الغرفة: R1 · لوحة 5'), 'Room: R1 · Panel 5');
  });

  test('unknown text (people\'s own words) stays as written', () {
    roohLanguage.value = kRoohLangEnglish;
    expect(tr('شلونكم يا جماعة'), 'شلونكم يا جماعة');
    expect(tr('hello'), 'hello');
  });

  test('every template is a valid pattern with an anchor', () {
    for (final t in kRoohEnTemplates) {
      expect(t, hasLength(3));
      expect(() => RegExp(t[0], dotAll: true), returnsNormally);
      expect(t[0].startsWith('^') && t[0].endsWith(r'$'), isTrue);
    }
    expect(kRoohEnExact, isNotEmpty);
  });

  test('language setting maps to a code', () {
    expect(roohLanguageCodeFor('English'), kRoohLangEnglish);
    expect(roohLanguageCodeFor('العربية'), kRoohLangArabic);
    expect(roohLanguageCodeFor(null), kRoohLangArabic);
    expect(roohLanguageCodeFor('Français'), kRoohLangArabic);
  });

  testWidgets('Text follows the RoohLang scope', (tester) async {
    m.Widget app(String lang) => m.Directionality(
      textDirection: m.TextDirection.rtl,
      child: RoohLang(lang: lang, child: const Text('الاعدادات')),
    );
    await tester.pumpWidget(app(kRoohLangArabic));
    expect(find.text('الاعدادات'), findsOneWidget);
    await tester.pumpWidget(app(kRoohLangEnglish));
    expect(find.text('Settings'), findsOneWidget);
    final inner = tester.widget<m.Text>(find.text('Settings'));
    expect(inner.textDirection, m.TextDirection.ltr);
  });

  testWidgets('chat text spans are never translated', (tester) async {
    await tester.pumpWidget(
      m.Directionality(
        textDirection: m.TextDirection.rtl,
        child: RoohLang(
          lang: kRoohLangEnglish,
          child: const Text.rich(
            m.TextSpan(children: [UntranslatedTextSpan(text: 'حفظ')]),
          ),
        ),
      ),
    );
    expect(find.text('حفظ', findRichText: true), findsOneWidget);
  });
}
