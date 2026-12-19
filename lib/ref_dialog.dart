import 'dart:async';

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'rooh_text.dart';
import 'i18n.dart';
import 'desktop_flag.dart';
import 'desktop_window.dart';
import 'room_theme.dart';

/* ═══ مقاسات نوافذ المرجع — مقاسة بالبكسل من صور «مغادرة الغرفة» و«متاح
 * للأسماء المسجلة فقط» و«الرسائل الخاصة معطلة» ═══
 * • النافذة بعرض الشاشة، بدون زوايا مدوّرة، بوسط الشاشة.
 * • خط رمادي #888888 فوك وجوه النافذة (الحواف)، وظل ناعم برّاها.
 * • القسم الأبيض بيه الكلام يمين، وتحته خط #CCCCCC ثم شريط #F5F5F5.
 * • الأزرار وردي #D376A5 بحجم 91.5×39 وحافة جوه أغمق، والكلام أسود.
 * • الخلفية وراء النافذة بيضاء شفافة 35%. */
const Color _kRefEdge = Color(0xFF888888);
const Color _kRefSeparator = Color(0xFFCCCCCC);
const Color _kRefBar = Color(0xFFF5F5F5);
const Color _kRefButton = Color(0xFFD376A5);
const Color _kRefButtonEdge = Color(0xFFBF6392);
const Color _kRefButtonText = Color(0xFF1A0A12);
final Color _kRefBarrier = Colors.white.withValues(alpha: 0.35);

/// إطار النافذة المرجعية: حواف رمادية فوك وجوه وظل، بعرض الشاشة.
Widget _refDialogFrame({required Widget child}) => Material(
  color: Colors.white,
  elevation: 8,
  shadowColor: const Color(0x99000000),
  child: Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      border: Border(
        top: BorderSide(color: _kRefEdge, width: 0.8),
        bottom: BorderSide(color: _kRefEdge, width: 0.8),
      ),
    ),
    child: Directionality(textDirection: roohUiDirection, child: child),
  ),
);

/// شريط الأزرار الرمادي تحت النافذة (الأزرار من اليمين).
Widget _refButtonBar(List<Widget> buttons) => Container(
  decoration: const BoxDecoration(
    color: _kRefBar,
    border: Border(top: BorderSide(color: _kRefSeparator, width: 0.8)),
  ),
  padding: const EdgeInsetsDirectional.fromSTEB(12, 5.5, 12, 6.5),
  child: Row(
    children: [
      for (var i = 0; i < buttons.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        buttons[i],
      ],
    ],
  ),
);

/// زر داخل نافذة التأكيد المرجعية (وردي بحواف شبه مربعة).
class RefDialogAction<T> {
  const RefDialogAction(this.label, this.value);
  final String label;
  final T value;
}

