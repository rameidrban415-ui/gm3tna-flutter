/// أيقونات الدول المدوّرة (لوحة الدعم ← الدول).
///
/// المستخدم: «ضيفلي بالدول اكدر من اكتب اسم الدولة خيار ثاني اختار ايقونة
/// الدولة يكون ترتيبة نفس ايقونة الدول الحاليا موجودة». فكل دولة بالعالم
/// صارت إلها أيقونة مدوّرة بنفس شكل أيقونات الدول الأصلية (علم دائري + حافة
/// رمادية + لمعة)، والدعم يختارها من شبكة أو تنختار وحدها من الاسم.
///
/// الأيقونة تنحفظ بالسيرفر كإيموجي العلم (🇩🇪) مثل قبل — فما يحتاج تحديث
/// سيرفر، والنسخ القديمة تشوف الإيموجي.
library;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'rooh_text.dart';

class CountryIcon {
  const CountryIcon(this.code, this.name, this.english, {this.aliases = ''});

  /// رمز ISO من حرفين (IQ، DE…).
  final String code;

  /// الاسم العربي.
  final String name;
  final String english;

  /// أسماء ثانية للبحث مفصولة بـ|.
  final String aliases;

  String get flag => countryFlagEmoji(code);
  String get asset => countryIconAsset(code)!;
}

/// الدول الأصلية (أيقوناتها القديمة بـroom_icons) بنفس ترتيب السيرفر.
const Set<String> _builtInCountryIcons = {'IQ', 'SA', 'AE', 'KW', 'QA', 'BH', 'OM', 'JO', 'LB', 'SY', 'PS', 'EG', 'MA', 'DZ', 'TN', 'LY', 'SD', 'YE', 'TR', 'IR'};

