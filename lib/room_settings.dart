/* ====================================================================
   إعدادات الغرفة — تخطيط مطابق للصور المرجعية البنفسجية.
   ==================================================================== */

import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';

import 'main.dart';
import 'voice_client.dart';
import 'color_wheel.dart';
import 'room_theme.dart';
import 'room_settings_ui_metrics.dart';
import 'room_audit.dart';
import 'ref_dialog.dart';
import 'ref_popup_menu.dart';
import 'rooh_text.dart';
import 'i18n.dart';
import 'device_label.dart';
import 'desktop_window.dart'
    show
        roohPageRoute,
        DesktopClickRow,
        DesktopMovableWindow,
        DesktopWindowDragArea,
        closeDesktopWindow;
import 'desktop_chrome.dart' show RoohWindow, roohCustomFrame;
import 'desktop_flag.dart';

const _kBorder = Color(0xFFAFAFAF);

/// آخر مكان لمس — حتى تطلع القوائم المنبثقة جنب الإصبع مثل المرجع.
Offset _lastSettingsPointer = Offset.zero;

/* ═══════════ لوحة التحكم بالحاسبة — نفس صور Lgana بالضبط ═══════════
 * (68 عام، 70–71 ادارة الاعضاء، 72–74 اضافة حساب، Capture10 المحظورين،
 * Capture14 سجل الخروج، Capture16 تقارير المشرفين). القياسات والألوان
 * بالبكسل من الصور (غرفة وردية): إطار النافذة بلون شريط عنوان الغرفة،
 * الأشرطة ورأس الجداول وشريط الأزرار بلون شريط الغرفة (#C68C9B)، الداخل
 * والقائمة الجانبية أغمق (#B6617A)، الحدود بنية (#AA5C28)، والمحتوى رمادي
 * فاتح (#F4F4F4). بغرفة لونها غير وردي كل شي يتلوّن بلونها. */
class _DeskCp {
  _DeskCp(this.bar)
    : title = Color.alphaBlend(const Color(0x14000000), bar),
      inner = _cpLightness(bar, -0.11),
      selected = _cpLightness(bar, -0.09),
      header = Color.lerp(bar, Colors.white, 0.35)!;

  factory _DeskCp.current() => _DeskCp(activeRoomTheme.barColor);

  /// الأشرطة ورأس الجداول وشريط الأزرار تحت.
  final Color bar;

  /// إطار النافذة وشريط العنوان.
  final Color title;

  /// داخل النافذة والقائمة الجانبية.
  final Color inner;

  /// القسم المختار بالقائمة الجانبية (بين خطين أبيض).
  final Color selected;

  /// رأس جدول المحظورين وعنوان القسم بالاعدادات (أفتح).
  final Color header;

  static const line = Color(0xFFAA5C28);
  static const page = Color(0xFFF4F4F4);
  static const band = Color(0xFFFCFCFC);
  static const rowSelected = Color(0xFFC4DFF6);
  static const ink = Color(0xFF111111);
}

Color _cpLightness(Color color, double delta) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
}

/// كتابة سودة على الألوان الفاتحة (مثل Lgana) وبيضة على الغامقة.
Color _cpInk(Color background) =>
    background.computeLuminance() > 0.12 ? _DeskCp.ink : Colors.white;

/// اتجاه النص من أول حرف: اسم عربي يمين لليسار وإنكليزي يسار لليمين —
/// وبالحالتين يلزق يسار الخانة مثل جداول Lgana.
TextDirection _cpDirection(String text) {
  final first = RegExp(
    r'[A-Za-z\u00C0-\u024F\u0590-\u08FF]',
  ).firstMatch(text);
  if (first == null) return TextDirection.ltr;
  return first.group(0)!.codeUnitAt(0) >= 0x0590
      ? TextDirection.rtl
      : TextDirection.ltr;
}

const ColorFilter _kCpGreyscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// أيقونة دائرية بهالة بيضة (القائمة الجانبية وأزرار تحت) — المعطّلة رمادية.
Widget _cpIcon(String name, {double size = 28, bool enabled = true}) {
  Widget icon = Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: Color(0xB0FFFFFF), blurRadius: 3, spreadRadius: 1),
      ],
    ),
    child: Image.asset(
      'assets/settings_icons/$name.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    ),
  );
  if (!enabled) {
    icon = Opacity(
      opacity: 0.5,
      child: ColorFiltered(colorFilter: _kCpGreyscale, child: icon),
    );
  }
  return icon;
}

/// زر بشريط الأزرار تحت (بحث، اضافة، تعديل، حذف، السابق، التالي…):
/// الأيقونة الدائرية والكلام يمينها. بلا ضغط = رمادي.
Widget _cpButton(_DeskCp cp, String icon, String label, VoidCallback? onTap) {
  final enabled = onTap != null;
  final ink = _cpInk(cp.bar);
  return MouseRegion(
    cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            _cpIcon(icon, size: 30, enabled: enabled),
            const SizedBox(width: 9),
            Text(
              label,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontSize: 12.5,
                color: enabled ? ink : ink.withValues(alpha: 0.35),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// مربع تأشير مثل ويندوز (13×13 بحافة غامقة وعلامة صح).
Widget _cpCheck(bool value, {bool enabled = true}) => Container(
  width: 13,
  height: 13,
  decoration: BoxDecoration(
    color: Colors.white,
    border: Border.all(
      color: enabled ? const Color(0xFF333333) : const Color(0xFFBCBCBC),
    ),
  ),
  alignment: Alignment.center,
  child: value
      ? Icon(
          Icons.check,
          size: 11,
          color: enabled ? const Color(0xFF222222) : const Color(0xFFA8A8A8),
        )
      : null,
);

/// سطر تأشير (المربع والكلام يمينه) — 16 مثل الصورة 72.
Widget _cpCheckRow(String label, bool value, VoidCallback? onTap) =>
    GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 16,
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            _cpCheck(value, enabled: onTap != null),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 12,
                  color: onTap == null
                      ? const Color(0xFF9A9A9A)
                      : _DeskCp.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );

/// رأس جدول: أعمدة بنسب عرض صور Lgana (بالبكسل)، والخانة الأخيرة (24)
/// فوك شريط التمرير. [height] ويا الخط البني تحته.
Widget _cpTableHeader(
  List<(String, int)> columns,
  Color color, {
  double height = 24,
}) {
  final ink = _cpInk(color);
  return Container(
    height: height,
    decoration: BoxDecoration(
      color: color,
      border: const Border(bottom: BorderSide(color: _DeskCp.line)),
    ),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        for (final (label, flex) in columns)
          Expanded(
            flex: flex,
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 6),
              decoration: const BoxDecoration(
                border: Border(right: BorderSide(color: _DeskCp.line)),
              ),
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                textDirection: _cpDirection(label),
                style: TextStyle(fontSize: 12, color: ink),
              ),
            ),
          ),
        const SizedBox(width: 24),
      ],
    ),
  );
}

/// سطر جدول (17 بالمحظورين والسجل). المختار أزرق فاتح مثل ويندوز.
Widget _cpTableRow(List<(Widget, int)> cells, {required bool selected}) =>
    Container(
  height: 17,
  color: selected ? _DeskCp.rowSelected : null,
  child: Row(
    textDirection: TextDirection.ltr,
    children: [
      for (final (child, flex) in cells)
        Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.only(left: 6, right: 2),
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        ),
      const SizedBox(width: 24),
    ],
  ),
);

/// خانة نص بالجدول (12 مثل Lgana).
Widget _cpCell(String text, {Color color = _DeskCp.ink}) => Text(
  text,
  maxLines: 1,
  softWrap: false,
  overflow: TextOverflow.ellipsis,
  textAlign: TextAlign.left,
  textDirection: _cpDirection(text),
  style: TextStyle(fontSize: 12, height: 1.15, color: color),
);

/// جسم الجدول: سطور بطول ثابت وشريط تمرير ظاهر يمين (مثل ويندوز) —
/// بدل شريط الحاسبة التلقائي اللي يختفي.
Widget _cpTableBody({
  required ScrollController controller,
  required int count,
  required double itemExtent,
  required IndexedWidgetBuilder builder,
}) => Builder(
  builder: (context) => Scrollbar(
    controller: controller,
    thumbVisibility: true,
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView.builder(
        controller: controller,
        padding: EdgeInsets.zero,
        itemExtent: itemExtent,
        itemCount: count,
        itemBuilder: builder,
      ),
    ),
  ),
);

/// شريط الأزرار تحت الجدول (48 بلون الغرفة وخط بني فوكه).
Widget _cpBottomBar(_DeskCp cp, {required Widget child}) => Container(
      height: 48,
      decoration: BoxDecoration(
        color: cp.bar,
        border: const Border(top: BorderSide(color: _DeskCp.line)),
      ),
      child: child,
    );

/// تحت سجل الخروج وتقارير المشرفين (Capture14): «عدد السجلات» و«رقم
/// الصفحة» يسار، و«السابق» و«التالي» يمين.
Widget _cpPagerBar(
  _DeskCp cp, {
  required int total,
  required int page,
  required int pages,
  VoidCallback? onPrevious,
  VoidCallback? onNext,
}) {
  final ink = _cpInk(cp.bar);
  final bold = TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: ink);
  final plain = TextStyle(fontSize: 12, color: ink);
  return _cpBottomBar(
    cp,
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        const SizedBox(width: 9),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                Text('عدد السجلات', textDirection: TextDirection.rtl, style: bold),
                const SizedBox(width: 5),
                Text('$total', textDirection: TextDirection.ltr, style: plain),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    'رقم الصفحة :',
                    textDirection: TextDirection.ltr,
                    style: bold,
                  ),
                ),
                Text(
                  '${page + 1} / $pages',
                  textDirection: TextDirection.ltr,
                  style: plain,
                ),
              ],
            ),
          ],
        ),
        const Spacer(),
        _cpButton(cp, 'cp_prev', 'السابق', onPrevious),
        const SizedBox(width: 26),
        _cpButton(cp, 'cp_next', 'التالي', onNext),
        const SizedBox(width: 44),
      ],
    ),
  );
}

/// شريط أزرار نوافذ لوحة التحكم الصغيرة تحت (الصور 72–74): كلام بس،
/// الأول يمين.
Widget _cpDialogFooter(_DeskCp cp, List<(String, VoidCallback?)> buttons) {
  final ink = _cpInk(cp.bar);
  return Container(
    height: 33,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [cp.bar, Color.lerp(cp.bar, Colors.black, 0.05)!, cp.bar],
      ),
      border: const Border(top: BorderSide(color: _DeskCp.line)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      textDirection: TextDirection.rtl,
      children: [
        for (final (label, onTap) in buttons)
          MouseRegion(
            cursor: onTap == null
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minWidth: 70),
                height: 33,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: onTap == null ? ink.withValues(alpha: 0.4) : ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// شريط عنوان نوافذ لوحة التحكم (الصور 68 و72): الشعار والعنوان يسار،
/// وزر التصغير الأسود والاغلاق الأحمر يمين.
class _CpTitleBar extends StatelessWidget {
  const _CpTitleBar({
    required this.cp,
    required this.title,
    this.minimize = true,
  });

  final _DeskCp cp;
  final String title;
  final bool minimize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 27,
      color: cp.title,
      padding: const EdgeInsets.only(left: 11, right: 12),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          // «سحب لوحة التحكم يمين أو يسار أو فوك»: السحب من الشعار والعنوان.
          Expanded(
            child: DesktopWindowDragArea(
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  Image.asset(
                    'assets/reference_icons/logo256.png',
                    width: 18,
                    height: 18,
                    filterQuality: FilterQuality.medium,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontSize: 12, color: _cpInk(cp.title)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (minimize && roohCustomFrame) ...[
            _CpWindowButton(
              close: false,
              onTap: () => unawaited(RoohWindow.minimize()),
            ),
            const SizedBox(width: 5),
          ],
          // يسد هاي النافذة بالذات (حتى لو انفتحت فوكها نافذة ثانية).
          _CpWindowButton(
            close: true,
            onTap: () => closeDesktopWindow(context),
          ),
        ],
      ),
    );
  }
}

/// زر التصغير (مربع أسود بخط أبيض) والاغلاق (أحمر بـ×) 18×18.
class _CpWindowButton extends StatefulWidget {
  const _CpWindowButton({required this.close, required this.onTap});

  final bool close;
  final VoidCallback onTap;

  @override
  State<_CpWindowButton> createState() => _CpWindowButtonState();
}

class _CpWindowButtonState extends State<_CpWindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final close = widget.close;
    final fill = close
        ? (_hover ? const Color(0xFFD02A2C) : const Color(0xFF9F1818))
        : (_hover ? const Color(0xFF555355) : const Color(0xFF333333));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(
              color: close ? const Color(0xFFA01D1E) : const Color(0xFF393738),
            ),
            borderRadius: BorderRadius.circular(2),
          ),
          alignment: close ? Alignment.center : const Alignment(0, 0.42),
          child: close
              ? const Icon(Icons.close, size: 13, color: Colors.white)
              : Container(width: 9, height: 3, color: Colors.white),
        ),
      ),
    );
  }
}

/// حقل كتابة مثل ويندوز (الصور 72–74): حافة رمادية وشريط صغير يسار
/// (يصير أزرق وقت الكتابة)، والكتابة تبدي من اليسار.
class _CpField extends StatefulWidget {
  const _CpField({
    required this.controller,
    this.obscure = false,
    this.enabled = true,
    this.autofocus = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool obscure;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_CpField> createState() => _CpFieldState();
}

class _CpFieldState extends State<_CpField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 23,
      decoration: BoxDecoration(
        color: widget.enabled ? Colors.white : const Color(0xFFF4F4F4),
        border: Border.all(color: const Color(0xFFA0A0A0)),
      ),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          Container(
            width: 5,
            color: _focus.hasFocus
                ? const Color(0xFF3B8EEA)
                : const Color(0xFFDDDDDD),
          ),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              enabled: widget.enabled,
              autofocus: widget.autofocus,
              obscureText: widget.obscure,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              textAlignVertical: TextAlignVertical.center,
              onSubmitted: widget.onSubmitted,
              style: const TextStyle(fontSize: 12.5, color: _DeskCp.ink),
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// تبويب «الأجهزة المحظورة» فوك جدول المحظورين (Capture10) — بس هذا
/// التبويب («فقط خيار المحظورين»، بلا IPs والدول).
Widget _cpBanTab(_DeskCp cp) => Container(
  height: 31,
  padding: const EdgeInsets.symmetric(horizontal: 9),
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.lerp(cp.bar, Colors.white, 0.85)!,
        Color.lerp(cp.bar, Colors.white, 0.22)!,
      ],
    ),
    border: const Border(right: BorderSide(color: _DeskCp.line)),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    textDirection: TextDirection.ltr,
    children: [
      Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFCB4A73),
          border: Border.all(color: const Color(0xFF323232), width: 1.5),
        ),
        child: const Text(
          'ID',
          textDirection: TextDirection.ltr,
          style: TextStyle(
            fontSize: 8.5,
            height: 1,
            fontWeight: FontWeight.w900,
            color: Color(0xFF2A1A20),
          ),
        ),
      ),
      const SizedBox(width: 7),
      const Text(
        'الأجهزة المحظورة',
        textDirection: TextDirection.rtl,
        style: TextStyle(fontSize: 12, color: _DeskCp.ink),
      ),
    ],
  ),
);

/// ترتيب الصلاحيات مثل Lgana (الصور 70–74): أيقوناتها بجدول الأعضاء،
/// وبنافذة الحساب (المستوى 1 = تحت «ادارة الحسابات»).
const _deskPermissionTree = <(String, String, int)>[
  ('ban', 'حظر جهاز', 0),
  ('stop', 'ايقاف', 0),
  ('kick', 'طرد', 0),
  ('mic', 'دور المايك', 0),
  ('clear', 'مسح النص للجميع', 0),
  ('public', 'رسالة عامة', 0),
  ('unban', 'الغاء الحظر', 0),
  ('logs', 'السجل', 0),
  ('accounts', 'ادارة الحسابات', 0),
  ('member', 'ادارة عضو', 1),
  ('admin', 'ادارة ادمن', 1),
  ('super', 'ادارة سوبر ادمن', 1),
  ('master', 'ادارة الماستر', 1),
  ('settings', 'اعدادات الغرفة', 0),
  ('reports', 'تقارير المشرفين', 0),
];

/// أيقونة صلاحية بجدول الأعضاء (20، زرقاء دائرية مثل Lgana).
Widget _deskPermissionIcon(String key) => Image.asset(
  'assets/settings_icons/'
  '${key == 'mic' ? 'micperm' : (_permissionAsset(key) ?? 'settings')}.png',
  width: 20,
  height: 20,
  fit: BoxFit.contain,
  filterQuality: FilterQuality.medium,
);

/// اسم الرتبة بعمود «النوع» وقائمة النوع (مثل Lgana: «ماستر (بنت)»).
String _cpRankLabel(int value) => switch (value) {
  5 => 'ماستر (بنت)',
  _ => rankNameFor(value),
};

/// ألوان «عدد الحسابات» وفلاتر الأعضاء (بالبكسل من الصورة 68).
const Color _kCpMemberColor = Color(0xFF92499E);
const Color _kCpAdminColor = Color(0xFF1B0EBE);
const Color _kCpSuperColor = Color(0xFF279002);
const Color _kCpMasterColor = Color(0xFFCA0404);

/// قائمة السجلات (نسخ / حظر / حذف السجل ...) — نفس قائمة الغرفة السريعة
/// (تطلع على طول بتلاشي خفيف) بدل قائمة Material البطيئة.
/// المستخدم: «من اضغط على اسم شخص ... سوي سرعتة نفس من ضغط على منيو».
Future<String?> _settingsDarkMenu(
  BuildContext context,
  List<(String, String)> entries,
) {
  final size = MediaQuery.sizeOf(context);
  final width = (size.width * 0.44).clamp(150.0, 230.0).toDouble();
  return showRefMenu<String>(
    context,
    entries: [for (final e in entries) RefMenuEntry<String>(e.$1, e.$2)],
    anchorPoint: _lastSettingsPointer,
    width: width,
  );
}

void _copied(BuildContext context, String text) {
  Clipboard.setData(ClipboardData(text: text));
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('تم النسخ')));
}

/* ═══════════ صفوف السجلات بشكل المرجع ═══════════ */

