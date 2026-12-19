import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show
        PointerDownEvent,
        kDoubleTapSlop,
        kDoubleTapTimeout,
        kPrimaryButton,
        kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'desktop_flag.dart';
import 'rooh_text.dart';
import 'room_theme.dart';

/* ═══ نوافذ الحاسبة ═══
 * «كلشي نفس الصور»: بالحاسبة الصفحات الثانية (الاعدادات، الملف الشخصي،
 * لوحة التحكم، تغيير كلمة المرور…) تطلع نافذة بالنص بإطار وظل — مثل نوافذ
 * Lgana — فوك الغرفة، مو صفحة تغطي البرنامج كله. بالهاتف: نفس صفحة الهاتف
 * (MaterialPageRoute) بالضبط. */
Route<T> roohPageRoute<T>({
  required WidgetBuilder builder,
  RouteSettings? settings,
  bool fullscreenDialog = false,
  Size? desktopSize,
  Color? desktopBorder,
  bool desktopModeless = false,
  // النافذة تغيّر حجمها وهي مفتوحة (مثل «أنا»: تبويب كلمة المرور أقصر).
  ValueNotifier<Size>? desktopSizeNotifier,
}) {
  if (!roohDesktop) {
    return MaterialPageRoute<T>(
      builder: builder,
      settings: settings,
      fullscreenDialog: fullscreenDialog,
    );
  }
  return DesktopWindowRoute<T>(
    builder: builder,
    settings: settings,
    size: desktopSize,
    borderColor: desktopBorder,
    modeless: desktopModeless,
    sizeNotifier: desktopSizeNotifier,
  );
}

class DesktopWindowRoute<T> extends PopupRoute<T> {
  DesktopWindowRoute({
    required this.builder,
    this.size,
    this.borderColor,
    this.modeless = false,
    this.sizeNotifier,
    super.settings,
  });

  final WidgetBuilder builder;
  final Size? size;

  /// إذا موجود: حجم النافذة يمشي وياه (الصفحة نفسها تبقى بحالتها).
  final ValueNotifier<Size>? sizeNotifier;

  /// حافة النافذة (لوحة التحكم: بنية مثل Lgana).
  final Color? borderColor;

  /* «من افتح لوحة التحكم ما اكدر اضغط على العام — مفروض اكدر اضغط على
   * الخلفية والوحة مفتوحة طبيعي»: النافذة modeless — ماكو حاجز وراها، فالغرفة
   * (العام، الأعضاء، الكتابة) تنضغط وهي مفتوحة. الضغط برّا النافذة يروح للغرفة. */
  final bool modeless;

  /// مثل نوافذ Lgana: الغرفة ورا النافذة تبقى مثل ما هي (بلا تعتيم) — وبالنوافذ
  /// العادية ما تنضغط لحد ما النافذة تتسكر.
  @override
  Color? get barrierColor => null;

  @override
  Widget buildModalBarrier() =>
      modeless ? const SizedBox.shrink() : super.buildModalBarrier();

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => 'إغلاق';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final screen = MediaQuery.sizeOf(context);
    Widget frame(Size wanted, Widget page) => DesktopWindowFrame(
      // البرنامج مصغّر (حجم 0): ما نسوي عرض سالب (يطيح النافذة ويرجعها
      // لأول تبويب) — v6.59.63.
      width: math.max(160.0, math.min(wanted.width, screen.width - 40)),
      height: math.max(120.0, math.min(wanted.height, screen.height - 40)),
      borderColor: borderColor,
      child: page,
    );
    final notifier = sizeNotifier;
    return Center(
      child: DesktopMovableWindow(
        child: notifier == null
            ? frame(size ?? const Size(620, 660), Builder(builder: builder))
            : ValueListenableBuilder<Size>(
                valueListenable: notifier,
                child: Builder(builder: builder),
                builder: (_, wanted, page) => frame(wanted, page!),
              ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );
}

/// إطار النافذة: حافة رمادية وظل، والصفحة جوّه (بعنوانها وزر رجوعها).
class DesktopWindowFrame extends StatelessWidget {
  const DesktopWindowFrame({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    this.borderColor,
  });

  final double width;
  final double height;
  final Widget child;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        border: borderColor == null
            ? Border.all(color: const Color(0xFF8E6F7D), width: 1.2)
            : Border.all(color: borderColor!),
        boxShadow: const [
          BoxShadow(color: Color(0x44000000), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      // الصفحة تحسب نفسها بحجم النافذة (مو بحجم الشاشة).
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: Size(width, height),
          padding: EdgeInsets.zero,
          viewPadding: EdgeInsets.zero,
          viewInsets: EdgeInsets.zero,
        ),
        child: child,
      ),
    );
  }
}