/// الأصلية أول (نفس ترتيبها)، وبعدها باقي الدول.
const List<CountryIcon> countryIconCatalog = <CountryIcon>[
  CountryIcon('IQ', 'العراق', 'Iraq'),
  CountryIcon('SA', 'السعودية', 'Saudi Arabia', aliases: 'المملكة العربية السعودية'),
  CountryIcon('AE', 'الإمارات', 'United Arab Emirates', aliases: 'دبي'),
  CountryIcon('KW', 'الكويت', 'Kuwait'),
  CountryIcon('QA', 'قطر', 'Qatar'),
  CountryIcon('BH', 'البحرين', 'Bahrain'),
  CountryIcon('OM', 'عُمان', 'Oman', aliases: 'سلطنة عمان'),
  CountryIcon('JO', 'الأردن', 'Jordan'),
  CountryIcon('LB', 'لبنان', 'Lebanon'),
  CountryIcon('SY', 'سوريا', 'Syria', aliases: 'سورية'),
  CountryIcon('PS', 'فلسطين', 'Palestine, State of', aliases: 'غزة'),
  CountryIcon('EG', 'مصر', 'Egypt'),
  CountryIcon('MA', 'المغرب', 'Morocco'),
  CountryIcon('DZ', 'الجزائر', 'Algeria'),
  CountryIcon('TN', 'تونس', 'Tunisia'),
  CountryIcon('LY', 'ليبيا', 'Libya'),
  CountryIcon('SD', 'السودان', 'Sudan'),
  CountryIcon('YE', 'اليمن', 'Yemen'),
  CountryIcon('TR', 'تركيا', 'Türkiye'),
  CountryIcon('IR', 'إيران', 'Iran'),
  CountryIcon('US', 'أمريكا', 'United States', aliases: 'الولايات المتحدة|امريكا|أميركا'),
  CountryIcon('GB', 'بريطانيا', 'United Kingdom', aliases: 'المملكة المتحدة|انكلترا|إنجلترا|لندن'),
  CountryIcon('DE', 'ألمانيا', 'Germany', aliases: 'المانيا'),
  CountryIcon('FR', 'فرنسا', 'France'),
  CountryIcon('IT', 'إيطاليا', 'Italy', aliases: 'ايطاليا'),
  CountryIcon('ES', 'إسبانيا', 'Spain', aliases: 'اسبانيا'),
  CountryIcon('NL', 'هولندا', 'Netherlands'),
  CountryIcon('BE', 'بلجيكا', 'Belgium'),
  CountryIcon('SE', 'السويد', 'Sweden'),
  CountryIcon('NO', 'النرويج', 'Norway'),
  CountryIcon('DK', 'الدنمارك', 'Denmark'),
  CountryIcon('FI', 'فنلندا', 'Finland'),
  CountryIcon('AT', 'النمسا', 'Austria'),
  CountryIcon('CH', 'سويسرا', 'Switzerland'),
  CountryIcon('GR', 'اليونان', 'Greece'),
  CountryIcon('CY', 'قبرص', 'Cyprus'),
  CountryIcon('RU', 'روسيا', 'Russian Federation'),
  CountryIcon('UA', 'أوكرانيا', 'Ukraine', aliases: 'اوكرانيا'),
  CountryIcon('CA', 'كندا', 'Canada'),
  CountryIcon('AU', 'أستراليا', 'Australia', aliases: 'استراليا'),
  CountryIcon('NZ', 'نيوزيلندا', 'New Zealand'),
  CountryIcon('CN', 'الصين', 'China'),
  CountryIcon('JP', 'اليابان', 'Japan'),
  CountryIcon('KR', 'كوريا الجنوبية', 'South Korea', aliases: 'كوريا'),
  CountryIcon('KP', 'كوريا الشمالية', 'North Korea'),
  CountryIcon('IN', 'الهند', 'India'),
  CountryIcon('PK', 'باكستان', 'Pakistan'),
  CountryIcon('AF', 'أفغانستان', 'Afghanistan', aliases: 'افغانستان'),
  CountryIcon('BD', 'بنغلاديش', 'Bangladesh'),
  CountryIcon('ID', 'إندونيسيا', 'Indonesia', aliases: 'اندونيسيا'),
  CountryIcon('MY', 'ماليزيا', 'Malaysia'),
  CountryIcon('SG', 'سنغافورة', 'Singapore'),
  CountryIcon('TH', 'تايلاند', 'Thailand'),
  CountryIcon('VN', 'فيتنام', 'Vietnam'),
  CountryIcon('PH', 'الفلبين', 'Philippines'),
  CountryIcon('BR', 'البرازيل', 'Brazil'),
  CountryIcon('AR', 'الأرجنتين', 'Argentina', aliases: 'الارجنتين'),
  CountryIcon('MX', 'المكسيك', 'Mexico'),
  CountryIcon('MR', 'موريتانيا', 'Mauritania'),
  CountryIcon('SO', 'الصومال', 'Somalia'),
  CountryIcon('DJ', 'جيبوتي', 'Djibouti'),
  CountryIcon('KM', 'جزر القمر', 'Comoros', aliases: 'القمر'),
  CountryIcon('AZ', 'أذربيجان', 'Azerbaijan', aliases: 'اذربيجان'),
  CountryIcon('GE', 'جورجيا', 'Georgia'),
  CountryIcon('AM', 'أرمينيا', 'Armenia', aliases: 'ارمينيا'),
  CountryIcon('KZ', 'كازاخستان', 'Kazakhstan'),
  CountryIcon('UZ', 'أوزبكستان', 'Uzbekistan', aliases: 'اوزبكستان'),
  CountryIcon('TM', 'تركمانستان', 'Turkmenistan'),
  CountryIcon('KG', 'قيرغيزستان', 'Kyrgyzstan'),
  CountryIcon('TJ', 'طاجيكستان', 'Tajikistan'),
  CountryIcon('AL', 'ألبانيا', 'Albania', aliases: 'البانيا'),
  CountryIcon('AD', 'أندورا', 'Andorra'),
  CountryIcon('AO', 'أنغولا', 'Angola', aliases: 'انغولا'),
  CountryIcon('AG', 'أنتيغوا وباربودا', 'Antigua and Barbuda'),
  CountryIcon('BS', 'الباهاما', 'Bahamas'),
  CountryIcon('BB', 'باربادوس', 'Barbados'),
  CountryIcon('BY', 'بيلاروسيا', 'Belarus'),
  CountryIcon('BZ', 'بليز', 'Belize'),
  CountryIcon('BJ', 'بنين', 'Benin'),
  CountryIcon('BT', 'بوتان', 'Bhutan'),
  CountryIcon('BO', 'بوليفيا', 'Bolivia'),
  CountryIcon('BA', 'البوسنة والهرسك', 'Bosnia and Herzegovina', aliases: 'البوسنة'),
  CountryIcon('BW', 'بوتسوانا', 'Botswana'),
  CountryIcon('BN', 'بروناي', 'Brunei Darussalam'),
  CountryIcon('BG', 'بلغاريا', 'Bulgaria'),
  CountryIcon('BF', 'بوركينا فاسو', 'Burkina Faso'),
  CountryIcon('BI', 'بوروندي', 'Burundi'),
  CountryIcon('CV', 'الرأس الأخضر', 'Cabo Verde'),
  CountryIcon('KH', 'كمبوديا', 'Cambodia'),
  CountryIcon('CM', 'الكاميرون', 'Cameroon'),
  CountryIcon('CF', 'أفريقيا الوسطى', 'Central African Republic'),
  CountryIcon('TD', 'تشاد', 'Chad'),
  CountryIcon('CL', 'تشيلي', 'Chile'),
  CountryIcon('CO', 'كولومبيا', 'Colombia'),
  CountryIcon('CG', 'الكونغو', 'Congo'),
  CountryIcon('CD', 'الكونغو الديمقراطية', 'Congo, The Democratic Republic of the'),
  CountryIcon('CR', 'كوستاريكا', 'Costa Rica'),
  CountryIcon('CI', 'ساحل العاج', 'Côte d\'Ivoire'),
  CountryIcon('HR', 'كرواتيا', 'Croatia'),
  CountryIcon('CU', 'كوبا', 'Cuba'),
  CountryIcon('CZ', 'التشيك', 'Czechia'),
  CountryIcon('DM', 'دومينيكا', 'Dominica'),
  CountryIcon('DO', 'الدومينيكان', 'Dominican Republic'),
  CountryIcon('EC', 'الإكوادور', 'Ecuador', aliases: 'الاكوادور'),
  CountryIcon('SV', 'السلفادور', 'El Salvador'),
  CountryIcon('GQ', 'غينيا الاستوائية', 'Equatorial Guinea'),
  CountryIcon('ER', 'إريتريا', 'Eritrea', aliases: 'اريتريا'),
  CountryIcon('EE', 'إستونيا', 'Estonia', aliases: 'استونيا'),
  CountryIcon('SZ', 'إسواتيني', 'Eswatini', aliases: 'سوازيلاند'),
  CountryIcon('ET', 'إثيوبيا', 'Ethiopia', aliases: 'اثيوبيا|الحبشة'),
  CountryIcon('FJ', 'فيجي', 'Fiji'),
  CountryIcon('GA', 'الغابون', 'Gabon'),
  CountryIcon('GM', 'غامبيا', 'Gambia'),
  CountryIcon('GH', 'غانا', 'Ghana'),
  CountryIcon('GD', 'غرينادا', 'Grenada'),
  CountryIcon('GT', 'غواتيمالا', 'Guatemala'),
  CountryIcon('GN', 'غينيا', 'Guinea'),
  CountryIcon('GW', 'غينيا بيساو', 'Guinea-Bissau'),
  CountryIcon('GY', 'غيانا', 'Guyana'),
  CountryIcon('HT', 'هايتي', 'Haiti'),
  CountryIcon('HN', 'هندوراس', 'Honduras'),
  CountryIcon('HU', 'المجر', 'Hungary', aliases: 'هنغاريا'),
  CountryIcon('IS', 'آيسلندا', 'Iceland', aliases: 'ايسلندا'),
  CountryIcon('IE', 'أيرلندا', 'Ireland', aliases: 'ايرلندا'),
  CountryIcon('JM', 'جامايكا', 'Jamaica'),
  CountryIcon('KE', 'كينيا', 'Kenya'),
  CountryIcon('KI', 'كيريباتي', 'Kiribati'),
  CountryIcon('LA', 'لاوس', 'Laos'),
  CountryIcon('LV', 'لاتفيا', 'Latvia'),
  CountryIcon('LS', 'ليسوتو', 'Lesotho'),
  CountryIcon('LR', 'ليبيريا', 'Liberia'),
  CountryIcon('LI', 'ليختنشتاين', 'Liechtenstein'),
  CountryIcon('LT', 'ليتوانيا', 'Lithuania'),
  CountryIcon('LU', 'لوكسمبورغ', 'Luxembourg'),
  CountryIcon('MG', 'مدغشقر', 'Madagascar'),
  CountryIcon('MW', 'مالاوي', 'Malawi'),
  CountryIcon('MV', 'جزر المالديف', 'Maldives', aliases: 'المالديف'),
  CountryIcon('ML', 'مالي', 'Mali'),
  CountryIcon('MT', 'مالطا', 'Malta'),
  CountryIcon('MH', 'جزر مارشال', 'Marshall Islands'),
  CountryIcon('MU', 'موريشيوس', 'Mauritius'),
  CountryIcon('FM', 'ميكرونيزيا', 'Micronesia, Federated States of'),
  CountryIcon('MD', 'مولدوفا', 'Moldova'),
  CountryIcon('MC', 'موناكو', 'Monaco'),
  CountryIcon('MN', 'منغوليا', 'Mongolia'),
  CountryIcon('ME', 'الجبل الأسود', 'Montenegro'),
  CountryIcon('MZ', 'موزمبيق', 'Mozambique'),
  CountryIcon('MM', 'ميانمار', 'Myanmar', aliases: 'بورما'),
  CountryIcon('NA', 'ناميبيا', 'Namibia'),
  CountryIcon('NR', 'ناورو', 'Nauru'),
  CountryIcon('NP', 'نيبال', 'Nepal'),
  CountryIcon('NI', 'نيكاراغوا', 'Nicaragua'),
  CountryIcon('NE', 'النيجر', 'Niger'),
  CountryIcon('NG', 'نيجيريا', 'Nigeria'),
  CountryIcon('MK', 'مقدونيا الشمالية', 'North Macedonia', aliases: 'مقدونيا'),
  CountryIcon('PW', 'بالاو', 'Palau'),
  CountryIcon('PA', 'بنما', 'Panama'),
  CountryIcon('PG', 'بابوا غينيا الجديدة', 'Papua New Guinea'),
  CountryIcon('PY', 'باراغواي', 'Paraguay'),
  CountryIcon('PE', 'بيرو', 'Peru'),
  CountryIcon('PL', 'بولندا', 'Poland'),
  CountryIcon('PT', 'البرتغال', 'Portugal'),
  CountryIcon('RO', 'رومانيا', 'Romania'),
  CountryIcon('RW', 'رواندا', 'Rwanda'),
  CountryIcon('KN', 'سانت كيتس ونيفيس', 'Saint Kitts and Nevis'),
  CountryIcon('LC', 'سانت لوسيا', 'Saint Lucia'),
  CountryIcon('VC', 'سانت فينسنت والغرينادين', 'Saint Vincent and the Grenadines'),
  CountryIcon('WS', 'ساموا', 'Samoa'),
  CountryIcon('SM', 'سان مارينو', 'San Marino'),
  CountryIcon('ST', 'ساو تومي وبرينسيب', 'Sao Tome and Principe'),
  CountryIcon('SN', 'السنغال', 'Senegal'),
  CountryIcon('RS', 'صربيا', 'Serbia'),
  CountryIcon('SC', 'سيشل', 'Seychelles'),
  CountryIcon('SL', 'سيراليون', 'Sierra Leone'),
  CountryIcon('SK', 'سلوفاكيا', 'Slovakia'),
  CountryIcon('SI', 'سلوفينيا', 'Slovenia'),
  CountryIcon('SB', 'جزر سليمان', 'Solomon Islands'),
  CountryIcon('ZA', 'جنوب أفريقيا', 'South Africa', aliases: 'جنوب افريقيا'),
  CountryIcon('SS', 'جنوب السودان', 'South Sudan'),
  CountryIcon('LK', 'سريلانكا', 'Sri Lanka'),
  CountryIcon('SR', 'سورينام', 'Suriname'),
  CountryIcon('TZ', 'تنزانيا', 'Tanzania'),
  CountryIcon('TL', 'تيمور الشرقية', 'Timor-Leste'),
  CountryIcon('TG', 'توغو', 'Togo'),
  CountryIcon('TO', 'تونغا', 'Tonga'),
  CountryIcon('TT', 'ترينيداد وتوباغو', 'Trinidad and Tobago'),
  CountryIcon('TV', 'توفالو', 'Tuvalu'),
  CountryIcon('UG', 'أوغندا', 'Uganda', aliases: 'اوغندا'),
  CountryIcon('UY', 'الأوروغواي', 'Uruguay', aliases: 'الاوروغواي'),
  CountryIcon('VU', 'فانواتو', 'Vanuatu'),
  CountryIcon('VE', 'فنزويلا', 'Venezuela'),
  CountryIcon('ZM', 'زامبيا', 'Zambia'),
  CountryIcon('ZW', 'زيمبابوي', 'Zimbabwe'),
  CountryIcon('VA', 'الفاتيكان', 'Holy See (Vatican City State)'),
  CountryIcon('XK', 'كوسوفو', 'Kosovo'),
  CountryIcon('TW', 'تايوان', 'Taiwan'),
  CountryIcon('HK', 'هونغ كونغ', 'Hong Kong'),
  CountryIcon('MO', 'ماكاو', 'Macao'),
  CountryIcon('PR', 'بورتوريكو', 'Puerto Rico'),
];