/// نافذة التأكيد بنفس شكل الصور المرجعية: شريط أبيض بعرض الشاشة كله بوسطها،
/// النص على اليمين، وتحته شريط رمادي فاتح بيه الأزرار الوردية من اليمين.
///
/// تُستعمل لـ«هل تريد مغادرة الغرفة ؟»، «متاح للأسماء المسجلة فقط»،
/// «يرجى ادخال كلمة مرور صحيحة» وكل تنبيه قصير مشابه.
Future<T?> showRefDialog<T>(
  BuildContext context, {
  required String message,
  required List<RefDialogAction<T>> actions,
  bool barrierDismissible = true,
  bool bold = true,
  Widget? desktopIcon,
  bool desktopLtrLines = false,
}) {
  if (roohDesktop) {
    return _showDesktopRefDialog<T>(
      context,
      message: message,
      actions: actions,
      barrierDismissible: barrierDismissible,
      icon: desktopIcon,
      ltrLines: desktopLtrLines,
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'إغلاق',
    barrierColor: _kRefBarrier,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (dialogContext, _, _) => Center(
      child: _refDialogFrame(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 6.5, 16),
              child: Text(
                message,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: const Color(0xFF111111),
                  fontSize: 19,
                  height: 1.65,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            _refButtonBar([
              for (final action in actions)
                _RefDialogButton(
                  label: action.label,
                  onTap: () => Navigator.of(dialogContext).pop(action.value),
                ),
            ]),
          ],
        ),
      ),
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// تنبيه بزر «موافق» واحد.
Future<void> showRefNotice(
  BuildContext context,
  String message, {
  bool bold = true,
}) => showRefDialog<bool>(
  context,
  message: message,
  bold: bold,
  actions: const [RefDialogAction<bool>('موافقة', true)],
);

/// سؤال «نعم / لا». يرجّع true فقط عند «نعم».
Future<bool> showRefConfirm(BuildContext context, String message) async {
  final answer = await showRefDialog<bool>(
    context,
    message: message,
    actions: const [
      RefDialogAction<bool>('نعم', true),
      RefDialogAction<bool>('لا', false),
    ],
  );
  return answer == true;
}

class _RefDialogButton extends StatelessWidget {
  const _RefDialogButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _kRefButton,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(1.5)),
        side: BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 91.5,
          height: 39,
          alignment: Alignment.center,
          // الحافة الجوّانية أغمق شوية مثل زر المرجع.
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: _kRefButtonEdge, width: 2),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                color: _kRefButtonText,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// نافذة كتابة مثل المرجع («رسالة عامة»): عنوان، مربع كتابة، خيار تأشير،
/// وشريط رمادي بزرّين «ارسال» و«الغاء».
/// ترجع null إذا الغاء، وإلا (النص، حالة التأشير).
Future<(String, bool)?> showRefComposeDialog(
  BuildContext context, {
  required String title,
  String hint = 'اكتب رسالة',
  String? checkboxLabel,
  String sendLabel = 'ارسال',
  String cancelLabel = 'الغاء',
}) {
  final controller = TextEditingController();
  var checked = false;
  if (roohDesktop) {
    return _showDesktopComposeDialog(
      context,
      title: title,
      hint: hint,
      checkboxLabel: checkboxLabel,
      sendLabel: sendLabel,
      cancelLabel: cancelLabel,
      controller: controller,
    );
  }
  return showGeneralDialog<(String, bool)>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق',
    barrierColor: _kRefBarrier,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (dialogContext, _, _) => StatefulBuilder(
      builder: (dialogContext, setLocal) {
        void send() {
          final text = controller.text.trim();
          if (text.isEmpty) return;
          Navigator.of(dialogContext).pop((text, checked));
        }

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(dialogContext).bottom,
          ),
          child: Center(
          child: _refDialogFrame(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 6.5, 8),
                      child: Text(
                        title,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xFF111111),
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        minLines: 3,
                        maxLines: 5,
                        maxLength: 500,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(
                          fontSize: 17,
                          color: Color(0xFF111111),
                        ),
                        decoration: InputDecoration(
                          hintText: hint,
                          counterText: '',
                          hintStyle: const TextStyle(
                            color: Color(0xFFB5B5B5),
                            fontSize: 17,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(5),
                            borderSide: const BorderSide(
                              color: Color(0xFF9E9E9E),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(5),
                            borderSide: const BorderSide(
                              color: Color(0xFF757575),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (checkboxLabel != null)
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: InkWell(
                          onTap: () => setLocal(() => checked = !checked),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 4, 10, 10),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: checked,
                                  activeColor: _kRefButton,
                                  side: const BorderSide(
                                    color: Color(0xFF333333),
                                    width: 1.6,
                                  ),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (v) =>
                                      setLocal(() => checked = v ?? false),
                                ),
                                Text(
                                  checkboxLabel,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    color: Color(0xFF111111),
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 14),
                    _refButtonBar([
                      _RefDialogButton(label: sendLabel, onTap: send),
                      _RefDialogButton(
                        label: cancelLabel,
                        onTap: () => Navigator.of(dialogContext).pop(),
                      ),
                    ]),
                  ],
                ),
          ),
          ),
        );
      },
    ),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  ).whenComplete(
    () => Future<void>.delayed(
      const Duration(milliseconds: 400),
      controller.dispose,
    ),
  );
}

/// زر وردي مثل أزرار نوافذ المرجع (للاستعمال بالشاشات الثانية).
class RefDialogButton extends StatelessWidget {
  const RefDialogButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _RefDialogButton(label: label, onTap: onTap);
}