/* ═══ شريط عنوان نوافذ Lgana (الصور 21 و29 و35…) ═══
 * أبيض رفيع: الشعار والعنوان يسار، وزر الاغلاق الأحمر يمين. */
class DesktopWindowTitleBar extends StatelessWidget
    implements PreferredSizeWidget {
  const DesktopWindowTitleBar({
    super.key,
    required this.title,
    this.onClose,
    this.color = Colors.white,
    this.textColor = const Color(0xFF222222),
  });

  final String title;
  final VoidCallback? onClose;
  final Color color;
  final Color textColor;

  @override
  Size get preferredSize => const Size.fromHeight(30);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: color,
        border: const Border(bottom: BorderSide(color: Color(0x33000000))),
      ),
      padding: const EdgeInsets.only(left: 6, right: 4),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          // السحب من الشعار والعنوان يحرك النافذة (يمين/يسار/فوك/جوه).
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
                      style: TextStyle(fontSize: 12.5, color: textColor),
                    ),
                  ),
                ],
              ),
            ),
          ),
          DesktopRedCloseButton(
            onTap: onClose ?? () => closeDesktopWindow(context),
          ),
        ],
      ),
    );
  }
}

/// زر الاغلاق الأحمر الصغير (مثل نوافذ Lgana).
class DesktopRedCloseButton extends StatelessWidget {
  const DesktopRedCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'اغلاق',
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 22,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFC1272D),
            border: Border.all(color: const Color(0xFF8E1B1F)),
            borderRadius: BorderRadius.circular(2),
          ),
          child: const Icon(Icons.close, size: 15, color: Colors.white),
        ),
      ),
    );
  }
}

/// شريط أزرار النافذة تحت (بلون الغرفة): «موافق» يمين و«الغاء» يساره.
class DesktopWindowFooter extends StatelessWidget {
  const DesktopWindowFooter({super.key, required this.buttons});

  /// من اليمين لليسار: (الاسم، الضغط).
  final List<(String, VoidCallback?)> buttons;

  @override
  Widget build(BuildContext context) {
    final color = activeRoomTheme.interfaceColor;
    final text = activeRoomTheme.actionTextColor;
    return Container(
      height: 40,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          for (final (label, onTap) in buttons)
            InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minWidth: 76),
                height: 40,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onTap == null ? text.withValues(alpha: 0.45) : text,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/* ═══ صف ينختار بالكلك فوراً (قائمة الأعضاء وجداول لوحة التحكم) ═══
 * «من ادوس على اسم شخص يتأخر يلة يطلع التضليل، احس ثكل»: GestureDetector
 * ويا onDoubleTap يأخّر الكلك الوحيد ~300ms (ينتظر يشوف إذا صار دبل كلك)،
 * وفوكها لحظة الرمادي. هنا الاختيار يصير لحظة ما ينضغط الماوس (Listener —
 * ما يدخل بمنافسة الإيماءات)، والدبل كلك ينحسب بالوقت بين ضغطتين، والكلك
 * اليمين (أو الضغط المطوّل باللمس) يطلع القائمة مكان الماوس. */
class DesktopClickRow extends StatefulWidget {
  const DesktopClickRow({
    super.key,
    required this.child,
    this.onSelect,
    this.onOpen,
    this.onMenu,
  });

  final Widget child;

  /// كلك (يسار أو يمين): يختار الصف بنفس اللحظة.
  final VoidCallback? onSelect;

  /// دبل كلك.
  final VoidCallback? onOpen;

  /// كلك يمين: القائمة عند الماوس.
  final void Function(Offset globalPosition)? onMenu;

  @override
  State<DesktopClickRow> createState() => _DesktopClickRowState();
}

class _DesktopClickRowState extends State<DesktopClickRow> {
  Duration? _lastDown;
  Offset? _lastPosition;

  void _down(PointerDownEvent event) {
    widget.onSelect?.call();
    if (event.buttons & kSecondaryMouseButton != 0) return;
    if (event.buttons & kPrimaryButton == 0) return;
    final last = _lastDown;
    final lastPosition = _lastPosition;
    if (last != null &&
        lastPosition != null &&
        event.timeStamp - last <= kDoubleTapTimeout &&
        (event.position - lastPosition).distance <= kDoubleTapSlop) {
      _lastDown = null;
      _lastPosition = null;
      widget.onOpen?.call();
      return;
    }
    _lastDown = event.timeStamp;
    _lastPosition = event.position;
  }

  @override
  Widget build(BuildContext context) {
    final menu = widget.onMenu;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      child: menu == null
          ? widget.child
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onSecondaryTapUp: (details) => menu(details.globalPosition),
              onLongPressStart: (details) => menu(details.globalPosition),
              child: widget.child,
            ),
    );
  }
}