final Map<String, CountryIcon> _countryIconByCode = {
  for (final icon in countryIconCatalog) icon.code: icon,
};

CountryIcon? countryIconFor(String code) =>
    _countryIconByCode[code.trim().toUpperCase()];

/// صورة الأيقونة المدوّرة لرمز دولة، أو null إذا ما إلها أيقونة.
String? countryIconAsset(String code) {
  final upper = code.trim().toUpperCase();
  if (!_countryIconByCode.containsKey(upper)) return null;
  return _builtInCountryIcons.contains(upper)
      ? 'assets/room_icons/flag_$upper.png'
      : 'assets/flags/$upper.png';
}

/// 🇩🇪 ← DE.
String countryFlagEmoji(String code) {
  final upper = code.trim().toUpperCase();
  if (upper.length != 2 || !RegExp(r'^[A-Z]{2}$').hasMatch(upper)) return '';
  return String.fromCharCodes(upper.codeUnits.map((c) => 0x1F1E6 + c - 65));
}

/// DE ← 🇩🇪 (نفس countryCodeFromFlag بالسيرفر).
String countryCodeFromFlagEmoji(String flag) {
  final points = flag.trim().runes.toList();
  if (points.length != 2) return '';
  if (!points.every((p) => p >= 0x1F1E6 && p <= 0x1F1FF)) return '';
  return String.fromCharCodes(points.map((p) => p - 0x1F1E6 + 65));
}