/* ═══════════════════════ «تبليغ» مثل المرجع ═══════════════════════
 * مقاسة من صورة «هل تريد التبليغ عن هذه الغرفة ؟»: نافذة أندرويد بيضاء
 * بزوايا شبه حادة، الخلفية سوداء 60%، العنوان «تبليغ» والسؤال يمين،
 * وأزرار خضراء-زرقاء ‎#018577‎: «نعم» و«لا» يمين و«الغاء» يسار. */
const Color _kRefTeal = Color(0xFF018577);
const Color _kRefInk = Color(0xFF212121);

/// ترجع true بس إذا اختار «نعم».
Future<bool> showRefReportDialog(BuildContext context, String question) async {
  Widget button(BuildContext ctx, String label, bool? value) => TextButton(
    onPressed: () => Navigator.of(ctx).pop(value),
    style: TextButton.styleFrom(
      foregroundColor: _kRefTeal,
      minimumSize: const Size(64, 42),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: const RoundedRectangleBorder(),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: _kRefTeal,
        fontSize: 18.5,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (ctx) => Directionality(
      textDirection: roohUiDirection,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        titlePadding: const EdgeInsets.fromLTRB(24, 26, 26, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 22, 26, 34),
        actionsPadding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
        title: const Text(
          'تبليغ',
          style: TextStyle(
            color: _kRefInk,
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          question,
          style: const TextStyle(color: _kRefInk, fontSize: 18.5),
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button(ctx, 'نعم', true),
              const SizedBox(width: 4),
              button(ctx, 'لا', false),
            ],
          ),
          button(ctx, 'الغاء', null),
        ],
      ),
    ),
  );
  return result == true;
}

/* ═══════════════════ «تحميل الملف الشخصي» مثل المرجع ═══════════════════
 * مقاسة من فيديو المرجع: نافذة بيضاء ~346 عرض و~87 ارتفاع، الدائرة
 * الدوّارة خضراء-زرقاء يسار والكلام يمين، والخلفية تعتم. تطلع بتلاشي وتختفي
 * لحظة ما تجهز البيانات وتنفتح الصفحة وراها. */