/// «16/11/2026 3:38:10 PM» مثل المرجع.
String _refStamp(int at) {
  if (at <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(at).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${two(d.day)}/${two(d.month)}/${d.year} '
      '$hour12:${two(d.minute)}:${two(d.second)} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// «49 Secs» / «35 mins» / «3 hours» / «363 days» مثل المرجع.
String _refDuration(int ms) {
  if (ms <= 0) return '';
  final secs = (ms / 1000).round();
  if (secs < 60) return '$secs Secs';
  final mins = secs ~/ 60;
  if (mins < 60) return '$mins mins';
  final hours = mins ~/ 60;
  if (hours < 24) return '$hours hours';
  return '${hours ~/ 24} days';
}

/// رمز الجهاز القصير مثل المرجع (١٠ خانات كبيرة).
String _refDeviceCode(String sn, String deviceId) {
  final raw = (sn.isNotEmpty ? sn : deviceId).replaceAll(
    RegExp('[^A-Za-z0-9]'),
    '',
  );
  if (raw.isEmpty) return '';
  final cut = raw.length > 10 ? raw.substring(raw.length - 10) : raw;
  return cut.toUpperCase();
}

Color _refRankNameColor(int rank) => switch (rank) {
  9 => const Color(0xFFFF7A00),
  8 => const Color(0xFFE6A800),
  7 => const Color(0xFFFF9A00),
  6 || 4 => const Color(0xFFD20000),
  5 => const Color(0xFFE20CEB),
  3 => const Color(0xFF07851C),
  2 => const Color(0xFF1408B4),
  _ => const Color(0xFF111111),
};

const TextStyle _refLogLineStyle = TextStyle(
  fontSize: 15,
  height: 1.25,
  fontWeight: FontWeight.w600,
  color: Color(0xFF3A3A3A),
);

Widget _refLogIcon(String asset) => asset == 'device'
    ? const Icon(Icons.devices, size: 15, color: Color(0xFF111111))
    : Image.asset(
        'assets/reference_icons/$asset.png',
        width: 15,
        height: 15,
        fit: BoxFit.contain,
        color: const Color(0xFF111111),
      );

/// أيقونة + نص بسطر واحد.
Widget _refLogCell(String asset, String text) => Row(
  children: [
    _refLogIcon(asset),
    const SizedBox(width: 7),
    Expanded(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _refLogLineStyle,
      ),
    ),
  ],
);

Widget _refLogName(String name, {Color color = const Color(0xFF111111)}) =>
    Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 18.5,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: color,
      ),
    );

/// إطار الصف: يسار لليمين مثل المرجع، وحجم ثابت ما يتأثر بخط الجهاز.
Widget _refLogFrame({required List<Widget> children}) =>
    MediaQuery.withNoTextScaling(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 5, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    );

/// جلسة وحدة بسجل الغرفة: دخول + خروج بنفس الحقل.
class _PresenceSession {
  _PresenceSession({required this.deviceId, required this.name});
  final String deviceId;
  String name;
  String sn = '';
  String country = '';
  String ip = '';
  int rank = 0;
  int joinAt = 0;
  int leaveAt = 0;
  /// نوع الجهاز (windows / web / android / ios) — v6.59.65.
  String platform = '';
  int get sortAt => leaveAt > 0 ? leaveAt : joinAt;
}

List<_PresenceSession> _presenceSessions(
  Iterable<Map<String, dynamic>> entries,
) {
  final sorted = entries.toList()
    ..sort((a, b) {
      final aAt = (a['at'] as num?)?.toInt() ?? 0;
      final bAt = (b['at'] as num?)?.toInt() ?? 0;
      if (aAt != bAt) return aAt.compareTo(bAt);
      if (a['type'] == b['type']) return 0;
      if (a['type'] == 'join') return -1;
      if (b['type'] == 'join') return 1;
      return 0;
    });
  final open = <(String, String), _PresenceSession>{};
  final done = <_PresenceSession>[];
  var anonymous = 0;
  for (final e in sorted) {
    final type = (e['type'] ?? '').toString();
    final at = (e['at'] as num?)?.toInt() ?? 0;
    var dev = (e['deviceId'] ?? '').toString();
    if (dev.isEmpty) dev = 'anon-${anonymous++}';
    final session = (e['sessionId'] ?? '').toString();
    final key = session.isEmpty ? (dev, (e['name'] ?? '').toString()) : ('session', session);
    void fill(_PresenceSession s) {
      final name = (e['name'] ?? '').toString();
      if (name.isNotEmpty) s.name = name;
      final sn = (e['sn'] ?? '').toString();
      if (sn.isNotEmpty) s.sn = sn;
      final country = (e['country'] ?? '').toString();
      if (country.isNotEmpty) s.country = country;
      final ip = (e['ipFingerprint'] ?? '').toString();
      if (ip.isNotEmpty) s.ip = ip;
      final rank = (e['rank'] as num?)?.toInt() ?? 0;
      if (rank > 0) s.rank = rank;
      final platform = (e['platform'] ?? '').toString();
      if (platform.isNotEmpty) s.platform = platform;
    }

    if (type == 'join') {
      final previous = open.remove(key);
      if (previous != null) done.add(previous);
      final s = _PresenceSession(deviceId: dev, name: 'عضو')..joinAt = at;
      fill(s);
      open[key] = s;
    } else {
      final s =
          open.remove(key) ?? _PresenceSession(deviceId: dev, name: 'عضو');
      fill(s);
      s.leaveAt = at;
      done.add(s);
    }
  }
  done.addAll(open.values);
  done.sort((a, b) => b.sortAt.compareTo(a.sortAt));
  return done;
}
/* ═══ صفحة لكل يوم (٢٤ ساعة) بسجل الدخول والخروج وسجل التقارير ═══
 * المستخدم: «اريد يظهر مال 24 ساعة مو كل حقل مثلا 10 ... كل حقل مال يوم».
 * الصفحة الأولى = اليوم، والثانية = أمس ... وهيج (السيرفر يحفظ ٥ أيام، والأقدم ينمسح تلقائياً). */
class _DayPage<T> {
  _DayPage(this.day, this.items);
  final DateTime day;
  final List<T> items;
}

List<_DayPage<T>> _groupByDay<T>(List<T> items, int Function(T item) atOf) {
  final pages = <_DayPage<T>>[];
  final index = <int, _DayPage<T>>{};
  for (final item in items) {
    final at = atOf(item);
    final local = at > 0
        ? DateTime.fromMillisecondsSinceEpoch(at)
        : DateTime.now();
    final day = DateTime(local.year, local.month, local.day);
    final key = day.year * 10000 + day.month * 100 + day.day;
    final page = index.putIfAbsent(key, () {
      final created = _DayPage<T>(day, <T>[]);
      pages.add(created);
      return created;
    });
    page.items.add(item);
  }
  pages.sort((a, b) => b.day.compareTo(a.day));
  if (pages.isEmpty) {
    final now = DateTime.now();
    pages.add(_DayPage<T>(DateTime(now.year, now.month, now.day), <T>[]));
  }
  return pages;
}

const _kWeekdays = <String>[
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

String _dayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inHours;
  final date = '${day.year}/${day.month.toString().padLeft(2, '0')}/'
      '${day.day.toString().padLeft(2, '0')}';
  if (diff <= 0) return 'اليوم $date';
  if (diff <= 24) return 'أمس $date';
  return '${_kWeekdays[(day.weekday - 1) % 7]} $date';
}

const _kDim = Color(0xFF696969);
const _kGreen = Color(0xFF199D82);
const _kText = Color(0xFF3A3A3A);
Color get _kPage => activeRoomTheme.pageColor;
Color get _kToolbar => activeRoomTheme.barColor;
Color get _kTitleBand => activeRoomTheme.barColor;
Color get _kAction => activeRoomTheme.actionColor;

Future<void> showRoomSettings(
  BuildContext context, {
  int initialTab = 0,
}) async {
  final client = roohClient;
  if (client == null) return;
  if (client.roomPermission('accounts', legacyFallback: client.canManageMods)) {
    client.requestAccounts();
  }
  if (client.roomPermission(
        'ban',
        legacyFallback: client.canModerate || client.canManageRoomSettings,
      ) ||
      client.roomPermission(
        'unban',
        legacyFallback: client.canModerate || client.canManageRoomSettings,
      )) {
    client.requestBans();
  }
  if (client.roomPermission(
    'stop',
    legacyFallback: client.canModerate || client.canManageRoomSettings,
  )) {
    client.requestStopped();
  }
  if (client.roomPermission(
        'logs',
        legacyFallback: client.myRank == 3 || client.canManageRoomSettings,
      ) ||
      client.roomPermission(
        'reports',
        legacyFallback: client.canManageRoomSettings || client.myRank == 3,
      )) {
    client.requestRoomLog();
  }
  final navigator = Navigator.of(context);
  // الحاسبة: اللوحة ما توكف الغرفة، فممكن تنطلب وهي مفتوحة — نسد القديمة
  // ونفتح وحدة بالقسم المطلوب (مو نسختين فوك بعض).
  final previous = _openRoomSettings;
  if (previous != null && previous.isActive) navigator.removeRoute(previous);
  final route = roohPageRoute<void>(
    // الحاسبة: نفس حجم لوحة تحكم Lgana (919×431) وحافتها البنية، والغرفة
    // ورا اللوحة تنضغط عادي (modeless) — «اكدر اضغط على العام واللوحة
    // مفتوحة».
    desktopSize: const Size(919, 431),
    desktopBorder: _DeskCp.line,
    desktopModeless: true,
    builder: (_) => _RoomSettingsPage(
      client: client,
      initialTab: initialTab == 7 ? 2 : initialTab,
    ),
  );
  _openRoomSettings = route;
  try {
    await navigator.push<void>(route);
  } finally {
    if (identical(_openRoomSettings, route)) _openRoomSettings = null;
  }
}

/// لوحة التحكم المفتوحة هسه (الحاسبة).
Route<void>? _openRoomSettings;

class _RoomSettingsPage extends StatefulWidget {
  const _RoomSettingsPage({required this.client, required this.initialTab});
  final VoiceClient client;
  final int initialTab;

  @override
  State<_RoomSettingsPage> createState() => _RoomSettingsPageState();
}

class _RoomSettingsPageState extends State<_RoomSettingsPage> {
  late int _tab;
  /* «أسحب لجوه (مو يمين أو يسار) ويحوّل مباشرةً للتبويب اللي بصفه»: نحسب
   * السحب الحقيقي (أفقي وعمودي) من أول ما تلمس لآخر نقطة، ونحوّل بس إذا
   * السحب أفقي واضح: 70 بكسل على الأقل، وأكثر من ضعف النزول. والسرعة وحدها
   * ما تحوّل بعد. */
  Offset _swipeStart = Offset.zero;
  Offset _swipeLast = Offset.zero;
  final _tabScroll = ScrollController();
  late Map<String, dynamic> _draft;
  late bool _timed;
  late int _seconds;
  late bool _cameraAllowed;
  late final ScrollController _scroll;
  late final TextEditingController _welcome;
  late final TextEditingController _note;
  late final TextEditingController _closeReason;
  late final Map<String, TextEditingController> _rankSeconds;
  int _reportsPage = 0;

  /// الحاسبة: سطر التقرير المختار (أزرق).
  Map<String, dynamic>? _selectedReport;
  final _androidColorChanges = <String, int>{};
  final _windowsColorChanges = <String, int>{};
  bool _savingWindowsColors = false;

  static const _rankLabels = <String, String>{
    'guest': 'زائر',
    'member': 'ممبر',
    'admin': 'أدمن',
    'super': 'سوبر أدمن',
    // «الوقت بس زائر وممبر وادمن وسوبر ادمن وماستر، ووقت الماستر ينطبق على
    // الروت والدعم وماستر بنت والماستر الرئيسي» — السيرفر يطبّقه عليهم.
    'master': 'ماستر',
  };

  static const _tabInfo = <int, (String, String)>{
    0: ('معلومات الغرفة', 'rm0'),
    1: ('إدارة الحسابات', 'rm1'),
    2: ('إعدادات الغرفة', 'rm2'),
    3: ('المحظورين', 'rm3'),
    4: ('الموقوفين', 'rm3'),
    5: ('سجل الغرفة', 'rm4'),
    6: ('تقارير المشرفين', 'rm5'),
  };

  bool get _canSeeLogs => widget.client.roomPermission(
    'logs',
    legacyFallback:
        widget.client.myRank == 3 || widget.client.canManageRoomSettings,
  );
  bool get _canSeeAccounts => widget.client.roomPermission(
    'accounts',
    legacyFallback: widget.client.canManageMods,
  );
  bool get _canSeeBans =>
      widget.client.roomPermission(
        'ban',
        legacyFallback: widget.client.canModerate || _canSeeLogs,
      ) ||
      widget.client.roomPermission(
        'unban',
        legacyFallback: widget.client.canModerate || _canSeeLogs,
      ) ||
      _canSeeStopped;
  bool get _canSeeStopped => widget.client.roomPermission(
    'stop',
    legacyFallback: widget.client.canModerate || _canSeeLogs,
  );
  bool get _canSeeReports =>
      widget.client.roomPermission('reports', legacyFallback: _canSeeLogs);

  /* v6.59.67: «كل الحقول إذا انحذفت صلاحياتها ما تختفي — ما يدخل عليها
   * بس يكله لا تتوفر لديك صلاحية». كل التبويبات تظهر، والضغط على تبويب
   * بلا صلاحية يطلّع التنبيه ويبقى بمكانه. */
  List<int> get _visibleTabs => const [0, 1, 2, 3, 5, 6];

  bool _tabAllowed(int tab) => switch (tab) {
    0 => true,
    1 => _canSeeAccounts,
    2 => widget.client.canManageRoomSettings,
    3 || 4 => _canSeeBans,
    5 => _canSeeLogs,
    6 => _canSeeReports,
    _ => false,
  };

  /// الحاسبة: الغرفة اللي انفتحت بيها اللوحة — إذا طلع منها (أو انطرد)
  /// اللوحة تنسد وحدها (ما تبقى مفتوحة على غرفة ثانية).
  late final String _roomAtOpen;
  bool _closing = false;