/* ═══ نوافذ الحاسبة تنسحب (مثل نوافذ Lgana) ═══
 * «سحب لوحة التحكم أو التحذير يمين أو يسار أو فوك»: النافذة تنسحب من شريط
 * عنوانها لأي مكان، وما تطلع كلها برّا الشاشة (شريط العنوان يبقى يبين). */
class DesktopMovableWindow extends StatefulWidget {
  const DesktopMovableWindow({super.key, required this.child});

  final Widget child;

  @override
  State<DesktopMovableWindow> createState() => _DesktopMovableWindowState();
}

class _DesktopMovableWindowState extends State<DesktopMovableWindow> {
  Offset _offset = Offset.zero;

  void _move(Offset delta) {
    final screen = MediaQuery.sizeOf(context);
    final size = context.size ?? Size.zero;
    // النافذة بالنص أصلاً: الإزاحة نسبةً للنص.
    final maxDx = math.max(0.0, (screen.width + size.width) / 2 - 90);
    final minDy = math.min(0.0, -(screen.height - size.height) / 2);
    final maxDy = math.max(0.0, (screen.height + size.height) / 2 - 40);
    setState(() {
      _offset = Offset(
        (_offset.dx + delta.dx).clamp(-maxDx, maxDx).toDouble(),
        (_offset.dy + delta.dy).clamp(minDy, maxDy).toDouble(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return _DesktopWindowMover(
      move: _move,
      child: Transform.translate(offset: _offset, child: widget.child),
    );
  }
}

class _DesktopWindowMover extends InheritedWidget {
  const _DesktopWindowMover({required this.move, required super.child});

  final void Function(Offset delta) move;

  @override
  bool updateShouldNotify(_DesktopWindowMover oldWidget) => false;
}

/// منطقة سحب بشريط عنوان النافذة (الشعار والعنوان) — تحرّك النافذة اللي هي
/// بيها. ⚠️ لا تحط أزرار جوّاها.
class DesktopWindowDragArea extends StatelessWidget {
  const DesktopWindowDragArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mover = context.getInheritedWidgetOfExactType<_DesktopWindowMover>();
    if (mover == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (details) => mover.move(details.delta),
      child: child,
    );
  }
}

/// يسد النافذة اللي بيها هذا السياق — حتى لو بعدها نافذة ثانية فوكها (لوحة
/// التحكم ما توكف الغرفة، فممكن تنفتح فوكها نوافذ وقوائم).
void closeDesktopWindow(BuildContext context) {
  final navigator = Navigator.maybeOf(context);
  final route = ModalRoute.of(context);
  if (navigator == null || route == null) return;
  if (route.isCurrent) {
    // maybePop: تحترم PopScope إذا الصفحة تريد تسأل قبل ما تنسد.
    navigator.maybePop();
  } else if (route.isActive) {
    navigator.removeRoute(route);
  }
}