/// الأيقونة المدوّرة لدولة: من رمزها، وإذا رمزها مخصّص (X1…) من إيموجي علمها.
String? countryIconAssetFor(String code, String flag) =>
    countryIconAsset(code) ?? countryIconAsset(countryCodeFromFlagEmoji(flag));

/// للمقارنة: بلا تشكيل، الألف/الياء/التاء المربوطة موحّدة، بلا «ال» بالبداية.
String normalizeCountryName(String value) {
  var text = value.trim().toLowerCase();
  text = text.replaceAll(RegExp('[\u064B-\u0652\u0640]'), '');
  text = text
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (text.startsWith('ال') && text.length > 3) text = text.substring(2);
  return text.trim();
}

/// الدولة اللي اسمها نفس المكتوب (عربي أو إنكليزي أو اسم ثاني أو الرمز).
CountryIcon? matchCountryIcon(String typed) {
  final key = normalizeCountryName(typed);
  if (key.length < 2) return null;
  for (final icon in countryIconCatalog) {
    final names = [icon.name, icon.english, ...icon.aliases.split('|')];
    if (names.any((name) => name.isNotEmpty && normalizeCountryName(name) == key)) {
      return icon;
    }
    if (key.length == 2 && icon.code.toLowerCase() == key) return icon;
  }
  return null;
}

