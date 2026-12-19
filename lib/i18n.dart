import 'dart:collection';

import 'package:flutter/widgets.dart' as w;
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n_en.dart';

/* ═══════════════════════════════════════════════════════════════
 * لغة التطبيق — عربي / English (حقيقية، مو بس شكل)
 *
 * المستخدم: «والغات سويها … مضبوطة مو بس شكل، من اختار عربي عربي،
 * نكليزي نكليزي».
 *
 * كيف تشتغل:
 *  • كل نص بالتطبيق ينكتب بالعربي مثل ما هو. ويدجت `Text` مالتنا
 *    (rooh_text.dart) تترجم وقت الرسم، فما نحتاج نلمس كل سطر بالكود.
 *  • الترجمة من قاموس (i18n_en.dart): تطابق كامل، وقوالب للنصوص اللي
 *    بيها اسم أو رقم («دخل علي الغرفة» → «Ali joined the room»).
 *  • رسائل السيرفر (الرفض، التنبيهات، أسطر النظام) بالقاموس هم.
 *  • كلام الناس بالعام والخاص ما يتترجم — يبقى مثل ما كتبوه.
 *  • الإنكليزي من اليسار لليمين (LTR) والعربي من اليمين (RTL).
 * ═══════════════════════════════════════════════════════════════ */

/// نص من كلام الناس (رسائل العام والخاص): ما يتترجم أبداً.
class UntranslatedTextSpan extends w.TextSpan {
  const UntranslatedTextSpan({super.text, super.style, super.children});
}

const String kRoohLangArabic = 'ar';
const String kRoohLangEnglish = 'en';

/// اللغة الحالية: 'ar' أو 'en'.
final w.ValueNotifier<String> roohLanguage = w.ValueNotifier<String>(
  kRoohLangArabic,
);

bool get roohIsEnglish => roohLanguage.value == kRoohLangEnglish;

/// اتجاه الواجهة حسب اللغة: العربي من اليمين، الإنكليزي من اليسار.
w.TextDirection get roohUiDirection =>
    roohIsEnglish ? w.TextDirection.ltr : w.TextDirection.rtl;

/// قيمة الإعداد المحفوظ ('English' / 'العربية') → رمز اللغة.
String roohLanguageCodeFor(String? setting) =>
    setting == 'English' ? kRoohLangEnglish : kRoohLangArabic;

/// تغيير اللغة من الإعدادات: تتطبق فوراً على كل الشاشات المفتوحة
/// (حتى عناوين الحقول وتلميحاتها).
void applyRoohLanguage(String code) {
  final next = code == kRoohLangEnglish ? kRoohLangEnglish : kRoohLangArabic;
  if (roohLanguage.value == next) return;
  roohLanguage.value = next;
  _cache.clear();
  w.WidgetsBinding.instance.addPostFrameCallback((_) {
    void rebuild(w.Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    w.WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
  });
  w.WidgetsBinding.instance.scheduleFrame();
}

Future<void> loadRoohLanguage() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    roohLanguage.value = roohLanguageCodeFor(prefs.getString('ui.language'));
  } catch (_) {
    roohLanguage.value = kRoohLangArabic;
  }
}

/// يوصّل اللغة لكل الويدجتات حتى تنرسم من جديد لمن تتغيّر.
class RoohLang extends w.InheritedWidget {
  const RoohLang({super.key, required this.lang, required super.child});

  final String lang;

  static String of(w.BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RoohLang>()?.lang ??
      roohLanguage.value;

  @override
  bool updateShouldNotify(RoohLang oldWidget) => oldWidget.lang != lang;
}

final RegExp _arabicChar = RegExp(r'[؀-ۿ]');

class _Template {
  _Template(String pattern, this.english, this.anchor)
    : regex = RegExp(pattern, dotAll: true);

  final RegExp regex;
  final String english;
  final String anchor;
}

List<_Template>? _templates;

List<_Template> _loadTemplates() => _templates ??= [
  for (final t in kRoohEnTemplates) _Template(t[0], t[1], t[2]),
];

// ذاكرة صغيرة للنتائج حتى ما نعيد البحث بكل رسم.
final LinkedHashMap<String, String> _cache = LinkedHashMap<String, String>();
const int _cacheMax = 4000;

/// ترجمة نص عربي حسب اللغة الحالية. بالعربي يرجّع نفس النص.
String tr(String text) => trFor(roohLanguage.value, text);

String? trOpt(String? text) => text == null ? null : tr(text);

String trFor(String lang, String text) {
  if (lang != kRoohLangEnglish || text.isEmpty) return text;
  if (!_arabicChar.hasMatch(text)) return text;
  final cached = _cache[text];
  if (cached != null) return cached;
  final result = _translate(text, 0);
  if (_cache.length >= _cacheMax) _cache.remove(_cache.keys.first);
  _cache[text] = result;
  return result;
}

String _translate(String text, int depth) {
  final exact = kRoohEnExact[text];
  if (exact != null) return exact;
  // نفس النص بفراغات زايدة بالأطراف.
  final trimmed = text.trim();
  if (trimmed.length != text.length && trimmed.isNotEmpty) {
    final inner = kRoohEnExact[trimmed];
    if (inner != null) {
      final start = text.indexOf(trimmed);
      return text.substring(0, start) +
          inner +
          text.substring(start + trimmed.length);
    }
  }
  // قوالب: نصوص بيها اسم/رقم.
  for (final t in _loadTemplates()) {
    if (t.anchor.isNotEmpty && !text.contains(t.anchor)) continue;
    final m = t.regex.firstMatch(text);
    if (m == null) continue;
    var out = t.english;
    for (var i = 1; i <= m.groupCount; i++) {
      var part = m.group(i) ?? '';
      // الجزء المتغيّر نفسه ممكن يكون نص واجهة (مو اسم شخص).
      if (depth < 2 && part.length <= 80 && _arabicChar.hasMatch(part)) {
        final inner = kRoohEnExact[part.trim()];
        if (inner != null) {
          part = part.replaceFirst(part.trim(), inner);
        } else if (depth < 1) {
          final deeper = _translate(part, depth + 1);
          if (deeper != part) part = deeper;
        }
      }
      out = out.replaceAll('{${i - 1}}', part);
    }
    return out;
  }
  // نص من عدة أسطر: كل سطر لحاله.
  if (text.contains('\n')) {
    final lines = text.split('\n');
    var changed = false;
    final mapped = <String>[];
    for (final line in lines) {
      final t = line.isEmpty || !_arabicChar.hasMatch(line)
          ? line
          : _translate(line, depth);
      if (t != line) changed = true;
      mapped.add(t);
    }
    if (changed) return mapped.join('\n');
  }
  // «جزء — جزء» أو «جزء: جزء»: نجرب كل جزء.
  for (final sep in const [' — ', ' • ', ' · ']) {
    if (!text.contains(sep)) continue;
    final parts = text.split(sep);
    var changed = false;
    final mapped = <String>[];
    for (final p in parts) {
      final t = kRoohEnExact[p.trim()];
      if (t != null) {
        changed = true;
        mapped.add(p.replaceFirst(p.trim(), t));
      } else {
        mapped.add(p);
      }
    }
    if (changed) return mapped.join(sep);
  }
  return text;
}