  void _watchRoom() {
    if (_closing || !mounted) return;
    // انقطاع قصير (يرجع يتصل وحده) ما يسد اللوحة — بس الطلعة من الغرفة.
    if (widget.client.wantsRoomSession &&
        widget.client.roomId == _roomAtOpen) {
      return;
    }
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) closeDesktopWindow(context);
    });
  }

  @override
  void initState() {
    super.initState();
    _roomAtOpen = widget.client.roomId;
    if (roohDesktop) widget.client.addListener(_watchRoom);
    _tab = _visibleTabs.contains(widget.initialTab) &&
            _tabAllowed(widget.initialTab)
        ? widget.initialTab
        : _visibleTabs.first;
    _scroll = ScrollController();
    _draft = Map<String, dynamic>.from(widget.client.roomSettings);
    _draft['roomColors'] =
        RoomTheme.fromSettings(_draft, forDesktop: false).toSettingsMap();
    _draft['windowsRoomColors'] = windowsRoomColors(_draft);
    final rawDurations = _draft['micSecondsByRank'];
    final durations = rawDurations is Map
        ? Map<String, dynamic>.from(rawDurations)
        : <String, dynamic>{};
    _draft['micSecondsByRank'] = durations;
    _timed = true; // المايك دائماً وقت محدد (الوضع المفتوح ملغي)
    _seconds = widget.client.micSeconds;
    _cameraAllowed = widget.client.cameraAllowed;
    _welcome = TextEditingController(text: widget.client.roomWelcome);
    _note = TextEditingController(text: widget.client.roomNote);
    _closeReason = TextEditingController(
      text: (_draft['closeReason'] ?? '').toString(),
    );
    _rankSeconds = {
      for (final rank in _rankLabels.keys)
        rank: TextEditingController(
          text: '${durations[rank] ?? widget.client.micSeconds}',
        ),
    };
  }

  @override
  void dispose() {
    widget.client.removeListener(_watchRoom);
    roomAppearance.endPreview();
    _tabScroll.dispose();
    _scroll.dispose();
    _welcome.dispose();
    _note.dispose();
    _closeReason.dispose();
    for (final controller in _rankSeconds.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _selectTab(int tab) {
    if (_tab == tab) return;
    if (!_tabAllowed(tab)) {
      unawaited(showRefNotice(context, 'لا تتوفر لديك صلاحية'));
      return;
    }
    setState(() => _tab = tab);
    if (tab == 1 && _canSeeAccounts) widget.client.requestAccounts();
    if (tab == 3 && _canSeeBans) {
      widget.client.requestBans();
      if (_canSeeStopped) widget.client.requestStopped();
    }
    if ((tab == 5 && _canSeeLogs) || (tab == 6 && _canSeeReports)) {
      widget.client.requestRoomLog();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tab != tab) return;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      if (_tabScroll.hasClients) {
        final pos = _tabScroll.position;
        final start = _visibleTabs.indexOf(tab) * (roomSettingsTabItemWidth + 3);
        final end = start + roomSettingsTabItemWidth;
        final target = start < pos.pixels ? start : end - pos.viewportDimension;
        if (start < pos.pixels || end > pos.pixels + pos.viewportDimension) {
          _tabScroll.animateTo(target.clamp(0.0, pos.maxScrollExtent).toDouble(),
              duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
        }
      }
    });
  }

  bool get _canEditMasterPermissions {
    // الدعم الفني وصاحب البرنامج أعلى رتبة (v6.59.66): يشغّلون ويطفون
    // «السماح بإضافة ماستر» و«السماح بتغيير الاعدادات» هم.
    if (widget.client.isSupport ||
        widget.client.isAppOwner ||
        widget.client.myRank >= 8) {
      return true;
    }
    final owner = (widget.client.roomSettings['masterAccount'] ?? '')
        .toString();
    return owner.isNotEmpty && widget.client.accountUser == owner;
  }

  Future<void> _saveSettings() async {
    if (_savingWindowsColors || !widget.client.canManageRoomSettings ||
        widget.client.roomId != _roomAtOpen) {
      return;
    }
    final durations = <String, int>{};
    for (final entry in _rankSeconds.entries) {
      final parsed = int.tryParse(entry.value.text.trim());
      // 0 = وقت مفتوح لهذي الرتبة.
      if (parsed != null) {
        durations[entry.key] = parsed <= 0 ? 0 : parsed.clamp(15, 6400);
      }
    }
    _draft['micSecondsByRank'] = durations;
    // خانة الزائر هي وقت الغرفة الأساسي (انشالت خانة «الزوار» المكررة).
    final guestSeconds = durations['guest'];
    if (guestSeconds != null && guestSeconds >= 15) _seconds = guestSeconds;
    _draft['closeReason'] = _closeReason.text.trim();
    final settings = Map<String, dynamic>.from(_draft)
      ..['cameraAllowed'] = _cameraAllowed
      ..remove('roomColors')
      ..remove('windowsRoomColors')
      ..['welcome'] = _welcome.text.trim();
    if (_androidColorChanges.isNotEmpty) {
      settings['roomColors'] = Map<String, int>.of(_androidColorChanges);
    }
    final windowsChanges = Map<String, int>.of(_windowsColorChanges);
    final confirmWindows = roohDesktop && windowsChanges.isNotEmpty;
    if (windowsChanges.isNotEmpty) {
      settings['windowsRoomColors'] = windowsChanges;
    }
    if (!_canEditMasterPermissions) {
      settings.remove('masterCanAddMaster');
      settings.remove('masterCanEditSettings');
    }
    settings.remove('masterAccount');
    if (confirmWindows) setState(() => _savingWindowsColors = true);
    widget.client.updateRoomSettings(settings);
    _androidColorChanges.clear();
    if (!confirmWindows) _windowsColorChanges.clear();
    roomAppearance.endPreview();
    if ((_timed ? 'timed' : 'open') != widget.client.micMode ||
        _seconds != widget.client.micSeconds) {
      widget.client.setMicMode(
        mode: _timed ? 'timed' : 'open',
        seconds: _seconds,
      );
    }
    if (_note.text.trim() != widget.client.roomNote) {
      widget.client.setRoomStyle(
        photo: widget.client.roomPhoto,
        note: _note.text.trim(),
        welcome: _welcome.text.trim(),
      );
    }
    if (confirmWindows) {
      // Wait for authoritative room settings, never store a local-only palette.
      // Keep unsaved edits available for retry if an older server ignores them.
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (mounted &&
          widget.client.roomId == _roomAtOpen &&
          widget.client.joined &&
          !windowsRoomColorsConfirmed(widget.client.roomSettings, windowsChanges) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (!mounted) return;
      final saved = widget.client.roomId == _roomAtOpen &&
          widget.client.joined &&
          windowsRoomColorsConfirmed(widget.client.roomSettings, windowsChanges);
      setState(() {
        _savingWindowsColors = false;
        if (saved) {
          for (final entry in windowsChanges.entries) {
            if (_windowsColorChanges[entry.key] == entry.value) {
              _windowsColorChanges.remove(entry.key);
            }
          }
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved
            ? 'تم حفظ ألوان ويندوز'
            : 'لم يؤكد السيرفر حفظ ألوان ويندوز. حاول مرة أخرى بعد تحديث السيرفر.'),
        duration: const Duration(seconds: 3),
      ));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إرسال طلب حفظ إعدادات الغرفة'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  /* ═══ لوحة التحكم بالحاسبة (الصور 68، 70، Capture10، Capture14) ═══
   * نافذة 919×431 مثل Lgana: فوك «لوحة التحكم» والتصغير والاغلاق، وتحته
   * شريط «Gm3aTna» يمين. يسار القائمة الجانبية (عام، ادارة الاعضاء،
   * اعدادات الغرفة، المحظورين، سجل الخروج، تقارير المشرفين — بلا النسخ
   * الاحتياطي) والمختار بين خطين أبيض، ويمين القسم المختار. */
  static const _desktopLabels = <int, String>{
    0: 'عام',
    1: 'ادارة الاعضاء',
    2: 'اعدادات الغرفة',
    3: 'المحظورين',
    4: 'الموقوفين',
    5: 'سجل الخروج',
    6: 'تقارير المشرفين',
  };

  static String _desktopIcon(int tab) => switch (tab) {
    0 => 'cp_home',
    1 => 'cp_members',
    2 => 'cp_settings',
    3 || 4 => 'cp_bans',
    5 => 'cp_log',
    _ => 'cp_reports',
  };

  Widget _desktopBuild() {
    final cp = _DeskCp.current();
    return AnimatedBuilder(
      animation: widget.client,
      builder: (context, _) => Material(
        color: cp.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CpTitleBar(cp: cp, title: 'لوحة التحكم'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 6, 6),
                child: Container(
                  decoration: BoxDecoration(
                    color: cp.inner,
                    border: Border.all(color: _DeskCp.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 24,
                        decoration: BoxDecoration(
                          color: cp.bar,
                          border: const Border(
                            bottom: BorderSide(color: _DeskCp.line),
                          ),
                        ),
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: Text(
                          'Gm3aTna',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _cpInk(cp.bar),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 4, 6, 6),
                          child: Row(
                            textDirection: TextDirection.ltr,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                width: 176,
                                decoration: BoxDecoration(
                                  border: Border.all(color: _DeskCp.line),
                                ),
                                child: ListView(
                                  padding: const EdgeInsets.only(top: 3),
                                  children: [
                                    for (final tab in _visibleTabs)
                                      _desktopSideItem(cp, tab),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _DeskCp.page,
                                    border: Border.all(color: _DeskCp.line),
                                  ),
                                  child: KeyedSubtree(
                                    key: ValueKey(_tab),
                                    child: _tab == 2
                                        ? Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Expanded(child: _pageBody()),
                                              _desktopSaveBar(cp),
                                            ],
                                          )
                                        : _pageBody(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// قسم بالقائمة الجانبية: أيقونة دائرية بهالة والاسم يمينها (44 طول).
  Widget _desktopSideItem(_DeskCp cp, int tab) {
    final selected = _tab == tab;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectTab(tab),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: selected ? cp.selected : null,
            border: selected
                ? const Border(
                    top: BorderSide(color: Colors.white),
                    bottom: BorderSide(color: Colors.white),
                  )
                : null,
          ),
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              _cpIcon(_desktopIcon(tab)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _desktopLabels[tab] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.left,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontSize: 12.5, color: _cpInk(cp.inner)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// «عام» (الصورة 68): شريط «معلومات الغرفة» وسطور «الاسم : القيمة»، وتحته
  /// «عدد الحسابات» بألوان الرتب. كل سطر 21 والكلام يبدي من اليسار.
  Widget _desktopInfo() {
    final room = _roomSummary;
    final name = (room['name'] ?? widget.client.roomName).toString();
    final owner =
        (widget.client.roomSettings['ownerDisplayName'] ??
                room['ownerDisplayName'] ??
                '')
            .toString()
            .trim();
    final capacity =
        (room['capacity'] ?? room['cap'] ?? room['maxMembers'] ?? 0).toString();
    final rawLimits =
        room['accountLimits'] ?? widget.client.roomSettings['accountLimits'];
    final limits = rawLimits is Map
        ? Map<String, dynamic>.from(rawLimits)
        : <String, dynamic>{};
    Widget band(String title) => Container(
      height: 21,
      color: _DeskCp.band,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 12),
      child: Text(
        title,
        textDirection: TextDirection.rtl,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFF2E2E2E),
        ),
      ),
    );
    Widget row(String label, String value, {Color color = _DeskCp.ink}) =>
        SizedBox(
          height: 21,
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              const SizedBox(width: 12),
              SizedBox(
                width: 99,
                child: Text(
                  '$label :',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  textAlign: TextAlign.left,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: color),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.left,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: color),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        );
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.only(top: 5, bottom: 10),
      children: [
        band('معلومات الغرفة'),
        const SizedBox(height: 1),
        row('اسم الغرفة', name),
        row('مالك الغرفة', owner.isEmpty ? '—' : owner),
        row('سعة الغرفة', capacity == '0' ? 'غير محددة' : capacity),
        row('المتصلين', '${widget.client.members.length}'),
        row('تاريخ الانتهاء', _expiryLabel(room['expiresAt'])),
        const SizedBox(height: 8),
        band('عدد الحسابات'),
        const SizedBox(height: 1),
        row('ممبر', '${limits['member'] ?? 40}', color: _kCpMemberColor),
        row('أدمن', '${limits['admin'] ?? 30}', color: _kCpAdminColor),
        row('سوبر أدمن', '${limits['super'] ?? 20}', color: _kCpSuperColor),
        row('ماستر', '${limits['master'] ?? 25}', color: _kCpMasterColor),
      ],
    );
  }

  /// تحت «اعدادات الغرفة» (Capture5): «حفظ الاعدادات» يمين بأيقونة صح.
  Widget _desktopSaveBar(_DeskCp cp) => _cpBottomBar(
    cp,
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        const Spacer(),
        _cpButton(cp, 'cp_save',
            _savingWindowsColors ? 'جاري الحفظ...' : 'حفظ الاعدادات',
            _savingWindowsColors ? null : _saveSettings),
        const SizedBox(width: 20),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (roohDesktop) return _desktopBuild();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: AnimatedBuilder(
        animation: widget.client,
        builder: (context, _) => Scaffold(
          backgroundColor: _kPage,
          body: SafeArea(
            child: Column(
              children: [
                _header(),
                Container(
                  height: 28,
                  width: double.infinity,
                  color: _kTitleBand,
                  alignment: Alignment.center,
                  child: Text(
                    _tabInfo[_tab]?.$1 ?? 'إعدادات الغرفة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: roomSettingsLabelFontSize,
                      color: activeRoomTheme.barTextColor,
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (d) => _swipeStart = _swipeLast = d.globalPosition,
                    onHorizontalDragUpdate: (d) => _swipeLast = d.globalPosition,
                    onHorizontalDragEnd: (_) {
                      final dx = _swipeLast.dx - _swipeStart.dx;
                      final dy = (_swipeLast.dy - _swipeStart.dy).abs();
                      if (dx.abs() < 70 || dx.abs() < dy * 2) return;
                      final tabs = _visibleTabs;
                      final next = tabs.indexOf(_tab) + (dx < 0 ? 1 : -1);
                      if (next >= 0 && next < tabs.length) _selectTab(tabs[next]);
                    },
                    child: KeyedSubtree(key: ValueKey(_tab), child: _pageBody()),
                  ),
                ),
                if (_tab == 2) _saveBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final tabs = _visibleTabs;
    return Container(
      height: roomSettingsTabBarHeight,
      color: _kToolbar,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          SizedBox(
            width: 36,
            height: roomSettingsTabBarHeight,
            child: InkWell(
              onTap: () => Navigator.of(context).maybePop(),
              child: Center(
                child: Image.asset(
                  'assets/settings_icons/back.png',
                  width: 30,
                  height: 30,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),
          Container(
            width: 1,
            height: roomSettingsTabBarHeight - 8,
            color: const Color(0xFFD1D1D1),
          ),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ListView.separated(
                controller: _tabScroll,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: tabs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 3),
                itemBuilder: (context, index) {
                  final tab = tabs[index];
                  final info = _tabInfo[tab]!;
                  final selected = _tab == tab;
                  final asset = _tabIconAsset(tab, selected);
                  return Tooltip(
                    message: info.$1,
                    child: InkWell(
                      onTap: () => _selectTab(tab),
                      child: SizedBox(
                        width: roomSettingsTabItemWidth,
                        height: roomSettingsTabBarHeight,
                        child: Center(
                          child: Image.asset(
                            'assets/settings_icons/$asset',
                            width: roomSettingsTabIconSize,
                            height: roomSettingsTabIconSize,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _tabIconAsset(int tab, bool selected) => switch (tab) {
    0 => selected ? 'rm0.png' : 'rm0s.png',
    1 => selected ? 'rm1.png' : 'rm1s.png',
    2 => selected ? 'rm2.png' : 'rm2s.png',
    3 => selected ? 'rm3.png' : 'rm3s.png',
    5 => selected ? 'rm4.png' : 'rm4s.png',
    6 => selected ? 'rm5.png' : 'rm5s.png',
    _ => 'room.png',
  };

  Widget _pageBody() {
    switch (_tab) {
      case 0:
        return roohDesktop ? _desktopInfo() : _roomInfo();
      case 1:
        return _AccountsTab(client: widget.client, scroll: _scroll);
      case 2:
        return _settingsForm();
      case 3:
        return _BansTab(client: widget.client, scroll: _scroll);
      case 4:
        return _StoppedTab(client: widget.client, scroll: _scroll);
      case 5:
        return _LogTab(client: widget.client, scroll: _scroll);
      case 6:
        return _reportsTab();
      default:
        return const Center(child: Text('القسم غير متاح'));
    }
  }

  Map<String, dynamic> get _roomSummary {
    for (final room in widget.client.rooms) {
      if ((room['id'] ?? '').toString() == widget.client.roomId) return room;
    }
    return <String, dynamic>{};
  }

  Widget _roomInfo() {
    final room = _roomSummary;
    final name = (room['name'] ?? widget.client.roomName).toString();
    final ownerDisplayName =
        (widget.client.roomSettings['ownerDisplayName'] ??
                room['ownerDisplayName'] ??
                '')
            .toString()
            .trim();
    final owner = ownerDisplayName;
    final capacity =
        (room['capacity'] ?? room['cap'] ?? room['maxMembers'] ?? 0).toString();
    final rawLimits =
        room['accountLimits'] ?? widget.client.roomSettings['accountLimits'];
    final limits = rawLimits is Map
        ? Map<String, dynamic>.from(rawLimits)
        : <String, dynamic>{};
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
      children: [
        _infoHeading('تفاصيل الغرفة'),
        _infoEntry('اسم الغرفة', name),
        _infoEntry('مالك الغرفة', owner.isEmpty ? '—' : owner),
        _infoEntry('سعة الغرفة', capacity == '0' ? 'غير محددة' : capacity),
        _infoEntry(
          'تاريخ الانتهاء',
          _expiryLabel(room['expiresAt']),
          divider: false,
        ),
        const SizedBox(height: 12),
        _infoHeading('حد الحسابات'),
        const SizedBox(height: 10),
        _infoLimit(
          'ممبر',
          '${limits['member'] ?? 40}',
          const Color(0xFF9142A8),
        ),
        _infoLimit('أدمن', '${limits['admin'] ?? 30}', const Color(0xFF1712AE)),
        _infoLimit(
          'سوبر أدمن',
          '${limits['super'] ?? 20}',
          const Color(0xFF168A13),
        ),
        _infoLimit(
          'ماستر إضافي',
          '${limits['master'] ?? 25}',
          const Color(0xFFCB0808),
        ),
      ],
    );
  }

  Widget _infoHeading(String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        title,
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: roohDesktop ? 13 : 16,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF656565),
        ),
      ),
      const SizedBox(height: 2),
      const Divider(height: 1, thickness: 1, color: Color(0xFF777777)),
    ],
  );

  /// الحاسبة (الصورة 68): «الاسم : القيمة» بسطر واحد صغير.
  Widget _infoEntry(String label, String value, {bool divider = true}) =>
      roohDesktop
      ? Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              SizedBox(
                width: 120,
                child: Text(
                  '$label :',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF777777)),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF333333),
                  ),
                ),
              ),
            ],
          ),
        )
      : Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 9, 5, 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF999999),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF656565),
                  ),
                ),
              ],
            ),
          ),
          if (divider)
            const Divider(height: 1, thickness: 1, color: Color(0xFFD0D0D0)),
        ],
      );

  Widget _infoLimit(String label, String value, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.max,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
        Text(' : ', style: TextStyle(fontSize: 16, color: color)),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _flatGroup(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
          child: Text(
            title,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: roomSettingsSectionTitleFontSize,
              color: _kDim,
            ),
          ),
        ),
        const Divider(height: 1, thickness: 1, color: Color(0xFF7A7A7A)),
        ...children,
      ],
    ),
  );

  String _expiryLabel(Object? value) {
    DateTime? expires;
    if (value is num) {
      if (value <= 0) return 'Forever';
      expires = DateTime.fromMillisecondsSinceEpoch(value.toInt());
    } else {
      final raw = int.tryParse('$value');
      if (raw != null && raw > 0) {
        expires = DateTime.fromMillisecondsSinceEpoch(raw);
      } else if (value != null) {
        expires = DateTime.tryParse(value.toString());
      }
    }
    if (expires == null) return 'Forever';
    final remaining = expires.difference(DateTime.now());
    if (remaining.isNegative) return 'Expired';
    final days = remaining.inHours / 24;
    if (days >= 1) return '${days.ceil()} days';
    if (remaining.inHours >= 1) return '${remaining.inHours} hours';
    return '${remaining.inMinutes.clamp(1, 59)} mins';
  }

  /// الحاسبة (الصور Capture و Capture5–9): «اعدادات الغرفة» بتبويبات
  /// صغيرة فوك: تصميم الغرفة، التحدث، الكاميرا، الرسائل الخاصة، خيارات
  /// متقدمة. الهاتف نفس القائمة الطويلة.
  int _settingsSubTab = 0;

  Widget _settingsForm() {
    // الحاسبة لها شكل لقانا بالتبويبات (تحت)، والمجاميع هنا للهاتف بس.
    if (roohDesktop) return _desktopSettingsForm();
    final basic = _flatGroup('البيانات الأساسية', [
      _fieldLabel('عنوان الغرفة'),
      Container(
        color: activeRoomTheme.chatColor,
        padding: const EdgeInsets.all(5),
        child: Text(
          widget.client.roomName,
          textAlign: TextAlign.right,
          style: const TextStyle(
            fontSize: roomSettingsLabelFontSize,
            color: _kText,
          ),
        ),
      ),
      _fieldLabel('رسالة الترحيب'),
      TextField(
        controller: _welcome,
        minLines: 2,
        maxLines: 8,
        maxLength: 1000,
        textAlign: TextAlign.right,
        decoration: _dec('').copyWith(counterText: ''),
      ),
    ]);
    final talk = _flatGroup('التحدث', [
      _fieldLabel('من يستطيع التحدث'),
      _policyOptions('talkPolicy', const [
        ('everyone', 'الجميع'),
        ('registered', 'الأعضاء والمشرفين فقط'),
        ('moderators', 'المشرفين فقط'),
        ('none', 'لا أحد'),
      ]),
      _fieldLabel('مدة التحدث'),
      const Padding(
        padding: EdgeInsets.only(bottom: 2),
        child: Text(
          'بالثواني — اكتب 0 حتى يصير الوقت مفتوح',
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: 12, color: _kDim),
        ),
      ),
      for (final entry in _rankLabels.entries)
        _rankDurationRow(entry.key, entry.value),
    ]);
    final camera = _flatGroup('الكاميرا', [
      _fieldLabel('من يستطيع بث الكاميرا'),
      _policyOptions('cameraPolicy', const [
        ('everyone', 'الجميع'),
        ('registered', 'الأعضاء والمشرفين فقط'),
        ('moderators', 'المشرفين فقط'),
        ('none', 'لا أحد'),
      ]),
    ]);
    final dm = _flatGroup('الرسائل الخاصة', [
      _fieldLabel('من يستطيع بدأ محادثة خاصة'),
      _policyOptions('dmPolicy', const [
        ('everyone', 'الجميع'),
        ('registered', 'الأعضاء والمشرفين فقط'),
        ('moderators', 'المشرفين فقط'),
        ('none', 'لا أحد'),
      ]),
    ]);
    final design = _flatGroup('ألوان وتصميم الغرفة', [
      _fieldLabel('ألوان الأندرويد والويندوز بشكل مستقل'),
      TextButton.icon(
        onPressed: () => _chooseRoomDesign(desktop: true),
        icon: const Icon(Icons.desktop_windows),
        label: const Text('ألوان ويندوز'),
      ),
      _fieldLabel('ألوان أندرويد'),
      InkWell(
        onTap: () => _chooseRoomDesign(),
        child: Container(
          height: 48,
          color: RoomTheme.fromSettings(_draft, forDesktop: false).barColor,
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              const SizedBox(width: 5),
              Image.asset(
                'assets/room_icons/users.png',
                width: 24,
                height: 24,
              ),
              const SizedBox(width: 6),
              Image.asset(
                'assets/room_icons/mute_open.png',
                width: 24,
                height: 24,
              ),
              Expanded(
                child: Text(
                  'Mic Free\n--:--',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: activeRoomTheme.barTextColor,
                    fontSize: roomSettingsLabelFontSize,
                  ),
                ),
              ),
              Image.asset(
                'assets/room_icons/private_chat.png',
                width: 24,
                height: 24,
              ),
              const SizedBox(width: 6),
              Image.asset(
                'assets/room_icons/menu.png',
                width: 24,
                height: 24,
              ),
              const SizedBox(width: 5),
            ],
          ),
        ),
      ),
    ]);
    final advanced = _flatGroup('خيارات متقدمة', [
      _fieldLabel('قفل الغرفة'),
      _policyOptions('closeMode', const [
        ('open', 'مفتوح'),
        ('staff', 'للأعضاء والمشرفين فقط'),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: TextField(
          controller: _closeReason,
          maxLength: 140,
          textAlign: TextAlign.right,
          decoration: _dec('سبب الاغلاق').copyWith(counterText: ''),
        ),
      ),
      _radioRow(
        'بوابة دخول',
        _draft['closeMode'] == 'entry',
        () => setState(() => _draft['closeMode'] = 'entry'),
      ),
      _fieldLabel('الصور'),
      _toggleRow(
        'السماح بإرسال الصور على النص العام',
        _draft['allowImages'] != false,
        (v) => setState(() => _draft['allowImages'] = v),
      ),
    ]);
    final master = _flatGroup('صلاحيات الماستر', [
      _toggleRow(
        'السماح بإضافة أسماء ماستر',
        _draft['masterCanAddMaster'] != false,
        _canEditMasterPermissions
            ? (v) => setState(() => _draft['masterCanAddMaster'] = v)
            : null,
      ),
      _toggleRow(
        'السماح لأسماء الماستر بتغيير الإعدادات',
        _draft['masterCanEditSettings'] != false,
        _canEditMasterPermissions
            ? (v) => setState(() => _draft['masterCanEditSettings'] = v)
            : null,
      ),
    ]);
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(10, 5, 10, 13),
      children: [basic, talk, camera, dm, design, advanced, master],
    );
  }

  /* ═══ اعدادات الغرفة بالحاسبة (الصور Capture و Capture5–9) ═══
   * تبويبات بأيقوناتها من اليسار على شريط بلون الغرفة (المختار فاتح فوك
   * ووردي جوه، والباقي بالعكس)، تحتها شريط عنوان القسم، والمحتوى أبيض:
   * تصميم الغرفة، التحدث، الكاميرا، السمايلات، الرسائل الخاصة، خيارات
   * متقدمة — كل قسم بنفس ترتيب صورته. */
  Widget _desktopSettingsForm() {
    final cp = _DeskCp.current();
    final tabs = <(String, Widget)>[
      (
        'تصميم الغرفة',
        const Icon(Icons.category, size: 20, color: Color(0xFFC2185B)),
      ),
      (
        'التحدث',
        const Icon(Icons.volume_up, size: 20, color: Color(0xFF7FA526)),
      ),
      ('الكاميرا', const Icon(Icons.camera, size: 20, color: Color(0xFF1F8FC4))),
      (
        'السمايلات',
        Image.asset(
          'assets/room_icons/emoji.png',
          width: 20,
          height: 20,
          filterQuality: FilterQuality.medium,
        ),
      ),
      (
        'الرسائل الخاصة',
        const Icon(Icons.sms, size: 20, color: Color(0xFF8DB51E)),
      ),
      (
        'خيارات متقدمة',
        const Icon(Icons.settings, size: 20, color: Color(0xFF2B86C1)),
      ),
    ];
    final selected = _settingsSubTab.clamp(0, tabs.length - 1).toInt();
    final Widget page = switch (selected) {
      0 => _deskDesignTab(),
      1 => _deskTalkTab(),
      2 => _deskCameraTab(),
      3 => _deskSmileysTab(),
      4 => _deskDmTab(),
      _ => _deskAdvancedTab(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 32,
          decoration: BoxDecoration(
            color: cp.bar,
            border: const Border(bottom: BorderSide(color: _DeskCp.line)),
          ),
          alignment: Alignment.bottomLeft,
          child: Row(
            textDirection: TextDirection.ltr,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < tabs.length; i++)
                _deskSubTab(
                  cp,
                  tabs[i].$1,
                  tabs[i].$2,
                  i == selected,
                  () {
                    setState(() => _settingsSubTab = i);
                    if (_scroll.positions.length == 1) _scroll.jumpTo(0);
                  },
                ),
            ],
          ),
        ),
        Container(
          height: 24,
          decoration: BoxDecoration(
            color: cp.bar,
            border: const Border(bottom: BorderSide(color: _DeskCp.line)),
          ),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 15),
          child: Text(
            tabs[selected].$1,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _cpInk(cp.bar),
            ),
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: Colors.white,
            child: SingleChildScrollView(
              controller: _scroll,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: page,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// تبويب فوك اعدادات الغرفة: المختار من الأبيض فوك للوردي جوه، والباقي
  /// بالعكس (بالبكسل من الصور).
  Widget _deskSubTab(
    _DeskCp cp,
    String label,
    Widget icon,
    bool selected,
    VoidCallback onTap,
  ) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected
                ? [
                    Color.lerp(cp.bar, Colors.white, 0.88)!,
                    Color.lerp(cp.bar, Colors.white, 0.05)!,
                  ]
                : [
                    Color.lerp(cp.bar, Colors.white, 0.08)!,
                    Color.lerp(cp.bar, Colors.white, 0.92)!,
                  ],
          ),
          border: Border(
            right: BorderSide(color: Color.lerp(cp.bar, Colors.white, 0.55)!),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            icon,
            const SizedBox(width: 5),
            Text(
              label,
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 12, color: _DeskCp.ink),
            ),
          ],
        ),
      ),
    ),
  );

  /// عنوان مجموعة (عريض) مثل «يستطيع التحدث».
  Widget _deskHeading(String text) => Text(
    text,
    textDirection: TextDirection.rtl,
    style: const TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w800,
      color: Color(0xFF1E1E1E),
    ),
  );

  /// زر اختيار دائري مثل ويندوز (13) والكلام يمينه.
  Widget _deskRadio(String label, bool selected, VoidCallback? onTap) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 20,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              Container(
                width: 13,
                height: 13,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(
                    color: onTap == null
                        ? const Color(0xFFBCBCBC)
                        : const Color(0xFF333333),
                  ),
                ),
                child: selected
                    ? Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF222222),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                textDirection: TextDirection.rtl,
                style: const TextStyle(fontSize: 12, color: _DeskCp.ink),
              ),
            ],
          ),
        ),
      );

  /// الخط الرمادي العمودي بين عمودين.
  Widget _deskVLine(double height) =>
      Container(width: 1, height: height, color: const Color(0xFFC8C8C8));

  /// اختيارات «من يستطيع» (الجميع، الاعضاء والمشرفين فقط، المشرفين فقط،
  /// غير مفعل).
  Widget _deskPolicyRadios(String key, String noneLabel) {
    final value = (_draft[key] ?? 'everyone').toString();
    Widget option(String option, String label) => _deskRadio(
      label,
      value == option,
      () => setState(() => _draft[key] = option),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        option('everyone', 'الجميع'),
        option('registered', 'الاعضاء والمشرفين فقط'),
        option('moderators', 'المشرفين فقط'),
        option('none', noneLabel),
      ],
    );
  }

  /// مربع تأشير لإعداد نعم/لا بالغرفة.
  Widget _deskToggle(String label, String key, {bool inverted = false}) {
    final on = inverted ? _draft[key] == false : _draft[key] == true;
    return _cpCheckRow(
      label,
      on,
      () => setState(() => _draft[key] = inverted ? on : !on),
    );
  }

  /// «تصميم الغرفة» (Capture): يسار لون الغرفة وعنوانها ورسالة الترحيب،
  /// ويمين شكل الغرفة بالحاسبة وشريط الهاتف (الضغط عليهم يغيّر اللون).
  Widget _deskDesignTab() {
    final theme = RoomTheme.fromSettings(_draft);
    final bar = theme.barColor;
    const label = TextStyle(fontSize: 12, color: _DeskCp.ink);
    const boxBorder = Color(0xFF828282);
    return Row(
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 330,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 0, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    const SizedBox(
                      width: 84,
                      child: Text(
                        'لون ويندوز:',
                        textDirection: TextDirection.ltr,
                        style: label,
                      ),
                    ),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _chooseRoomDesign(),
                        child: Container(
                          width: 40,
                          height: 18,
                          decoration: BoxDecoration(
                            color: bar,
                            border: Border.all(color: const Color(0xFF6E6E6E)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => _chooseRoomDesign(desktop: true),
                  icon: const Icon(Icons.palette, size: 18),
                  label: const Text('ألوان ويندوز (الإطار والخط والكتابة)'),
                ),
                TextButton.icon(
                  onPressed: () => _chooseRoomDesign(desktop: false),
                  icon: const Icon(Icons.phone_android, size: 18),
                  label: const Text('ألوان أندرويد'),
                ),
                const SizedBox(height: 8),
                const Text('عنوان الغرفة', textDirection: TextDirection.rtl, style: label),
                const SizedBox(height: 3),
                Container(
                  height: 20,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: boxBorder),
                  ),
                  child: Text(
                    widget.client.roomName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: label,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('رسالة الترحيب', textDirection: TextDirection.rtl, style: label),
                const SizedBox(height: 3),
                Container(
                  height: 98,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: boxBorder),
                  ),
                  child: TextField(
                    controller: _welcome,
                    maxLines: null,
                    expands: true,
                    maxLength: 1000,
                    textAlign: TextAlign.left,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(fontSize: 12.5, color: _DeskCp.ink),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      counterText: '',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.all(5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _chooseRoomDesign(),
                    child: _appearancePreview(true),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('معاينة أندرويد', style: label),
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: () => _chooseRoomDesign(desktop: false),
                  child: _appearancePreview(false),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _appearancePreview(bool desktop) {
    final t = RoomTheme.fromSettings(_draft, forDesktop: desktop);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: t.frameColor ?? t.barColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: t.barColor,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Text('Gm3tna.Chat — ${widget.client.roomName}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.barTextColor, fontWeight: FontWeight.w700)),
            ),
          ),
          ColoredBox(
            color: t.chatColor,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('أهلاً وسهلاً بكم في جمعتنا',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.chatTextColor ?? Colors.black)),
            ),
          ),
          ColoredBox(
            color: t.barColor,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: ColoredBox(
                color: t.composerColor ?? Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Text('اكتب رسالة...', style: TextStyle(
                    color: t.composerTextColor ?? Colors.black)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// «التحدث» (Capture5): يسار «يستطيع التحدث»، وبعد الخط «وقت التحدث» لكل
  /// رتبة بمربع رقم صغير (0 = وقت مفتوح).
  Widget _deskTalkTab() {
    const labels = <String, String>{
      'guest': 'الزوار',
      'member': 'ممبر',
      'admin': 'أدمن',
      'super': 'سوبر أدمن',
      'master': 'ماستر',
    };
    return Row(
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 231,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 10, 0, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _deskHeading('يستطيع التحدث'),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: _deskPolicyRadios('talkPolicy', 'التحدث غير مفعل'),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _deskVLine(116),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _deskHeading('وقت التحدث'),
                const SizedBox(height: 4),
                for (final entry in labels.entries)
                  SizedBox(
                    height: 21,
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        const SizedBox(width: 20),
                        SizedBox(
                          width: 96,
                          child: Text(
                            '${entry.value} :',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 12,
                              color: entry.key == 'guest'
                                  ? _DeskCp.ink
                                  : _accountRankColor(entry.key),
                            ),
                          ),
                        ),
                        Container(
                          width: 42,
                          height: 19,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFF4A4A4A)),
                          ),
                          child: TextField(
                            controller: _rankSeconds[entry.key],
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            textAlignVertical: TextAlignVertical.center,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.1,
                              color: _DeskCp.ink,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// «الكاميرا» (Capture6): «يستطيع ارسال الكاميرا». («جودة الكاميرا»
  /// انشالت بطلب المستخدم.)
  Widget _deskCameraTab() => Padding(
    padding: const EdgeInsets.fromLTRB(15, 10, 8, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _deskHeading('يستطيع ارسال الكاميرا'),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(left: 14),
          child: _deskPolicyRadios('cameraPolicy', 'الكاميرا غير مفعلة'),
        ),
      ],
    ),
  );

  /// «السمايلات» (Capture7).
  Widget _deskSmileysTab() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _deskHeading('اختيار مجموعة السمايلات'),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(left: 27),
          child: _deskToggle('السمايلات غير مفعلة', 'smileysDisabled'),
        ),
      ],
    ),
  );

  /// «الرسائل الخاصة» (Capture8).
  Widget _deskDmTab() => Padding(
    padding: const EdgeInsets.fromLTRB(15, 10, 8, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _deskHeading('يستطيع ارسال رسائل خاصة'),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 14),
          child: _deskPolicyRadios('dmPolicy', 'الرسائل الخاصة غير مفعلة'),
        ),
      ],
    ),
  );

  /// «خيارات متقدمة» (Capture9): يسار «صلاحيات اسماء الماستر»، ويمين «قفل
  /// الغرفة» (مفتوح، الاعضاء والمشرفين فقط، السبب، بوابة دخول)، وتحت يسار
  /// «الغاء الصور في المحادثات». («الغاء ايقونات الدخول» و«الغاء عناوين
  /// المواقع» انشالوا بطلب المستخدم.)
  Widget _deskAdvancedTab() {
    final closeMode = (_draft['closeMode'] ?? 'open').toString();
    final masterEditable = _canEditMasterPermissions;
    Widget closeOption(String value, String label) => _deskRadio(
      label,
      closeMode == value,
      () => setState(() => _draft['closeMode'] = value),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 168,
          child: Row(
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 243,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 8, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _deskHeading('صلاحيات اسماء الماستر'),
                      const SizedBox(height: 13),
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _cpCheckRow(
                              'السماح باضافة اسماء ماستر',
                              _draft['masterCanAddMaster'] != false,
                              masterEditable
                                  ? () => setState(
                                      () => _draft['masterCanAddMaster'] =
                                          _draft['masterCanAddMaster'] == false,
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 7),
                            _cpCheckRow(
                              'السماح بتغيير الاعدادات',
                              _draft['masterCanEditSettings'] != false,
                              masterEditable
                                  ? () => setState(
                                      () => _draft['masterCanEditSettings'] =
                                          _draft['masterCanEditSettings'] == false,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: _deskVLine(110),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(26, 10, 8, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _deskHeading('قفل الغرفة'),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(left: 11),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            closeOption('open', 'مفتوح'),
                            closeOption('staff', 'الاعضاء والمشرفين فقط'),
                            const SizedBox(height: 6),
                            Row(
                              textDirection: TextDirection.ltr,
                              children: [
                                const SizedBox(
                                  width: 52,
                                  child: Text(
                                    'السبب :',
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _DeskCp.ink,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 222,
                                  child: _CpField(controller: _closeReason),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            closeOption('entry', 'بوابة دخول'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(30, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _deskToggle('الغاء الصور في المحادثات', 'allowImages', inverted: true),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _chooseRoomDesign({bool? desktop}) async {
    var windows = desktop ?? roohDesktop;
    var field = 'bar';
    const windowsLabels = <String, String>{
      'frame': 'لون الإطار',
      'bar': 'لون الأشرطة والواجهة',
      'uiText': 'لون خط الواجهة',
      'chat': 'خلفية المحادثة',
      'chatText': 'لون نص المحادثة الافتراضي',
      'composer': 'خلفية شريط الكتابة',
      'composerText': 'لون خط الكتابة الافتراضي',
    };
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final labels = windows ? windowsLabels : const {'bar': 'لون أشرطة أندرويد'};
          final colors = windows
              ? windowsRoomColors(_draft)
              : RoomTheme.fromSettings(_draft, forDesktop: false).toSettingsMap();
          return AlertDialog(
            backgroundColor: Colors.white,
            title: const Text('ألوان الغرفة لكل نسخة'),
            content: SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Windows'),
                          selected: windows,
                          onSelected: (_) => update(() { windows = true; field = 'bar'; }),
                        ),
                        ChoiceChip(
                          label: const Text('Android'),
                          selected: !windows,
                          onSelected: (_) => update(() { windows = false; field = 'bar'; }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _appearancePreview(windows),
                    const SizedBox(height: 8),
                    for (final entry in labels.entries)
                      InkWell(
                        onTap: () => update(() => field = entry.key),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(field == entry.key ? Icons.radio_button_checked : Icons.radio_button_off, size: 18),
                              const SizedBox(width: 8),
                              Expanded(child: Text(entry.value)),
                              Container(width: 28, height: 20,
                                decoration: BoxDecoration(
                                  color: Color(colors[entry.key]!),
                                  border: Border.all(color: Colors.grey))),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: ColorWheelPicker(
                        key: ValueKey('$windows:$field'),
                        initial: Color(colors[field]!),
                        size: 210,
                        showPalette: true,
                        onChanged: (color) {
                          if (!mounted) return;
                          final value = color.withValues(alpha: 1).toARGB32();
                          final target = windows ? 'windowsRoomColors' : 'roomColors';
                          setState(() {
                            final next = Map<String, int>.of(windows
                              ? windowsRoomColors(_draft)
                              : RoomTheme.fromSettings(_draft, forDesktop: false).toSettingsMap());
                            next[field] = value;
                            _draft[target] = next;
                            (windows ? _windowsColorChanges : _androidColorChanges)[field] = value;
                          });
                          update(() {});
                        },
                      ),
                    ),
                    const Text('اختر ألواناً متباينة حتى تظل الكتابة واضحة. ألوان المستخدم الخاصة تبقى كما هي.',
                      style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('تم'),
              ),
            ],
          );
        },
      ),
    );
  }


  Widget _fieldLabel(String label) => Padding(
    padding: const EdgeInsets.only(top: 5, bottom: 2),
    child: Text(
      label,
      textAlign: TextAlign.right,
      style: const TextStyle(
        fontSize: roomSettingsLabelFontSize,
        color: _kDim,
        fontWeight: FontWeight.normal,
      ),
    ),
  );

  Widget _policyOptions(String key, List<(String, String)> options) {
    final value = (_draft[key] ?? options.first.$1).toString();
    return Column(
      children: [
        for (final option in options)
          _radioOption(
            option.$2,
            value == option.$1,
            () => setState(() => _draft[key] = option.$1),
            iconAsset: _policyIconAsset(option.$1),
          ),
      ],
    );
  }

  String _policyIconAsset(String option) => switch (option) {
    'everyone' => 'users.png',
    'registered' => 'member.png',
    'moderators' => 'admin.png',
    'none' => 'ban.png',
    _ => 'settings.png',
  };

  Widget _radioOption(
    String label,
    bool selected,
    VoidCallback onTap, {
    String? iconAsset,
  }) => InkWell(
    onTap: onTap,
    child: Directionality(
      textDirection: roohUiDirection,
      child: SizedBox(
        height: roomSettingsOptionRowHeight,
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? const Color(0xFF454545) : _kDim,
              size: 20,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: roomSettingsLabelFontSize,
                  color: _kText,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _radioRow(String label, bool selected, VoidCallback onTap) =>
      _radioOption(label, selected, onTap);

  Widget _toggleRow(String label, bool value, ValueChanged<bool>? onChanged) =>
      InkWell(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: Directionality(
          textDirection: roohUiDirection,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: roomSettingsLabelFontSize,
                      color: onChanged == null ? _kDim : _kText,
                    ),
                  ),
                ),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Checkbox(
                    value: value,
                    onChanged: onChanged == null
                        ? null
                        : (v) => onChanged(v ?? false),
                    activeColor: _kGreen,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _rankDurationRow(String rank, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Directionality(
      textDirection: roohUiDirection,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: roomSettingsLabelFontSize,
                color: _accountRankColor(rank),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // أعرض وأعلى وبلا تكبير خط الجهاز — قبل كان الرقم مكطوم.
          SizedBox(
            width: 84,
            height: 44,
            child: MediaQuery.withNoTextScaling(
              child: TextField(
                controller: _rankSeconds[rank],
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(fontSize: 17, height: 1.2),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _dec('').copyWith(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _saveBar() => Container(
    height: roomSettingsSaveBarHeight,
    decoration: BoxDecoration(
      color: _kToolbar,
      border: Border(top: BorderSide(color: _kBorder, width: 2)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    alignment: Alignment.centerRight,
    child: SafeArea(
      top: false,
      bottom: false,
      child: SizedBox(
        width: 112,
        height: roomSettingsSaveButtonHeight,
        child: FilledButton(
          onPressed: _saveSettings,
          style: FilledButton.styleFrom(
            backgroundColor: _kAction,
            foregroundColor: activeRoomTheme.actionTextColor,
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/settings_icons/save.png',
                width: 20,
                height: 20,
                fit: BoxFit.contain,
              ),
              const SizedBox(width: 6),
              const Text(
                'حفظ',
                style: TextStyle(
                  fontSize: roomSettingsLabelFontSize,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// اسم الإجراء المختصر مثل المرجع («اضافة حساب جديد»، «إلغاء حظر جهاز»…).
  static String _reportActionLabel(Map<String, dynamic> entry) {
    final type = (entry['type'] ?? entry['kind'] ?? '').toString();
    final action = (entry['auditAction'] ?? '').toString();
    final text = (entry['text'] ?? '').toString();
    switch (type) {
      case 'account':
        if (action == 'delete' || text.contains('حذف حساب')) return 'حذف حساب';
        if (action == 'update') return 'تعديل حساب';
        return 'اضافة حساب جديد';
      case 'stop':
        return 'ايقاف';
      case 'unstop':
        return 'الغاء ايقاف';
      case 'ban':
        return entry['targetOffline'] == true ? 'حظر جهاز (غيابي)' : 'حظر جهاز';
      case 'unban':
        return 'إلغاء حظر جهاز';
      case 'settings':
        return action == 'room-colors'
            ? 'تغيير الوان الغرفة'
            : 'تغيير اعدادات الغرفة';
      case 'style':
        return 'تغيير الوان الغرفة';
      default:
        return text.isEmpty ? 'إجراء' : text;
    }
  }

  Widget _reportsTab() {
    final reports = widget.client.roomLog
        .where(isRoomModeratorAuditEntry)
        .toList();
    // صفحة لكل يوم (الأحدث أول).
    reports.sort(
      (a, b) => ((b['at'] as num?)?.toInt() ?? 0).compareTo(
        (a['at'] as num?)?.toInt() ?? 0,
      ),
    );
    final days = _groupByDay(reports, (e) => (e['at'] as num?)?.toInt() ?? 0);
    final pageCount = days.length;
    _reportsPage = _reportsPage.clamp(0, pageCount - 1).toInt();
    final visible = days[_reportsPage].items;
    // تصفير التقارير: للماستر الرئيسي فقط (والدعم الفني).
    final canClearReports =
        widget.client.myRank == 6 || widget.client.myRank >= 8;
    if (roohDesktop) {
      return _desktopReports(
        reports.length,
        pageCount,
        visible,
        canClearReports,
      );
    }
    return Column(
      children: [
        Expanded(
          child: visible.isEmpty
              ? const Center(
                  child: Text(
                    'ماكو تقارير مشرفين',
                    style: TextStyle(color: _kDim),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView.separated(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFD0C8D5)),
                  itemBuilder: (context, index) {
                    final entry = visible[index];
                    final at = (entry['at'] as num?)?.toInt() ?? 0;
                    final when = _refStamp(at);
                    final actor = (entry['byName'] ?? entry['by'] ?? '')
                        .toString();
                    final target =
                        (entry['targetName'] ?? entry['name'] ?? '')
                            .toString();
                    final action = _reportActionLabel(entry);
                    // التغييرات على الغرفة نفسها ما إلها شخص مستهدف.
                    final showTarget =
                        target.isNotEmpty &&
                        target != actor &&
                        !const {'settings', 'style'}.contains(
                          (entry['type'] ?? '').toString(),
                        );
                    return InkWell(
                      onTapDown: (details) =>
                          _lastSettingsPointer = details.globalPosition,
                      onTap: () => unawaited(
                        _reportMenu(
                          context,
                          entry,
                          canClearReports: canClearReports,
                        ),
                      ),
                      child: _refLogFrame(
                        children: [
                          _refLogName(actor.isEmpty ? 'مشرف' : actor),
                          Row(
                            children: [
                              Expanded(
                                flex: 12,
                                child: _refLogCell('info', action),
                              ),
                              Expanded(
                                flex: 14,
                                child: showTarget
                                    ? _refLogCell('id', target)
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                          _refLogCell('time', when),
                        ],
                      ),
                    );
                  },
                ),
                    ),
                  ],
                ),
        ),
        _pagerBar(
          page: _reportsPage,
          pages: pageCount,
          total: visible.length,
          dayLabel: _dayLabel(days[_reportsPage].day),
          onPrevious: _reportsPage > 0
              ? () => _goToReportsPage(_reportsPage - 1)
              : null,
          onNext: _reportsPage + 1 < pageCount
              ? () => _goToReportsPage(_reportsPage + 1)
              : null,
        ),
      ],
    );
  }

  /// بيانات سطر التقرير: المشرف، الحركة، طبق على، الوقت.
  (String, String, String, String) _reportFields(Map<String, dynamic> entry) {
    final at = (entry['at'] as num?)?.toInt() ?? 0;
    final actor = (entry['byName'] ?? entry['by'] ?? '').toString();
    final target = (entry['targetName'] ?? entry['name'] ?? '').toString();
    final action = _reportActionLabel(entry);
    // التغييرات على الغرفة نفسها ما إلها شخص مستهدف.
    final showTarget =
        target.isNotEmpty &&
        target != actor &&
        !const {'settings', 'style'}.contains((entry['type'] ?? '').toString());
    return (
      actor.isEmpty ? 'مشرف' : actor,
      action,
      showTarget ? target : '',
      _refStamp(at),
    );
  }

  /// قائمة سطر التقرير: «نسخ»، و«حذف سجل التقارير» للماستر الرئيسي
  /// والدعم الفني بس.
  Future<void> _reportMenu(
    BuildContext context,
    Map<String, dynamic> entry, {
    required bool canClearReports,
  }) async {
    final choice = await _settingsDarkMenu(context, [
      ('copy', 'نسخ'),
      if (canClearReports) ('clear_reports', 'حذف سجل التقارير'),
    ]);
    if (!context.mounted) return;
    if (choice == 'clear_reports') {
      final sure = await showRefDialog<bool>(
        context,
        message: 'حذف سجل تقارير المشرفين؟',
        actions: const [
          RefDialogAction<bool>('نعم', true),
          RefDialogAction<bool>('لا', false),
        ],
      );
      if (sure == true) widget.client.clearModeratorReports();
      return;
    }
    if (choice == 'copy') {
      // ⚠️ «when» ما ينفع اسم متغير بالـpattern (كلمة محجوزة هناك).
      final (actor, action, target, stamp) = _reportFields(entry);
      _copied(
        context,
        [
          actor,
          target.isEmpty ? action : '$action  $target',
          stamp,
        ].where((part) => part.isNotEmpty).join('\n'),
      );
    }
  }

  /// أيقونة الحركة بعمود المشرف (Capture16).
  static String _reportIcon(Map<String, dynamic> entry) {
    final type = (entry['type'] ?? entry['kind'] ?? '').toString();
    final action = (entry['auditAction'] ?? '').toString();
    final text = (entry['text'] ?? '').toString();
    return switch (type) {
      'account' => action == 'delete' || text.contains('حذف حساب')
          ? 'cp_delete'
          : action == 'update'
          ? 'cp_edit'
          : 'cp_add',
      'stop' => 'locked',
      'unstop' => 'unlocked',
      'ban' => 'cp_bans',
      'unban' => 'unban',
      'settings' || 'style' => 'cp_settings',
      _ => 'cp_edit',
    };
  }

  /* ═══ تقارير المشرفين بالحاسبة (Capture16) ═══
   * اسم المشرف (بأيقونة الحركة) | الحركة | طبق على | التاريخ، وسطور 25،
   * وتحت «عدد السجلات» و«رقم الصفحة» و«السابق»/«التالي» (كل صفحة يوم). */
  Widget _desktopReports(
    int total,
    int pageCount,
    List<Map<String, dynamic>> visible,
    bool canClearReports,
  ) {
    final cp = _DeskCp.current();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cpTableHeader(const [
          ('اسم المشرف', 130),
          ('الحركة', 220),
          ('طبق على', 130),
          ('التاريخ', 210),
        ], cp.bar, height: 23),
        Expanded(
          child: visible.isEmpty
              ? const Center(
                  child: Text(
                    'ماكو تقارير مشرفين',
                    style: TextStyle(color: _kDim, fontSize: 13),
                  ),
                )
              : _cpTableBody(
                  controller: _scroll,
                  count: visible.length,
                  itemExtent: 25,
                  builder: (context, index) {
                    final entry = visible[index];
                    final (actor, action, target, stamp) = _reportFields(
                      entry,
                    );
                    return DesktopClickRow(
                      onSelect: () {
                        if (!identical(_selectedReport, entry)) {
                          setState(() => _selectedReport = entry);
                        }
                      },
                      onMenu: (position) {
                        _lastSettingsPointer = position;
                        unawaited(
                          _reportMenu(
                            context,
                            entry,
                            canClearReports: canClearReports,
                          ),
                        );
                      },
                      child: Container(
                        height: 25,
                        color: identical(_selectedReport, entry)
                            ? _DeskCp.rowSelected
                            : null,
                        child: Row(
                          textDirection: TextDirection.ltr,
                          children: [
                            Expanded(
                              flex: 130,
                              child: Row(
                                textDirection: TextDirection.ltr,
                                children: [
                                  const SizedBox(width: 4),
                                  _cpIcon(_reportIcon(entry), size: 21),
                                  const SizedBox(width: 5),
                                  Expanded(child: _cpCell(actor)),
                                ],
                              ),
                            ),
                            for (final (text, flex) in [
                              (action, 220),
                              (target, 130),
                              (stamp, 210),
                            ])
                              Expanded(
                                flex: flex,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: _cpCell(text),
                                  ),
                                ),
                              ),
                            const SizedBox(width: 24),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        _cpPagerBar(
          cp,
          total: total,
          page: _reportsPage,
          pages: pageCount,
          onPrevious: _reportsPage > 0
              ? () => _goToReportsPage(_reportsPage - 1)
              : null,
          onNext: _reportsPage + 1 < pageCount
              ? () => _goToReportsPage(_reportsPage + 1)
              : null,
        ),
      ],
    );
  }

  void _goToReportsPage(int page) {
    setState(() => _reportsPage = page);
    if (_scroll.positions.length == 1) _scroll.jumpTo(0);
  }

  Widget _pagerBar({
    required int page,
    required int pages,
    required int total,
    String dayLabel = '',
    VoidCallback? onPrevious,
    VoidCallback? onNext,
  }) => Container(
    height: 36,
    decoration: BoxDecoration(
      color: _kToolbar,
      border: Border(top: BorderSide(color: _kBorder)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        _settingsPagerButton(Icons.chevron_left_rounded, onPrevious),
        const SizedBox(width: 10),
        _settingsPagerButton(Icons.chevron_right_rounded, onNext),
        const Spacer(),
        Text(
          '${dayLabel.isEmpty ? '' : '$dayLabel — '}عدد السجلات: $total\n'
          'الصفحة: ${page + 1} / $pages',
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: 10,
            height: 1.2,
            color: activeRoomTheme.barTextColor,
          ),
        ),
      ],
    ),
  );
}

Widget _settingsPagerButton(IconData icon, VoidCallback? onTap) {
  final previous =
      icon == Icons.chevron_left ||
      icon == Icons.chevron_left_rounded ||
      icon == Icons.arrow_back_ios_rounded;
  final name = previous ? 'prv' : 'nxt';
  return SizedBox(
    width: 28,
    height: 28,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Image.asset(
        'assets/reference_icons/$name${onTap == null ? 'x' : ''}.png',
        width: 26,
        height: 26,
        fit: BoxFit.contain,
      ),
    ),
  );
}

/* ------------------------------------------------------------------ *
 *  ١) الحسابات
 * ------------------------------------------------------------------ */

class _AccountsTab extends StatefulWidget {
  const _AccountsTab({required this.client, required this.scroll});
  final VoiceClient client;
  final ScrollController scroll;
  @override
  State<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<_AccountsTab> {
  final Set<String> _selectedGroups = <String>{};

  String _groupFor(String rank) => switch (rank) {
    'member' || '' => 'member',
    'super' => 'super',
    'admin' || 'mod' => 'admin',
    'root' => 'master',
    _ => 'master',
  };

  List<Map<String, dynamic>>? _source;
  List<Map<String, dynamic>> _filtered = [];
  final _counts = <String, int>{};

  /// الحاسبة: الحساب المختار بالجدول (يتلوّن أزرق، و«تعديل»/«حذف» عليه).
  String? _selectedUser;

  /// الحاسبة: «بحث» بالاسم.
  String _search = '';

  void _refreshAccounts(List<Map<String, dynamic>> source) {
    if (identical(_source, source)) return;
    _source = source;
    _counts.clear();
    _filtered = [];
    final query = _search.trim().toLowerCase();
    for (final account in source) {
      final rank = (account['rank'] ?? '').toString();
      if (rank == 'support') continue;
      final group = _groupFor(rank);
      _counts[group] = (_counts[group] ?? 0) + 1;
      if (_selectedGroups.isNotEmpty && !_selectedGroups.contains(group)) {
        continue;
      }
      if (query.isNotEmpty &&
          !(account['user'] ?? '').toString().toLowerCase().contains(query)) {
        continue;
      }
      _filtered.add(account);
    }
  }

  /// يكدر يعدّل/يحذف هذا الحساب؟ (نفس قاعدة السيرفر).
  bool _canTouchAccount(VoiceClient client, Map<String, dynamic> account) {
    final rank = (account['rank'] ?? '').toString();
    final isOwner = rank == 'owner';
    final value = _rankValue(rank);
    return client.roomPermission(
          'accounts',
          legacyFallback: client.canManageMods,
        ) &&
        (client.myRank == 9 ||
            (client.myRank == 8 && !isOwner) ||
            (client.myRank > value && !isOwner) ||
            // الماستر الرئيسي فوك الروت داخل غرفته.
            (client.myRank == 6 && value == 7) ||
            // الماستر يعدّل/يحذف لون ماستر ثاني دائماً.
            (!isOwner &&
                (client.myRank == 4 || client.myRank == 5) &&
                (value == 4 || value == 5)));
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final client = widget.client;
    _refreshAccounts(client.accountsList);
    final filtered = _filtered;
    if (!client.roomPermission(
      'accounts',
      legacyFallback: client.canManageMods,
    )) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(22),
          child: Text(
            'صلاحيتك غير كافية لإدارة الحسابات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _kDim, fontSize: 14),
          ),
        ),
      );
    }
    if (roohDesktop) return _desktopBody(context, client);
    return Column(
      children: [
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'ماكو حسابات',
                    style: TextStyle(color: _kDim, fontSize: 14),
                  ),
                )
              : ListView.separated(
                  controller: widget.scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFD1CAD6)),
                  itemBuilder: (context, index) =>
                      _accountRow(context, client, filtered[index]),
                ),
        ),
        _accountFilters(),
      ],
    );
  }

  Widget _accountRow(
    BuildContext context,
    VoiceClient client,
    Map<String, dynamic> account,
  ) {
    final user = (account['user'] ?? '').toString();
    final rank = (account['rank'] ?? '').toString();
    final rankColor = _accountRankColor(rank);
    final permissions = _permissionsForRank(rank, account['permissions']);
    final locked = account['locked'] == true;
    final own = client.accountUser == user;
    final canTouch = _canTouchAccount(client, account);
    // ضغطة وحدة تكفي — القائمة تطلع فوراً (مثل الصورة)، بلا ضغط مطوّل.
    final VoidCallback? onTap = canTouch
          ? () async {
              final choice = await _settingsDarkMenu(context, [
                if (!own) ('delete', 'حذف الحساب'),
                ('edit', 'تعديل الحساب'),
                ('stats', 'احصائيات'),
              ]);
              if (!context.mounted) return;
              switch (choice) {
                case 'delete':
                  await _confirmRemove(context, client, user);
                case 'edit':
                  await _accountDialog(
                    context,
                    client: client,
                    existing: account,
                  );
                case 'stats':
                  await _showAccountStats(context, client, user);
              }
            }
          : null;
    return InkWell(
      onTapDown: (details) => _lastSettingsPointer = details.globalPosition,
      onTap: onTap,
      child: SizedBox(
        height: roomSettingsAccountRowHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/settings_icons/${_accountRankIconAsset(rank)}',
                        width: roomSettingsAccountRankIconSize,
                        height: roomSettingsAccountRankIconSize,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          user,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            // مثل صورة «ادارة الحسابات»: الاسم كبير وعريض.
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: rankColor,
                            height: 1.1,
                            shadows: rank == 'owner'
                                ? rankGlowShadows(6)
                                : const [],
                          ),
                        ),
                      ),
                      if (own)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Text(
                            '(أنت)',
                            style: TextStyle(fontSize: 9, color: _kDim),
                          ),
                        ),
                      // «علامة القفل … مجرد كاعد ادوس عليها دينقفل او ينفك،
                      // مفروض غير من تعديل»: العلامة للعرض بس. الضغط عليها
                      // يفتح نفس قائمة الصف (تعديل الحساب ← قفل الجهاز).
                      Tooltip(
                        message: locked
                            ? 'الحساب مقفول على جهاز — يتغير من تعديل الحساب'
                            : 'الحساب مو مقفول — يتغير من تعديل الحساب',
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: Center(
                            child: Image.asset(
                              'assets/settings_icons/${locked ? 'locked.png' : 'unlocked.png'}',
                              width: 22,
                              height: 22,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: roomSettingsAccountPermissionRowHeight,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: roomSettingsAccountPermissionIndent,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          for (final permission in _accountPermissionItems)
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: Tooltip(
                                message: permission.$2,
                                child: _accountPermissionBadge(
                                  permission.$1,
                                  permissions[permission.$1] == true,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /* ═══ ادارة الاعضاء بالحاسبة (الصور 70 و71) ═══
   * رأس بلون الغرفة: الاسم | النوع | قفل | الصلاحيات. كل حساب سطر 25:
   * أيقونة خضراء والاسم بلون رتبته، اسم الرتبة، القفل، وأيقونات الصلاحيات
   * اللي عنده بس. الكلك يختار السطر (أزرق)، الدبل كلك يعدّله، والكلك
   * اليمين يطلع القائمة. وتحت: بحث، فلاتر الرتب بعددها، الكلي، اضافة،
   * تعديل، حذف. */
  Widget _desktopBody(BuildContext context, VoiceClient client) {
    final cp = _DeskCp.current();
    final filtered = _filtered;
    Map<String, dynamic>? selected;
    for (final account in filtered) {
      if ((account['user'] ?? '').toString() == _selectedUser) {
        selected = account;
        break;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cpTableHeader(const [
          ('الاسم', 179),
          ('النوع', 100),
          ('قفل', 39),
          ('الصلاحيات', 370),
        ], cp.bar),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    _search.isEmpty ? 'ماكو حسابات' : 'ماكو نتائج للبحث',
                    style: const TextStyle(color: _kDim, fontSize: 13),
                  ),
                )
              : _cpTableBody(
                  controller: widget.scroll,
                  count: filtered.length,
                  itemExtent: 25,
                  builder: (context, index) =>
                      _desktopAccountRow(context, client, filtered[index]),
                ),
        ),
        _desktopAccountsBar(context, cp, client, selected),
      ],
    );
  }

  Widget _desktopAccountRow(
    BuildContext context,
    VoiceClient client,
    Map<String, dynamic> account,
  ) {
    final user = (account['user'] ?? '').toString();
    final rank = (account['rank'] ?? '').toString();
    final rankColor = _accountRankColor(rank);
    final permissions = _permissionsForRank(rank, account['permissions']);
    final locked = account['locked'] == true;
    final own = client.accountUser == user;
    final canTouch = _canTouchAccount(client, account);
    final granted = [
      for (final item in _deskPermissionTree)
        if (permissions[item.$1] == true) item,
    ];
    return DesktopClickRow(
      onSelect: () {
        if (_selectedUser != user) setState(() => _selectedUser = user);
      },
      onOpen: canTouch
          ? () => unawaited(
              _accountDialog(context, client: client, existing: account),
            )
          : null,
      onMenu: canTouch
          ? (position) {
              _lastSettingsPointer = position;
              unawaited(_desktopAccountMenu(context, client, account));
            }
          : null,
      child: Container(
        height: 25,
        color: _selectedUser == user ? _DeskCp.rowSelected : null,
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            Expanded(
              flex: 179,
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  const SizedBox(width: 4),
                  Image.asset(
                    'assets/settings_icons/cp_user.png',
                    width: 22,
                    height: 22,
                    filterQuality: FilterQuality.medium,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      own ? '$user (أنت)' : user,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      textDirection: _cpDirection(user),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: rankColor,
                        shadows: rank == 'owner'
                            ? rankGlowShadows(6)
                            : const [],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 100,
              child: Padding(
                padding: const EdgeInsets.only(left: 7),
                child: Text(
                  _cpRankLabel(_rankValue(rank)),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.left,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: rankColor,
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 39,
              child: Center(
                child: Tooltip(
                  message: locked
                      ? 'الحساب مقفول على جهاز'
                      : 'الحساب مو مقفول على جهاز',
                  waitDuration: const Duration(milliseconds: 600),
                  child: Image.asset(
                    'assets/settings_icons/${locked ? 'locked.png' : 'unlocked.png'}',
                    width: 18,
                    height: 18,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 370,
              child: granted.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          textDirection: TextDirection.ltr,
                          children: [
                            for (final item in granted)
                              Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: Tooltip(
                                  message: item.$2,
                                  waitDuration: const Duration(
                                    milliseconds: 500,
                                  ),
                                  child: _deskPermissionIcon(item.$1),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 24),
          ],
        ),
      ),
    );
  }

  /// كلك يمين على حساب: تعديل، حذف، احصائيات.
  Future<void> _desktopAccountMenu(
    BuildContext context,
    VoiceClient client,
    Map<String, dynamic> account,
  ) async {
    final user = (account['user'] ?? '').toString();
    final own = client.accountUser == user;
    final choice = await _settingsDarkMenu(context, [
      ('edit', 'تعديل'),
      if (!own) ('delete', 'حذف'),
      ('stats', 'احصائيات'),
    ]);
    if (!context.mounted) return;
    switch (choice) {
      case 'edit':
        await _accountDialog(context, client: client, existing: account);
      case 'delete':
        await _confirmRemove(context, client, user);
      case 'stats':
        await _showAccountStats(context, client, user);
    }
  }

  Widget _desktopAccountsBar(
    BuildContext context,
    _DeskCp cp,
    VoiceClient client,
    Map<String, dynamic>? selected,
  ) {
    final ink = _cpInk(cp.bar);
    final picked = selected;
    final canEdit = picked != null && _canTouchAccount(client, picked);
    final pickedUser = (picked?['user'] ?? '').toString();
    final canDelete = canEdit && client.accountUser != pickedUser;
    final canAdd = _grantableRoomRanks(client.myRank).isNotEmpty;
    Widget group(String key, String label, Color color) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        if (!_selectedGroups.remove(key)) _selectedGroups.add(key);
        _source = null;
      }),
      child: SizedBox(
        width: 118,
        height: 18,
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            _cpCheck(_selectedGroups.contains(key)),
            const SizedBox(width: 5),
            SizedBox(
              width: 66,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                textAlign: TextAlign.left,
                textDirection: TextDirection.rtl,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ),
            Text(
              '[${_counts[key] ?? 0}]',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 12, color: color),
            ),
          ],
        ),
      ),
    );
    Widget separator() => Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: Color.lerp(cp.bar, Colors.black, 0.3),
    );
    final total = _counts.values.fold<int>(0, (sum, count) => sum + count);
    return _cpBottomBar(
      cp,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              const SizedBox(width: 6),
              _cpButton(
                cp,
                'cp_search',
                'بحث',
                () => unawaited(_desktopSearch(context)),
              ),
              separator(),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      group('member', 'ممبر', _kCpMemberColor),
                      group('super', 'سوبر أدمن', _kCpSuperColor),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      group('admin', 'أدمن', _kCpAdminColor),
                      group('master', 'ماستر', _kCpMasterColor),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 20, left: 4),
                child: Text(
                  'الكلي : [$total]',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: ink),
                ),
              ),
              separator(),
              _cpButton(
                cp,
                'cp_add',
                'اضافة',
                canAdd
                    ? () => unawaited(
                        _accountDialog(context, client: client, existing: null),
                      )
                    : null,
              ),
              const SizedBox(width: 16),
              _cpButton(
                cp,
                'cp_edit',
                'تعديل',
                canEdit
                    ? () => unawaited(
                        _accountDialog(context, client: client, existing: picked),
                      )
                    : null,
              ),
              const SizedBox(width: 16),
              _cpButton(
                cp,
                'cp_delete',
                'حذف',
                canDelete
                    ? () => unawaited(_confirmRemove(context, client, pickedUser))
                    : null,
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// «بحث» (الصورة 70): نافذة صغيرة بالاسم — الجدول يبين اللي بيه هذا الاسم.
  Future<void> _desktopSearch(BuildContext context) async {
    final controller = TextEditingController(text: _search);
    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 90),
      pageBuilder: (dialogContext, _, _) {
        final cp = _DeskCp.current();
        void done() => Navigator.of(dialogContext).pop(controller.text);
        return Center(
          child: DesktopMovableWindow(
          child: Material(
            color: cp.title,
            elevation: 8,
            child: Container(
              width: 300,
              decoration: BoxDecoration(
                border: Border.all(color: _DeskCp.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CpTitleBar(cp: cp, title: 'بحث', minimize: false),
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        const SizedBox(
                          width: 60,
                          child: Text(
                            'الاسم :',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(fontSize: 12, color: _DeskCp.ink),
                          ),
                        ),
                        Expanded(
                          child: _CpField(
                            controller: controller,
                            autofocus: true,
                            onSubmitted: (_) => done(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _cpDialogFooter(cp, [
                    ('بحث', done),
                    ('الكل', () => Navigator.of(dialogContext).pop('')),
                    ('الغاء', () => Navigator.of(dialogContext).pop()),
                  ]),
                ],
              ),
            ),
          ),
          ),
        );
      },
    );
    // الحقل يبقى مستعمل لحد ما تخلص حركة سد النافذة.
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 400),
        controller.dispose,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _search = result.trim();
      _source = null;
    });
  }

  Widget _accountFilters() {
    Widget item(String key, String label) => Expanded(
      child: InkWell(
        onTap: () => setState(() {
          if (!_selectedGroups.remove(key)) _selectedGroups.add(key);
          _source = null;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Image.asset(
                'assets/reference_icons/${_selectedGroups.contains(key) ? 'checked' : 'unchecked'}.png',
                width: 16,
                height: 16,
              ),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  '$label [${_counts[key] ?? 0}]',
                  style: TextStyle(color: _accountRankColor(key), fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: _kPage,
        border: Border(top: BorderSide(color: _kBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(5, 3, 5, 3),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      item('member', 'ممبر'),
                      item('super', 'S.Admins'),
                    ],
                  ),
                  Row(
                    children: [
                      item('admin', 'Admins'),
                      item('master', 'Masters'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () => _accountDialog(
                    context,
                    client: widget.client,
                    existing: null,
                  ),
                  child: Image.asset(
                    'assets/settings_icons/btnadd.png',
                    width: 28,
                    height: 28,
                  ),
                ),
                Text(
                  '[${_counts.values.fold<int>(0, (sum, count) => sum + count)}]',
                  style: const TextStyle(fontSize: 12, color: _kText),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// «احصائيات» الحساب من سجل الغرفة: مرات الدخول، وقت التواجد، وإجراءاته.
  Future<void> _showAccountStats(
    BuildContext context,
    VoiceClient client,
    String user,
  ) async {
    final key = user.trim().toLowerCase();
    final log = client.roomLog;
    var joins = 0;
    var actions = 0;
    var lastSeen = 0;
    var totalMs = 0;
    int? openJoin;
    final ordered = [...log]
      ..sort(
        (a, b) => ((a['at'] as num?) ?? 0).compareTo((b['at'] as num?) ?? 0),
      );
    for (final entry in ordered) {
      final at = (entry['at'] as num?)?.toInt() ?? 0;
      final name = (entry['name'] ?? '').toString().trim().toLowerCase();
      final by = (entry['byName'] ?? '').toString().trim().toLowerCase();
      final type = (entry['type'] ?? '').toString();
      if (name == key && type == 'join') {
        joins++;
        openJoin = at;
        if (at > lastSeen) lastSeen = at;
      } else if (name == key && type == 'leave') {
        if (openJoin != null && at > openJoin) totalMs += at - openJoin;
        openJoin = null;
        if (at > lastSeen) lastSeen = at;
      }
      if (by == key && entry['audit'] == true) actions++;
    }
    final minutes = (totalMs / 60000).round();
    final hours = minutes ~/ 60;
    final duration = hours > 0 ? '$hours ساعة و ${minutes % 60} دقيقة' : '$minutes دقيقة';
    final last = lastSeen == 0
        ? '—'
        : DateTime.fromMillisecondsSinceEpoch(lastSeen)
              .toLocal()
              .toString()
              .substring(0, 16);
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPage,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          title: Text('احصائيات «$user»'),
          content: Text(
            'مرات الدخول: $joins\n'
            'وقت التواجد: $duration\n'
            'اجراءات المشرف: $actions\n'
            'آخر تواجد: $last',
            style: const TextStyle(fontSize: 15, height: 1.8, color: _kText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('موافق'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    VoiceClient client,
    String user,
  ) async {
    final ok = await showRefConfirm(
      context,
      'هل تريد حذف حساب «$user» ؟\nاللي داخل بيه راح يفقد رتبته فوراً',
    );
    if (ok) client.removeAccount(user);
  }
}

Color _permissionColor(String key) => switch (key) {
  'ban' || 'unban' => const Color(0xFF25A2C7),
  'stop' || 'kick' => const Color(0xFF2397B8),
  'mic' || 'public' => const Color(0xFF28A6C4),
  'clear' => const Color(0xFFD7398A),
  'logs' => const Color(0xFF2477B9),
  'accounts' => const Color(0xFF2A9B65),
  'member' || 'admin' || 'super' || 'master' => _accountRankColor(key),
  'settings' => const Color(0xFF2185B6),
  'reports' => const Color(0xFF278B9F),
  _ => const Color(0xFF2185B6),
};

const _accountPermissionItems = <(String, String)>[
  ('ban', 'حظر جهاز'),
  ('kick', 'طرد عضو'),
  ('stop', 'إيقاف عضو'),
  ('mic', 'إدارة المايك'),
  ('clear', 'مسح نص العام'),
  ('public', 'إرسال رسالة عامة'),
  ('unban', 'فك الحظر'),
  ('logs', 'عرض سجل الغرفة'),
  ('accounts', 'إدارة الحسابات'),
  ('member', 'إضافة عضو'),
  ('admin', 'إضافة أدمن'),
  ('super', 'إضافة سوبر أدمن'),
  ('master', 'إضافة ماستر'),
  ('settings', 'إعدادات الغرفة'),
  ('reports', 'تقارير المشرفين'),
];

final _allAccountPermissionKeys = <String>[
  for (final item in _accountPermissionItems) item.$1,
];

String? _permissionAsset(String key) => switch (key) {
  'ban' => 'ban',
  'stop' => 'mute2',
  'mic' => 'mic',
  'unban' => 'unban',
  'settings' => 'settings',
  'kick' => 'kick',
  'clear' => 'cleartext',
  'public' => 'broadcast',
  'logs' => 'logs',
  'accounts' => 'manageusers',
  'member' => 'member',
  'admin' => 'admin',
  'super' => 'superadmin',
  'master' => 'master',
  'reports' => 'reports',
  _ => null,
};

Widget _accountPermissionBadge(String key, bool enabled) {
  final stem = _permissionAsset(key);
  if (stem != null) {
    final hasDisabledAsset = const {
      'ban',
      'unban',
      'settings',
      'kick',
      'clear',
      'public',
      'logs',
      'accounts',
      'member',
      'reports',
    }.contains(key);
    final asset = !enabled && hasDisabledAsset ? '${stem}x.png' : '$stem.png';
    return Opacity(
      opacity: enabled || hasDisabledAsset ? 1 : 0.34,
      child: Image.asset(
        'assets/settings_icons/$asset',
        width: roomSettingsAccountPermissionIconSize,
        height: roomSettingsAccountPermissionIconSize,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
  return Container(
    width: roomSettingsAccountPermissionIconSize,
    height: roomSettingsAccountPermissionIconSize,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: enabled ? _permissionColor(key) : const Color(0xFFD9D7DC),
      shape: BoxShape.circle,
    ),
    child: Icon(_permissionIcon(key), size: 9, color: Colors.white),
  );
}

IconData _permissionIcon(String key) => switch (key) {
  'ban' => Icons.block_rounded,
  'stop' => Icons.pause_circle_filled_rounded,
  'kick' => Icons.logout_rounded,
  'mic' => Icons.mic_rounded,
  'clear' => Icons.delete_sweep_rounded,
  'public' => Icons.campaign_rounded,
  'unban' => Icons.lock_open_rounded,
  'logs' => Icons.history_rounded,
  'accounts' => Icons.manage_accounts_rounded,
  'member' => Icons.groups_rounded,
  'admin' => Icons.shield_rounded,
  'super' => Icons.stars_rounded,
  'master' => Icons.workspace_premium_rounded,
  'settings' => Icons.settings_rounded,
  'reports' => Icons.analytics_rounded,
  _ => Icons.help_outline_rounded,
};

String _accountRankIconAsset(String rank) => switch (rank) {
  'admin' || 'mod' => 'admin.png',
  'super' => 'superadmin.png',
  'master' || 'gmaster' || 'gm' => 'master.png',
  'owner' || 'root' => 'settings.png',
  _ => 'member.png',
};

Color _accountRankColor(String rank) => rankColorFor(_rankValue(rank));

int _rankValue(String rank) => switch (rank) {
  'root' => 7,
  'owner' => 6,
  'gmaster' || 'gm' => 5,
  'master' => 4,
  'super' => 3,
  'admin' || 'mod' => 2,
  _ => 1,
};

bool _rankAllows(String rank, String permission) {
  final value = _rankValue(rank);
  if (value >= 4) return true;
  if (value == 3) {
    return const {
      'ban',
      'stop',
      'kick',
      'mic',
      'clear',
      'public',
      'unban',
      'logs',
      'accounts',
      'member',
      'admin',
      'reports',
    }.contains(permission);
  }
  if (value == 2) {
    return const {
      'ban',
      'stop',
      'kick',
      'mic',
      'clear',
      'public',
    }.contains(permission);
  }
  return false;
}

Map<String, bool> _permissionsForRank(String rank, [Object? saved]) {
  final raw = saved is Map ? saved : const <String, dynamic>{};
  return {
    for (final key in _allAccountPermissionKeys)
      key: _rankAllows(rank, key)
          ? (raw[key] is bool ? raw[key] as bool : true)
          : false,
  };
}

Future<void> _accountDialog(
  BuildContext context, {
  required VoiceClient client,
  required Map<String, dynamic>? existing,
}) async {
  await Navigator.of(context).push<void>(
    roohPageRoute<void>(
      fullscreenDialog: true,
      // الحاسبة: نافذة صغيرة «اضافة حساب» مثل الصور 72–74.
      desktopSize: const Size(288, 468),
      desktopBorder: _DeskCp.line,
      builder: (_) =>
          _RoomAccountEditorPage(client: client, existing: existing),
    ),
  );
}

class _RoomAccountEditorPage extends StatefulWidget {
  const _RoomAccountEditorPage({required this.client, required this.existing});
  final VoiceClient client;
  final Map<String, dynamic>? existing;
  @override
  State<_RoomAccountEditorPage> createState() => _RoomAccountEditorPageState();
}

class _RoomAccountEditorPageState extends State<_RoomAccountEditorPage> {
  late final TextEditingController _user;
  late final TextEditingController _password;
  late final List<_RankOption> _rankOptions;
  late final Map<String, bool> _initialPermissions;
  late Map<String, bool> _permissions;
  late String _rank;
  late bool _lock;
  bool get _edit => widget.existing != null;

  /// الرتب اللي تطلع بالقائمة: اللي يكدر يعطيها + رتبة الحساب الحالية.
  List<_RankOption> get _rankFieldOptions {
    final current = _kRoomRanks.where((r) => r.value == _rank);
    if (!_edit || current.isEmpty) return _rankOptions;
    if (_rankOptions.any((r) => r.value == _rank)) return _rankOptions;
    return [...current, ..._rankOptions];
  }

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    _user = TextEditingController(text: (a?['user'] ?? '').toString());
    _password = TextEditingController();
    _rankOptions = _grantableRoomRanks(widget.client.myRank).where((r) =>
        widget.client.roomPermission(r.value == 'gmaster' ? 'master' : r.value, legacyFallback: true) &&
        !(widget.client.myRank == 4 && r.value == 'master' && widget.client.roomSettings['masterCanAddMaster'] == false)).toList();
    _rank =
        (a?['rank'] ??
                (_rankOptions.isEmpty ? 'admin' : _rankOptions.first.value))
            .toString();
    if (_rank == 'mod') _rank = 'admin';
    _lock = a?['locked'] == true;
    _permissions = _permissionsForRank(_rank, a?['permissions']);
    _initialPermissions = Map<String, bool>.from(_permissions);
  }

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Widget _lockRow() => InkWell(
    onTap: () => setState(() => _lock = !_lock),
    child: Directionality(
      textDirection: roohUiDirection,
      child: SizedBox(
        height: 30,
        child: Row(
          children: [
            SizedBox(
              width: 27,
              child: Checkbox(
                value: _lock,
                onChanged: (value) => setState(() => _lock = value ?? false),
                activeColor: _kGreen,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const Expanded(
              child: Text(
                'قفل الحساب على أول جهاز',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12, color: _kText),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _save() {
    final user = _user.text.trim();
    final pass = _password.text;
    if (!_edit && (user.length < 3 || pass.length < 4) && roohDesktop) {
      unawaited(
        showRefNotice(context, 'اسم المستخدم ٣ أحرف على الأقل، والرمز ٤'),
      );
      return;
    }
    if (!_edit && (user.length < 3 || pass.length < 4)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اسم المستخدم ٣ أحرف على الأقل، والرمز ٤'),
        ),
      );
      return;
    }
    if (_edit) {
      final existing = widget.existing!;
      final lockChanged = (existing['locked'] == true) != _lock;
      final permissionsChanged = _allAccountPermissionKeys.any(
        (key) => _permissions[key] != _initialPermissions[key],
      );
      final rankChanged = _rank != (existing['rank'] == 'mod' ? 'admin' : existing['rank']);
      if (pass.isEmpty && !lockChanged && !permissionsChanged && !rankChanged) {
        Navigator.of(context).pop();
        return;
      }
      widget.client.updateAccount(
        user: user,
        pass: pass.isEmpty ? null : pass,
        rank: rankChanged ? _rank : null,
        deviceLockEnabled: lockChanged ? _lock : null,
        permissions: permissionsChanged ? _permissions : null,
      );
    } else {
      widget.client.createAccount(
        user: user,
        pass: pass,
        rank: _rank,
        displayName: '',
        deviceLockEnabled: _lock,
        permissions: _permissions,
      );
    }
    Navigator.of(context).pop();
  }

  /* ═══ نافذة «اضافة حساب» بالحاسبة (الصور 72–74) ═══
   * «الاسم :» و«كلمة المرور :» و«النوع :» بحقول ويندوز (الكتابة من اليسار)،
   * «قفل مع الجهاز»، و«الصلاحيات» بمربعات تأشير (ادارة عضو/ادمن/سوبر/ماستر
   * داخلة تحت «ادارة الحسابات»)، وتحت «تعديل»/«اضافة» و«الغاء». */
  Widget _desktopBuild(BuildContext context) {
    final cp = _DeskCp.current();
    final options = _rankFieldOptions;
    Widget fieldRow(String label, Widget field) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          const SizedBox(width: 20),
          SizedBox(
            width: 80,
            child: Text(
              '$label :',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12, color: _DeskCp.ink),
            ),
          ),
          Expanded(child: field),
        ],
      ),
    );
    return Material(
      color: cp.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CpTitleBar(
            cp: cp,
            title: _edit ? 'تعديل حساب' : 'اضافة حساب',
            minimize: false,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 0, 5, 5),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: _DeskCp.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ColoredBox(
                        color: Colors.white,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(0, 10, 14, 8),
                          children: [
                            fieldRow(
                              'الاسم',
                              _CpField(controller: _user, enabled: !_edit),
                            ),
                            fieldRow(
                              'كلمة المرور',
                              _CpField(controller: _password, obscure: true),
                            ),
                            if (options.isNotEmpty)
                              fieldRow('النوع', _desktopRankBox(options)),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 1, 0, 7),
                              child: _cpCheckRow(
                                'قفل مع الجهاز',
                                _lock,
                                () => setState(() => _lock = !_lock),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.fromLTRB(12, 0, 0, 5),
                              child: Text(
                                'الصلاحيات',
                                textAlign: TextAlign.left,
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: _DeskCp.ink,
                                ),
                              ),
                            ),
                            for (final (key, label, level) in _deskPermissionTree)
                              Padding(
                                padding: EdgeInsets.only(
                                  left: 30.0 + level * 15,
                                ),
                                child: _cpCheckRow(
                                  label,
                                  _permissions[key] == true,
                                  _rankAllows(_rank, key)
                                      ? () => setState(
                                          () => _permissions[key] =
                                              !(_permissions[key] == true),
                                        )
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _cpDialogFooter(cp, [
                      (_edit ? 'تعديل' : 'اضافة', _save),
                      ('الغاء', () => Navigator.of(context).pop()),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// «النوع»: الرتبة بلونها وزر السهم الدائري يمين — يفتح قائمة الرتب
  /// بألوانها تحت الحقل (الصورة 73).
  Widget _desktopRankBox(List<_RankOption> options) {
    final canPick = _rankOptions.isNotEmpty;
    return Builder(
      builder: (boxContext) => MouseRegion(
        cursor: canPick ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: !canPick
              ? null
              : () async {
                  final rect = refGlobalRectOf(boxContext);
                  final picked = await showRefMenu<String>(
                    boxContext,
                    anchorRect: rect,
                    align: RefMenuAlign.start,
                    width: rect?.width,
                    entries: [
                      for (final option in options)
                        RefMenuEntry<String>(
                          option.value,
                          _cpRankLabel(_rankValue(option.value)),
                          textColor: _accountRankColor(option.value),
                          enabled: _rankOptions.any(
                            (e) => e.value == option.value,
                          ),
                        ),
                    ],
                  );
                  if (picked == null || !mounted) return;
                  setState(() {
                    _rank = picked;
                    _permissions = _permissionsForRank(picked);
                  });
                },
          child: Container(
            height: 23,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFA0A0A0)),
            ),
            child: Row(
              textDirection: TextDirection.ltr,
              children: [
                Container(width: 5, color: const Color(0xFFDDDDDD)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _cpRankLabel(_rankValue(_rank)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.left,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _accountRankColor(_rank),
                    ),
                  ),
                ),
                Container(
                  width: 22,
                  decoration: const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: Color(0xFFA0A0A0)),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.arrow_circle_down,
                    size: 17,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) {
      RoomTheme.watch(context);
      if (roohDesktop) return _desktopBuild(context);
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: activeRoomTheme.systemOverlayStyle,
        child: Scaffold(
          backgroundColor: _kPage,
          body: SafeArea(
            child: Column(
              children: [
                Container(
                  height: 48,
                  color: _kToolbar,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        height: 48,
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          child: Center(
                            child: Image.asset(
                              'assets/settings_icons/back.png',
                              width: 32,
                              height: 32,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Image.asset(
                        'assets/settings_icons/manageusers.png',
                        width: 24,
                        height: 24,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _edit ? 'تعديل حساب' : 'إضافة حساب',
                        style: const TextStyle(
                          fontSize: 14,
                          color: _kText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(width: 34),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextField(
                          controller: _user,
                          enabled: !_edit,
                          textAlign: TextAlign.left,
                          decoration: _dec('اسم المستخدم'),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextField(
                          controller: _password,
                          obscureText: true,
                          textAlign: TextAlign.left,
                          decoration: _dec(
                            _edit ? 'رمز جديد (اختياري)' : 'الرمز',
                          ),
                        ),
                      ),
                      /* «تعديل الحساب … يظهر فقط الاسم والرمز، مفروض خيار
                       * ماستر/ادمن/سوبر اكدر هم اعدله، وكلمن حسب صلاحيته»:
                       * الرتبة تطلع دائماً بالتعديل. الرتب اللي يكدر يعطيها
                       * تنختار، ورتبة الحساب الحالية تبين حتى لو ما يكدر
                       * يغيّرها (رمادية). */
                      if (_rankFieldOptions.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('rank-$_rank'),
                              initialValue:
                                  _rankFieldOptions.any((e) => e.value == _rank)
                                  ? _rank
                                  : null,
                              decoration: _dec('Rank'),
                              items: [
                                for (final option in _rankFieldOptions)
                                  DropdownMenuItem(
                                    value: option.value,
                                    enabled: _rankOptions.any(
                                      (e) => e.value == option.value,
                                    ),
                                    child: Text(
                                      option.label,
                                      style: TextStyle(
                                        color: _rankOptions.any(
                                              (e) => e.value == option.value,
                                            )
                                            ? option.color
                                            : _kDim,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: _rankOptions.isEmpty
                                  ? null
                                  : (value) {
                                if (value != null) {
                                  setState(() {
                                    _rank = value;
                                    _permissions = _permissionsForRank(value);
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                      _lockRow(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 7, 8, 3),
                        child: Text(
                          'Permission',
                          textAlign: TextAlign.left,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _kText,
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Column(
                          children: [
                            for (final permission in _accountPermissionItems)
                              InkWell(
                                onTap: _rankAllows(_rank, permission.$1)
                                    ? () => setState(
                                        () => _permissions[permission.$1] =
                                            !(_permissions[permission.$1] ==
                                                true),
                                      )
                                    : null,
                                child: SizedBox(
                                  height: 30,
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        child: Checkbox(
                                          value:
                                              _permissions[permission.$1] ==
                                              true,
                                          onChanged:
                                              _rankAllows(_rank, permission.$1)
                                              ? (value) => setState(
                                                  () =>
                                                      _permissions[permission
                                                              .$1] =
                                                          value ?? false,
                                                )
                                              : null,
                                          activeColor: _kGreen,
                                          visualDensity: VisualDensity.compact,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          permission.$2,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color:
                                                _rankAllows(
                                                  _rank,
                                                  permission.$1,
                                                )
                                                ? _kText
                                                : _kDim,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: _kPage,
                    border: Border(top: BorderSide(color: _kBorder, width: 2)),
                  ),
                  padding: const EdgeInsets.fromLTRB(11, 6, 11, 6),
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: FilledButton(
                              onPressed: () => Navigator.of(context).pop(),
                              style: FilledButton.styleFrom(
                                backgroundColor: _kAction,
                                foregroundColor:
                                    activeRoomTheme.actionTextColor,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              child: const Text('إلغاء'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: FilledButton(
                              onPressed: _save,
                              style: FilledButton.styleFrom(
                                backgroundColor: _kAction,
                                foregroundColor:
                                    activeRoomTheme.actionTextColor,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              child: Text(_edit ? 'حفظ' : 'إضافة'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

InputDecoration _dec(String hint) => InputDecoration(
  hintText: hint,
  isDense: true,
  filled: true,
  fillColor: activeRoomTheme.isRoomActive
      ? activeRoomTheme.roomMenuSurfaceColor
      : Colors.white,
  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
  constraints: const BoxConstraints(minHeight: 39),
  border: const OutlineInputBorder(
    borderRadius: BorderRadius.zero,
    borderSide: BorderSide(color: Color(0xFFD5D1D8)),
  ),
  enabledBorder: const OutlineInputBorder(
    borderRadius: BorderRadius.zero,
    borderSide: BorderSide(color: Color(0xFFD5D1D8)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.zero,
    borderSide: BorderSide(color: _kAction, width: 1.2),
  ),
);
/* ------------------------------------------------------------------ *
 *  ٣) السجل
 * ------------------------------------------------------------------ */

class _LogTab extends StatefulWidget {
  const _LogTab({required this.client, required this.scroll});
  final VoiceClient client;
  final ScrollController scroll;
  @override
  State<_LogTab> createState() => _LogTabState();
}

class _LogTabState extends State<_LogTab> {
  VoiceClient get client => widget.client;
  ScrollController get scroll => widget.scroll;
  int _page = 0;

  /// الحاسبة: السطر المختار (أزرق).
  _PresenceSession? _selected;

  // نحسب الجلسات مرة وحدة لكل سجل يوصل من السيرفر (مو بكل إعادة رسم) —
  // السجل صار ٥ أيام فما نريد نرتّب آلاف الحقول كل مرة.
  List<Map<String, dynamic>>? _daysSource;
  List<_DayPage<_PresenceSession>> _days = const [];

  List<_DayPage<_PresenceSession>> _presenceDays() {
    final source = client.roomLog;
    if (!identical(source, _daysSource)) {
      _daysSource = source;
      // «من ادخل يظهر فوراً "متواجد الان" — المفروض من اغادر يظهر وقت
      // الدخول والخروج» (v6.59.65): السجل بس للي طلع (دخول + خروج + المدة).
      _days = _groupByDay(
        _presenceSessions(
          source.where(isRoomPresenceLogEntry),
        ).where((session) => session.leaveAt > 0).toList(),
        (session) => session.sortAt,
      );
    }
    return _days;
  }

  void _goToPage(int page) {
    setState(() => _page = page);
    if (scroll.positions.length == 1) scroll.jumpTo(0);
  }

  /// خيار «حذف السجل» (ويا «نسخ» و«حظر»): للماستر الرئيسي (6) والدعم الفني
  /// (8) بس — وصاحب البرنامج (9) فوكهم. السيرفر يتحقق هم.
  bool get _canClearPresence =>
      client.myRank == 6 ||
      client.myRank >= 8 ||
      client.isSupport ||
      client.isAppOwner;

  Future<void> _confirmClearPresence(BuildContext context) async {
    final sure = await showRefDialog<bool>(
      context,
      message: 'حذف سجل الدخول والخروج؟',
      actions: const [
        RefDialogAction<bool>('نعم', true),
        RefDialogAction<bool>('لا', false),
      ],
    );
    if (sure != true) return;
    client.clearPresenceLog();
    if (mounted) setState(() => _page = 0);
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (!client.roomPermission(
      'logs',
      legacyFallback: client.myRank == 3 || client.canManageRoomSettings,
    )) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'صلاحيتك غير كافية لعرض سجل الغرفة؛ للسوبر أدمن فأعلى',
            textAlign: TextAlign.center,
            style: TextStyle(color: _kDim, fontSize: 13),
          ),
        ),
      );
    }
    // كل دخول وخروج بحقل واحد مثل المرجع: الاسم، الدولة، رمز الجهاز،
    // وقت الانضمام، وقت المغادرة والمدة.
    final days = _presenceDays();
    final pages = days.length;
    _page = _page.clamp(0, pages - 1).toInt();
    final visible = days[_page].items;
    if (roohDesktop) return _desktopBody(context, days, visible);
    return Column(
      children: [
        Expanded(
          child: visible.isEmpty
              ? const Center(
                  child: Text(
                    'ماكو سجل دخول أو خروج',
                    style: TextStyle(color: _kDim, fontSize: 13),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView.separated(
                  controller: scroll,
                  padding: EdgeInsets.zero,
                  itemCount: visible.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFC9C9C9)),
                  itemBuilder: (context, index) {
                    final session = visible[index];
                    final real = !session.deviceId.startsWith('anon-');
                    final duration =
                        session.joinAt > 0 && session.leaveAt > 0
                        ? _refDuration(session.leaveAt - session.joinAt)
                        : '';
                    return InkWell(
                      onTapDown: (details) =>
                          _lastSettingsPointer = details.globalPosition,
                      onTap: real
                          ? () => _sessionMenu(context, client, session)
                          : null,
                      child: _refLogFrame(
                        children: [
                          _refLogName(
                            session.name,
                            color: _refRankNameColor(session.rank),
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 10,
                                child: Column(
                                  children: [
                                    _refLogCell('loc', session.country),
                                    _refLogCell(
                                      'device',
                                      deviceTypeLabel(session.platform),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 16,
                                child: _refLogCell(
                                  'id',
                                  _refDeviceCode(
                                    session.sn,
                                    real ? session.deviceId : '',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 14,
                                child: Column(
                                  children: [
                                    _refLogCell(
                                      'in',
                                      _refStamp(session.joinAt),
                                    ),
                                    _refLogCell(
                                      'out',
                                      session.leaveAt > 0
                                          ? _refStamp(session.leaveAt)
                                          : 'متواجد الآن',
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 12,
                                child: duration.isEmpty
                                    ? const SizedBox.shrink()
                                    : Padding(
                                        padding: const EdgeInsets.only(
                                          left: 22,
                                        ),
                                        child: _refLogCell('dur', duration),
                                      ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                    ),
                  ],
                ),
        ),
        _logPager(pages, visible.length, _dayLabel(days[_page].day)),
      ],
    );
  }

  /* ═══ سجل الخروج بالحاسبة (Capture14) ═══
   * رأس بلون الغرفة: الاسم | IP | الدولة | تاريخ الدخول | تاريخ الخروج |
   * المدة، وسطور 17 (الاسم بلون رتبته). تحت: «عدد السجلات» و«رقم الصفحة»
   * يسار، و«السابق»/«التالي» يمين (كل صفحة يوم). كلك يمين: نسخ، حظر جهاز،
   * مسح السجل. */
  Widget _desktopBody(
    BuildContext context,
    List<_DayPage<_PresenceSession>> days,
    List<_PresenceSession> visible,
  ) {
    final cp = _DeskCp.current();
    final pages = days.length;
    final total = days.fold<int>(0, (sum, day) => sum + day.items.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cpTableHeader(const [
          ('الاسم', 140),
          ('IP', 100),
          ('الدولة', 110),
          ('نوع الجهاز', 95),
          ('تاريخ الدخول', 135),
          ('تاريخ الخروج', 135),
          ('المدة', 60),
        ], cp.bar, height: 23),
        Expanded(
          child: visible.isEmpty
              ? const Center(
                  child: Text(
                    'ماكو سجل دخول أو خروج',
                    style: TextStyle(color: _kDim, fontSize: 13),
                  ),
                )
              : _cpTableBody(
                  controller: scroll,
                  count: visible.length,
                  itemExtent: 17,
                  builder: (context, index) {
                    final session = visible[index];
                    final real = !session.deviceId.startsWith('anon-');
                    final duration = session.joinAt > 0 && session.leaveAt > 0
                        ? _refDuration(session.leaveAt - session.joinAt)
                        : '';
                    return DesktopClickRow(
                      onSelect: () {
                        if (!identical(_selected, session)) {
                          setState(() => _selected = session);
                        }
                      },
                      onMenu: real
                          ? (position) {
                              _lastSettingsPointer = position;
                              unawaited(_sessionMenu(context, client, session));
                            }
                          : null,
                      child: _cpTableRow([
                        (
                          _cpCell(
                            session.name,
                            color: _refRankNameColor(session.rank),
                          ),
                          140,
                        ),
                        (
                          _cpCell(
                            _refDeviceCode(
                              session.sn,
                              real ? session.deviceId : '',
                            ),
                          ),
                          100,
                        ),
                        (_cpCell(session.country), 110),
                        (_cpCell(deviceTypeLabel(session.platform)), 95),
                        (_cpCell(_refStamp(session.joinAt)), 135),
                        (
                          _cpCell(
                            session.leaveAt > 0
                                ? _refStamp(session.leaveAt)
                                : 'متواجد الآن',
                          ),
                          135,
                        ),
                        (_cpCell(duration), 60),
                      ], selected: identical(_selected, session)),
                    );
                  },
                ),
        ),
        _cpPagerBar(
          cp,
          total: total,
          page: _page,
          pages: pages,
          onPrevious: _page > 0 ? () => _goToPage(_page - 1) : null,
          onNext: _page + 1 < pages ? () => _goToPage(_page + 1) : null,
        ),
      ],
    );
  }

  Widget _logPager(int pages, int total, String dayLabel) => Container(
    height: 36,
    decoration: BoxDecoration(
      color: _kToolbar,
      border: Border(top: BorderSide(color: _kBorder)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        _settingsPagerButton(
          Icons.chevron_left_rounded,
          _page > 0 ? () => _goToPage(_page - 1) : null,
        ),
        const SizedBox(width: 10),
        _settingsPagerButton(
          Icons.chevron_right_rounded,
          _page + 1 < pages ? () => _goToPage(_page + 1) : null,
        ),
        const Spacer(),
        Text(
          '$dayLabel — عدد السجلات: $total\nالصفحة: ${_page + 1} / $pages',
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: 10,
            height: 1.2,
            color: activeRoomTheme.barTextColor,
          ),
        ),
      ],
    ),
  );

  /// قائمة الضغط على حقل السجل مثل المرجع: نسخ، حظر الجهاز، حظر رقم الاي بي.
  /// «نسخ» ينسخ الحقل كامل مثل ما مبين بالصورة.
  Future<void> _sessionMenu(
    BuildContext context,
    VoiceClient client,
    _PresenceSession session,
  ) async {
    /* «اني ماستر عادي … من اضغط على اسم روت ماكو خيار حظر بس نسخ»: الحظر
     * من السجل بس على اللي رتبته أقل مني (نفس قاعدة السيرفر): الماستر
     * الرئيسي فوك الروت داخل غرفته، صاحب البرنامج ما ينحظر، والماستر
     * الرئيسي بس الدعم الفني يحظره. ونفسي ما أحظر نفسي. */
    final mine = client.myRank;
    // رتبته من السجل (السيرفر الجديد يحط الرتبة الحقيقية حتى بحقل الخروج)،
    // وإذا هسه متصل ناخذ رتبته الحالية إذا أعلى.
    var theirs = session.rank;
    for (final m in client.members) {
      if (m.deviceId == session.deviceId && m.role > theirs) theirs = m.role;
    }
    var outranks = mine > theirs;
    if (mine == 6 && theirs == 7) outranks = true;
    if (mine == 7 && theirs == 6) outranks = false;
    final isSelf = session.deviceId.isNotEmpty &&
        session.deviceId == client.selfDeviceId;
    final canBan =
        client.roomPermission('ban', legacyFallback: client.myRank >= 2) &&
        !isSelf &&
        theirs != 9 &&
        (theirs != 6 || mine == 8) &&
        outranks;
    // «حذف السجل» تحت «نسخ» و«حظر» — للماستر الرئيسي والدعم الفني.
    final choice = await _settingsDarkMenu(context, [
      ('copy', 'نسخ'),
      // حظر واحد موحّد: الجهاز (id / Android ID / SN) والاي بي سوية.
      if (canBan) ('ban_device', roohDesktop ? 'حظر جهاز' : 'حظر'),
      if (_canClearPresence)
        ('clear_presence', roohDesktop ? 'مسح السجل' : 'حذف السجل'),
    ]);
    if (!context.mounted) return;
    switch (choice) {
      case 'clear_presence':
        await _confirmClearPresence(context);
      case 'copy':
        final duration = session.joinAt > 0 && session.leaveAt > 0
            ? _refDuration(session.leaveAt - session.joinAt)
            : '';
        _copied(
          context,
          [
            session.name,
            [
              session.country,
              _refDeviceCode(session.sn, session.deviceId),
            ].where((part) => part.isNotEmpty).join('  '),
            if (session.joinAt > 0) 'انضم: ${_refStamp(session.joinAt)}',
            if (session.leaveAt > 0) 'غادر: ${_refStamp(session.leaveAt)}',
            if (duration.isNotEmpty) 'المدة: $duration',
          ].where((line) => line.isNotEmpty).join('\n'),
        );
      case 'ban_device':
        client.banIp(
          session.deviceId,
          ipFingerprint: session.ip,
          reason: 'من سجل الغرفة',
        );
    }
  }

}

/* ------------------------------------------------------------------ *
 *  ٤) المحظورون
 * ------------------------------------------------------------------ */

class _BansTab extends StatefulWidget {
  const _BansTab({required this.client, required this.scroll});
  final VoiceClient client;
  final ScrollController scroll;
  @override
  State<_BansTab> createState() => _BansTabState();
}

class _BansTabState extends State<_BansTab> {
  bool _showStopped = false;

  /// الحاسبة: الجهاز المختار بالجدول (و«حذف» يفك حظره).
  String? _selectedBan;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final client = widget.client;
    final canStop = client.roomPermission(
      'stop',
      legacyFallback: client.canModerate || client.canManageRoomSettings,
    );
    final canBan = client.roomPermission(
      'ban',
      legacyFallback: client.canModerate || client.canManageRoomSettings,
    );
    final canUnbanPage = client.roomPermission(
      'unban',
      legacyFallback: client.canModerate || client.canManageRoomSettings,
    );
    if (!canBan && !canUnbanPage && !canStop) {
      return const Center(
        child: Text(
          'صلاحيتك غير كافية لعرض قائمة الحظر',
          style: TextStyle(color: _kDim, fontSize: 13),
        ),
      );
    }
    if (roohDesktop) return _desktopBody(context, client);
    final all = client.banList;
    final list = _showStopped
        ? client.stoppedList
        : all;
    return Column(
      children: [
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text(
                    _showStopped
                        ? 'ماكو موقوفين حالياً'
                        : 'ماكو محظورين من هذي الغرفة',
                    style: const TextStyle(color: _kDim, fontSize: 14),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView.separated(
                  controller: widget.scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  itemCount: list.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFD1CAD6)),
                  itemBuilder: (context, index) {
                    final b = list[index];
                    final dev = (b['deviceId'] ?? '').toString();
                    final ip = (b['ip'] ?? b['ipAddress'] ?? '').toString();
                    final name = (b['name'] ?? 'عضو').toString();
                    final sn = (b['sn'] ?? '').toString();
                    final by = (b['byName'] ?? '').toString();
                    final country = (b['country'] ?? '').toString();
                    final at = (b['at'] as num?)?.toInt() ?? 0;
                    final expiry = b['expiresAt'] ?? b['until'];
                    final canRemove = _showStopped
                        ? canStop
                        : client.roomPermission(
                            'unban',
                            legacyFallback:
                                client.myRank == 3 ||
                                client.canManageRoomSettings,
                          );
                    // الجهاز والاي بي بحقل واحد.
                    final deviceCode = _refDeviceCode(
                      sn,
                      dev.startsWith('fake-') ? '' : dev,
                    );
                    final code = ip.isEmpty
                        ? deviceCode
                        : '$deviceCode  IP:$ip';
                    // حقل واحد مثل المرجع، والضغط عليه يطلع القائمة.
                    return InkWell(
                      onTapDown: (details) =>
                          _lastSettingsPointer = details.globalPosition,
                      onTap: dev.isEmpty
                          ? null
                          : () async {
                              final choice = await _settingsDarkMenu(context, [
                                if (canRemove)
                                  (
                                    'unban',
                                    _showStopped
                                        ? 'الغاء الايقاف'
                                        : 'فك الحظر',
                                  ),
                              ]);
                              switch (choice) {
                                case 'unban':
                                  if (_showStopped) {
                                    client.unstopMember(dev);
                                  } else {
                                    client.unban(dev);
                                  }
                              }
                            },
                      child: _refLogFrame(
                        children: [
                          _refLogName(name),
                          Row(
                            children: [
                              Expanded(
                                flex: 10,
                                child: _refLogCell('loc', country),
                              ),
                              Expanded(
                                flex: 16,
                                child: _refLogCell('id', code),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 10,
                                child: _refLogCell('by', by),
                              ),
                              Expanded(
                                flex: 16,
                                child: _refLogCell(
                                  'dur',
                                  _showStopped
                                      ? 'موقوف'
                                      : expiry == null
                                      ? 'Forever'
                                      : _banExpiry(expiry),
                                ),
                              ),
                            ],
                          ),
                          _refLogCell('time', _refStamp(at)),
                        ],
                      ),
                    );
                  },
                ),
                    ),
                  ],
                ),
        ),
        _banFilterBar(),
      ],
    );
  }

  /* ═══ المحظورين بالحاسبة (Capture10) ═══
   * تبويب «الأجهزة المحظورة» بس («فقط خيار المحظورين» — بلا IPs والدول)،
   * رأس فاتح: الاسم | IP | الدولة | اسم المشرف | التاريخ | المتبقي، وسطور
   * 17. الكلك يختار السطر، و«حذف» تحت يفك حظره (والكلك اليمين: حذف، نسخ). */
  Widget _desktopBody(BuildContext context, VoiceClient client) {
    final cp = _DeskCp.current();
    final list = client.banList;
    final canUnban = client.roomPermission(
      'unban',
      legacyFallback: client.myRank == 3 || client.canManageRoomSettings,
    );
    Map<String, dynamic>? selected;
    for (final ban in list) {
      final dev = (ban['deviceId'] ?? '').toString();
      if (dev.isNotEmpty && dev == _selectedBan) {
        selected = ban;
        break;
      }
    }
    final picked = selected;
    void unban(Map<String, dynamic> ban) {
      final dev = (ban['deviceId'] ?? '').toString();
      if (dev.isEmpty) return;
      client.unban(dev);
      setState(() => _selectedBan = null);
    }

    String codeOf(Map<String, dynamic> ban) {
      final dev = (ban['deviceId'] ?? '').toString();
      return _refDeviceCode(
        (ban['sn'] ?? '').toString(),
        dev.startsWith('fake-') ? '' : dev,
      );
    }

    String leftOf(Map<String, dynamic> ban) {
      final expiry = ban['expiresAt'] ?? ban['until'];
      return expiry == null ? 'Forever' : _banExpiry(expiry);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 32,
          decoration: BoxDecoration(
            color: cp.bar,
            border: const Border(bottom: BorderSide(color: _DeskCp.line)),
          ),
          alignment: Alignment.bottomLeft,
          child: _cpBanTab(cp),
        ),
        _cpTableHeader(const [
          ('الاسم', 129),
          ('IP', 101),
          ('الدولة', 120),
          ('اسم المشرف', 129),
          ('التاريخ', 130),
          ('المتبقي', 82),
        ], cp.header),
        Expanded(
          child: list.isEmpty
              ? const Center(
                  child: Text(
                    'ماكو محظورين من هذي الغرفة',
                    style: TextStyle(color: _kDim, fontSize: 13),
                  ),
                )
              : _cpTableBody(
                  controller: widget.scroll,
                  count: list.length,
                  itemExtent: 17,
                  builder: (context, index) {
                    final ban = list[index];
                    final dev = (ban['deviceId'] ?? '').toString();
                    final name = (ban['name'] ?? 'عضو').toString();
                    final stamp = _refStamp((ban['at'] as num?)?.toInt() ?? 0);
                    return DesktopClickRow(
                      onSelect: () {
                        if (_selectedBan != dev) {
                          setState(() => _selectedBan = dev);
                        }
                      },
                      onMenu: (position) async {
                        _lastSettingsPointer = position;
                        final choice = await _settingsDarkMenu(context, [
                          if (canUnban && dev.isNotEmpty) ('unban', 'حذف'),
                          ('copy', 'نسخ'),
                        ]);
                        if (!context.mounted) return;
                        if (choice == 'unban') unban(ban);
                        if (choice == 'copy') {
                          _copied(
                            context,
                            [
                              name,
                              codeOf(ban),
                              (ban['country'] ?? '').toString(),
                              (ban['byName'] ?? '').toString(),
                              stamp,
                              leftOf(ban),
                            ].where((part) => part.isNotEmpty).join('  '),
                          );
                        }
                      },
                      child: _cpTableRow([
                        (_cpCell(name), 129),
                        (_cpCell(codeOf(ban)), 101),
                        (_cpCell((ban['country'] ?? '').toString()), 120),
                        (_cpCell((ban['byName'] ?? '').toString()), 129),
                        (_cpCell(stamp), 130),
                        (_cpCell(leftOf(ban)), 82),
                      ], selected: dev.isNotEmpty && dev == _selectedBan),
                    );
                  },
                ),
        ),
        _cpBottomBar(
          cp,
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              const Spacer(),
              _cpButton(
                cp,
                'cp_delete',
                'حذف',
                canUnban && picked != null ? () => unban(picked) : null,
              ),
              const SizedBox(width: 22),
            ],
          ),
        ),
      ],
    );
  }

  Widget _banFilterBar() => Container(
    height: 48,
    decoration: BoxDecoration(
      color: _kToolbar,
      border: Border(top: BorderSide(color: _kBorder, width: 2)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          Expanded(
            child: _banFilter(
              'Banned ${widget.client.banList.length}',
              !_showStopped,
              () => setState(() => _showStopped = false),
            ),
          ),
          if (widget.client.roomPermission(
                'stop',
                legacyFallback:
                    widget.client.canModerate ||
                    widget.client.canManageRoomSettings,
              ) &&
              widget.client.stoppedList.isNotEmpty)
            Expanded(
              child: _banFilter(
                'Stopped ${widget.client.stoppedList.length}',
                _showStopped,
                () => setState(() => _showStopped = true),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _banFilter(String label, bool selected, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: SizedBox(
      height: 40,
      child: Row(
        children: [
          Icon(
            selected
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: selected ? _kAction : _kDim,
            size: 18,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _kText,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  String _banExpiry(Object raw) {
    final value = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
    if (value <= 0) return raw.toString();
    final left = DateTime.fromMillisecondsSinceEpoch(value)
        .difference(DateTime.now());
    if (left.isNegative) return 'Expired';
    if (left.inDays > 0) return '${left.inDays} days';
    if (left.inHours > 0) return '${left.inHours} hours';
    return '${left.inMinutes.clamp(1, 59)} mins';
  }
}

/* ------------------------------------------------------------------ *
 *  ٥) الموقوفون
 * ------------------------------------------------------------------ */

class _StoppedTab extends StatelessWidget {
  const _StoppedTab({required this.client, required this.scroll});
  final VoiceClient client;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (!client.roomPermission(
      'stop',
      legacyFallback: client.canModerate || client.canManageRoomSettings,
    )) {
      return const Center(
        child: Text(
          'صلاحيتك غير كافية لعرض الموقوفين',
          style: TextStyle(color: _kDim, fontSize: 13),
        ),
      );
    }
    final list = client.stoppedList;
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'ماكو موقوفين حالياً',
          style: TextStyle(color: _kDim, fontSize: 14),
        ),
      );
    }
    return ListView.separated(
      controller: scroll,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      itemCount: list.length,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, color: Color(0xFFD1CAD6)),
      itemBuilder: (context, index) {
        final e = list[index];
        final dev = (e['deviceId'] ?? '').toString();
        final name = (e['name'] ?? 'عضو').toString();
        final sn = (e['sn'] ?? '').toString();
        final by = (e['byName'] ?? '').toString();
        final reason = (e['reason'] ?? '').toString();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                Image.asset(
                  'assets/settings_icons/micmute.png',
                  width: 22,
                  height: 22,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _kText,
                        ),
                      ),
                      Text(
                        '${sn.isEmpty ? 'جهاز $dev' : 'جهاز $sn'}${by.isEmpty ? '' : ' — أوقفه $by'}${reason.isEmpty ? '' : ' — $reason'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: _kDim),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => client.unstopMember(dev),
                  tooltip: 'إلغاء الإيقاف',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  icon: const Icon(
                    Icons.play_circle_fill_rounded,
                    color: _kGreen,
                    size: 21,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/* ================================================================== *
 *  إعدادات الغرفة — شاشة التحكم الكاملة
 * ================================================================== */

/* ================================================================== *
 *  منتقي الرتب
 * ================================================================== */

class _RankOption {
  const _RankOption(this.value, this.label, this.perms);
  final String value;
  final String label;
  Color get color => _accountRankColor(value);
  final List<String> perms;
}

/// الرتب العادية التي يمكن منحها داخل الغرفة. ROOT والدعم واللوحة
/// ليست خيارات إنشاء عادية؛ السوبر يمنح الأزرق فقط، والماستر فأعلى يملك
/// جميع الألوان العادية.
const _kRoomRanks = <_RankOption>[
  _RankOption('member', 'Member', [
    'حساب ممبر بلون بنفسجي فقط وبدون صلاحيات إشرافية',
  ]),
  _RankOption('admin', 'Admin', [
    'صلاحيات إدارة الغرفة والحسابات والإعدادات',
    'يستطيع إدارة الأعضاء الأقل رتبة',
  ]),
  _RankOption('super', 'Super Admin', [
    'حظر وطرد وإيقاف وفك حظر الأعضاء الأقل رتبة',
    'يشوف سجل الغرفة',
    'لا يحظر الماستر أو الرتب الأعلى ولا يدير إعدادات الروم',
  ]),
  _RankOption('master', 'Master', [
    'صلاحيات إدارة الغرفة كاملة',
    'الماستر الرئيسي المحمي هو حساب الغرفة الأساسي',
  ]),
  _RankOption('gmaster', 'Master (Girl)', [
    'صلاحيات إدارة الغرفة كاملة مثل الماستر',
    'اللون وردي للتمييز',
  ]),
  /* ⚠️ **«صاحب الروم» ما تظهر بالقائمة.**
   *
   * المستخدم: «صاحب روم ما تظهر حتى بقائمة الحسابات، فقط من اسوي غرفة
   * يظهرلي master ورمز انطيهن صاحب غرفة».
   *
   * فرتبة صاحب الروم **تنخلق تلقائياً وية الغرفة**، وتنعطى لصاحبها
   * كاسم مستخدم ورمز — ما ينزّلها أحد من القائمة.
   */
];

List<_RankOption> _grantableRoomRanks(int rank) {
  if (rank == 3) {
    return _kRoomRanks
        .where((r) => r.value == 'member' || r.value == 'admin')
        .toList();
  }
  if ([4, 5, 6, 7, 8, 9].contains(rank)) return _kRoomRanks;
  return const [];
}