/// يعرض نافذة التحميل لحد ما يخلص [task] (أقلها [minimum]) ويرجع نتيجته،
/// أو null إذا فشل أو طوّل أكثر من [timeout].
Future<T?> showRefLoadingDialog<T>(
  BuildContext context,
  String text,
  Future<T> task, {
  Duration minimum = const Duration(milliseconds: 300),
  Duration timeout = const Duration(seconds: 15),
}) async {
  final navigator = Navigator.of(context);
  final route = RawDialogRoute<void>(
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    barrierLabel: text,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (dialogContext, _, _) => _RefLoadingBox(text: text),
    transitionBuilder: (dialogContext, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
  unawaited(navigator.push<void>(route));
  T? result;
  try {
    final results = await Future.wait<Object?>(<Future<Object?>>[
      task.timeout(timeout),
      Future<Object?>.delayed(minimum),
    ]);
    result = results.first as T?;
  } catch (_) {
    result = null;
  }
  if (route.isCurrent) {
    navigator.pop();
  } else if (route.isActive) {
    navigator.removeRoute(route);
  }
  return result;
}

class _RefLoadingBox extends StatelessWidget {
  const _RefLoadingBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 27),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: Colors.white,
            elevation: 12,
            shadowColor: Colors.black,
            surfaceTintColor: Colors.transparent,
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 87,
              width: double.infinity,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    const SizedBox(width: 34),
                    const SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        strokeWidth: 3.6,
                        color: _kRefTeal,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        text,
                        maxLines: 2,
                        textAlign: TextAlign.right,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          color: _kRefInk,
                          fontSize: 18,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    const SizedBox(width: 27),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ═══════════════════════ التوست مثل المرجع ═══════════════════════
 * «تم التبليغ»: حبة رمادية غامقة ‎#59595B‎ بحواف مدوّرة كاملة، الكلام
 * أبيض، وأيقونة البرنامج بدائرة يمين الكلام — فوك شريط الكتابة شوية. */
OverlayEntry? _refToastEntry;

void showRefToast(
  BuildContext context,
  String text, {
  Duration duration = const Duration(milliseconds: 2600),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null || text.trim().isEmpty) return;
  _refToastEntry?.remove();
  _refToastEntry = null;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _RefToast(
      text: text,
      duration: duration,
      onDone: () {
        if (_refToastEntry == entry) _refToastEntry = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _refToastEntry = entry;
  overlay.insert(entry);
}

class _RefToast extends StatefulWidget {
  const _RefToast({
    required this.text,
    required this.duration,
    required this.onDone,
  });
  final String text;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_RefToast> createState() => _RefToastState();
}

class _RefToastState extends State<_RefToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.duration, () async {
      if (!mounted) return;
      await _fade.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Positioned(
      left: 24,
      right: 24,
      bottom: (keyboard > 0 ? keyboard : bottom) + 64,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fade,
          child: Center(
            child: Material(
              color: const Color(0xFF59595B),
              shape: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 21, 14),
                child: Directionality(
                  textDirection: roohUiDirection,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // أيقونة البرنامج بدائرة (مثل أيقونة التطبيق بالتوست).
                      Container(
                        width: 24.5,
                        height: 24.5,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(2.5),
                        child: Container(
                          decoration: const BoxDecoration(
                            color: _kRefButton,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.mic_rounded,
                            color: Colors.white,
                            size: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          widget.text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18.5,
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/* ═══ نافذة الرسالة بالحاسبة (الصورة 29) ═══
 * شريط أبيض بالشعار و«ملتقانا الصوتي» وزر الاغلاق الأحمر، وجوّه مثلث التنبيه
 * الأصفر والكلام (أول سطر عريض)، وتحت شريط بلون الغرفة بيه الأزرار. */
Future<T?> _showDesktopRefDialog<T>(
  BuildContext context, {
  required String message,
  required List<RefDialogAction<T>> actions,
  required bool barrierDismissible,
  Widget? icon,
  bool ltrLines = false,
}) {
  final lines = message.trim().split('\n');
  final title = lines.first.trim();
  final rest = lines.skip(1).join('\n').trim();
  final question = actions.length > 1;
  // برّا الغرف (أخطاء الدخول، الصورة 54): الشعار فوك والعنوان أحمر، بلا
  // مثلث. داخل الغرفة (الصورة 29): مثلث التنبيه يسار والكلام جنبه.
  final logoStyle = !activeRoomTheme.isRoomActive && icon == null && !question;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'إغلاق',
    // مثل Lgana: اللي ورا النافذة يبقى مثل ما هو (بلا تعتيم).
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 100),
    pageBuilder: (dialogContext, _, _) => Center(
      // «سحب التحذير يمين أو يسار أو فوك»: تنسحب من شريط عنوانها.
      child: DesktopMovableWindow(
      child: Material(
        color: Colors.white,
        elevation: 10,
        shadowColor: const Color(0x88000000),
        child: Container(
          width: 380,
          decoration: BoxDecoration(
            border: Border.all(
              color: Color.lerp(activeRoomTheme.interfaceColor, Colors.black, 0.25)!,
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesktopWindowTitleBar(
                title: 'ملتقانا الصوتي',
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              if (logoStyle)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Image.asset(
                          'assets/reference_icons/logo256.png',
                          width: 64,
                          height: 64,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          title,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFC0161D),
                          ),
                        ),
                      ),
                      if (rest.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            rest,
                            textDirection: TextDirection.rtl,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF444444),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
                child: Row(
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon ??
                        Icon(
                          question ? Icons.help : Icons.warning,
                          size: 34,
                          color: question
                              ? const Color(0xFF2E7BD6)
                              : const Color(0xFFE5B800),
                        ),
                    const SizedBox(width: 12),
                    Expanded(
                      /* الكلام جنب الأيقونة يسار (مثل الصور 29 و66). «من
                       * ادوس عرض معلومات المستخدم ديطلع يمنة — مفروض يسرة»:
                       * قبل العمود كان «يبدي» من اليمين (اتجاه البرنامج)،
                       * فالسطور تلزق يمين. هسه العمود يسار لليمين: العنوان
                       * والسطور يبدون من اليسار، والسطور داخلة شوية مثل
                       * الصورة. */
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              textAlign: TextAlign.left,
                              textDirection: TextDirection.rtl,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF111111),
                                height: 1.4,
                              ),
                            ),
                            if (rest.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Text(
                                  rest,
                                  textAlign: TextAlign.left,
                                  // معلومات المستخدم: كل سطر يسار لليمين مثل
                                  // Lgana («الاسم : …»، «IP : …»).
                                  textDirection: ltrLines
                                      ? TextDirection.ltr
                                      : TextDirection.rtl,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF222222),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              DesktopWindowFooter(
                buttons: [
                  for (final action in actions)
                    (
                      action.label == 'موافقة' ? 'موافق' : action.label,
                      () => Navigator.of(dialogContext).pop(action.value),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    ),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}


/* ═══ «رسالة عامة» / «ارسال تحذير» بالحاسبة (الصورة 65) ═══
 * شريط بلون الغرفة بالسماعة والعنوان وزر الاغلاق الأحمر، «الرسالة :»
 * ومربع كتابة كبير، ومربع التأشير (ارسال للمشرفين فقط)، وتحت الأزرار. */
Future<(String, bool)?> _showDesktopComposeDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String? checkboxLabel,
  required String sendLabel,
  required String cancelLabel,
  required TextEditingController controller,
}) {
  var checked = false;
  final bar = activeRoomTheme.interfaceColor;
  final barText = activeRoomTheme.actionTextColor;
  return showGeneralDialog<(String, bool)>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق',
    barrierColor: const Color(0x14000000),
    transitionDuration: const Duration(milliseconds: 100),
    pageBuilder: (dialogContext, _, _) => StatefulBuilder(
      builder: (dialogContext, setLocal) {
        void send() {
          final text = controller.text.trim();
          if (text.isEmpty) return;
          Navigator.of(dialogContext).pop((text, checked));
        }

        return Center(
          child: DesktopMovableWindow(
          child: Material(
            color: bar,
            elevation: 10,
            child: Container(
              width: 400,
              decoration: BoxDecoration(
                border: Border.all(color: Color.lerp(bar, Colors.black, 0.3)!),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 30,
                    padding: const EdgeInsets.only(left: 6, right: 4),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        Expanded(
                          child: DesktopWindowDragArea(
                            child: Row(
                              textDirection: TextDirection.ltr,
                              children: [
                                Icon(Icons.headphones, size: 18, color: barText),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    title,
                                    textAlign: TextAlign.left,
                                    textDirection: TextDirection.rtl,
                                    style: TextStyle(fontSize: 12.5, color: barText),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        DesktopRedCloseButton(
                          onTap: () => Navigator.of(dialogContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    color: Colors.white,
                    margin: const EdgeInsets.fromLTRB(5, 0, 5, 0),
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'الرسالة :',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
                          ),
                          const SizedBox(height: 4),
                          TextField(
                            controller: controller,
                            autofocus: true,
                            minLines: 4,
                            maxLines: 4,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: hint,
                              isDense: true,
                              contentPadding: const EdgeInsets.all(6),
                              border: const OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                                borderSide: BorderSide(color: Color(0xFFBDBDBD)),
                              ),
                              enabledBorder: const OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                                borderSide: BorderSide(color: Color(0xFFBDBDBD)),
                              ),
                            ),
                          ),
                          if (checkboxLabel != null) ...[
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () => setLocal(() => checked = !checked),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    checked
                                        ? Icons.check_box
                                        : Icons.check_box_outline_blank,
                                    size: 17,
                                    color: checked
                                        ? const Color(0xFF1F6FC5)
                                        : const Color(0xFF555555),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    checkboxLabel,
                                    textDirection: TextDirection.rtl,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF111111),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  DesktopWindowFooter(
                    buttons: [
                      (sendLabel, send),
                      (cancelLabel, () => Navigator.of(dialogContext).pop()),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ),
        );
      },
    ),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}