/// كل الدول اللي يطابقها البحث (جزء من الاسم).
List<CountryIcon> searchCountryIcons(String query) {
  final key = normalizeCountryName(query);
  if (key.isEmpty) return countryIconCatalog;
  return [
    for (final icon in countryIconCatalog)
      if ([icon.name, icon.english, icon.code, ...icon.aliases.split('|')]
          .any((name) => name.isNotEmpty && normalizeCountryName(name).contains(key)))
        icon,
  ];
}

/// شبكة اختيار أيقونة الدولة. ترجع الدولة المختارة.
Future<CountryIcon?> showCountryIconPicker(
  BuildContext context, {
  String selected = '',
  TextDirection textDirection = TextDirection.rtl,
}) {
  return showDialog<CountryIcon>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: textDirection,
      child: _CountryIconPicker(selected: selected.toUpperCase()),
    ),
  );
}

class _CountryIconPicker extends StatefulWidget {
  const _CountryIconPicker({required this.selected});
  final String selected;

  @override
  State<_CountryIconPicker> createState() => _CountryIconPickerState();
}

class _CountryIconPickerState extends State<_CountryIconPicker> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icons = searchCountryIcons(_query);
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: const Color(0xFFF8F7F3),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SizedBox(
        width: size.width.clamp(280.0, 520.0),
        height: (size.height * 0.78).clamp(320.0, 720.0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'اختيار أيقونة الدولة',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF26313A),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'ابحث باسم الدولة',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDDD8CC)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: icons.isEmpty
                  ? const Center(
                      child: Text(
                        'ماكو دولة بهذا الاسم',
                        style: TextStyle(color: Color(0xFF8A8F94)),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 86,
                            mainAxisExtent: 84,
                            crossAxisSpacing: 4,
                            mainAxisSpacing: 4,
                          ),
                      itemCount: icons.length,
                      itemBuilder: (context, index) {
                        final icon = icons[index];
                        final chosen = icon.code == widget.selected;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(context).pop(icon),
                          child: Container(
                            decoration: BoxDecoration(
                              color: chosen
                                  ? const Color(0xFFE3F0E6)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: chosen
                                  ? Border.all(
                                      color: const Color(0xFF3E8E5A),
                                      width: 1.6,
                                    )
                                  : null,
                            ),
                            padding: const EdgeInsets.fromLTRB(2, 6, 2, 2),
                            child: Column(
                              children: [
                                Image.asset(
                                  icon.asset,
                                  width: 46,
                                  height: 46,
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.medium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  icon.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF3A4147),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
