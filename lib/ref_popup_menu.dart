import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'rooh_text.dart';
import 'i18n.dart';
import 'desktop_flag.dart';
import 'room_theme.dart' show activeRoomTheme;

/// قوائم المرجع (Lgana) — مقاسة من فيديو المرجع:
/// * تطلع وتختفي بتلاشي بس (بلا تكبير أو نزول)، ظهور ~170ms واختفاء ~260ms.
/// * بلا تعتيم وراها؛ الضغط برّاها يسكّرها.
/// * عرضها حسب أطول عنصر، وكل عنصر 62.5 ارتفاع، والنص يمين.
/// * العنصر المضغوط يصير برتقالي (#FFBB33) ويبقى لحد ما تختفي القائمة.
/// * قائمة العضو/الرسالة تطلع تحت الصف المضغوط وبنصّه بالعرض.
const Color kRefMenuSurface = Color(0xFF303030);
const Color kRefMenuDivider = Color(0xFF595959);
const Color kRefMenuText = Colors.white;
const Color kRefMenuPressed = Color(0xFFFFBB33);

/// لون الصف المضغوط (عضو بالقائمة / الترحيب) قبل ما تطلع القائمة —
/// الأبيض يصير #BCBCBC بالضبط مثل المرجع.
const Color kRefRowPressedOverlay = Color(0x42000000);
const double kRefMenuItemHeight = 62.5;
const double kRefMenuFontSize = 18.5;
const double kRefMenuTextPaddingRight = 22;
const double kRefMenuTextPaddingLeft = 16;
const double kRefMenuEdgeMargin = 5;
const Duration kRefMenuFadeIn = Duration(milliseconds: 170);
const Duration kRefMenuFadeOut = Duration(milliseconds: 260);

/// كم يبقى لون الضغط قبل ما تطلع القائمة (مثل المرجع ~100ms).
const Duration kRefRowPressFeedback = Duration(milliseconds: 90);

class RefMenuEntry<T> {
  const RefMenuEntry(
    this.value,
    this.label, {
    this.icon,
    this.enabled = true,
    this.textColor,
    this.submenu,
    this.dividerBefore = false,
  });

  final T value;
  final String label;

  /// أيقونة اختيارية يسار النص (مثل قائمة «الحالة»).
  final Widget? icon;
  final bool enabled;
  final Color? textColor;

  /// الحاسبة: قائمة فرعية تطلع يمين الخيار (مثل «خيارات المشرف ▸» بالصور
  /// 64 و67)، والقائمة الأصلية تبقى مفتوحة. اختيار شي منها يرجع قيمته.
  final List<RefMenuEntry<T>>? submenu;

  /// الحاسبة: خط فاصل فوك هذا الخيار (مثل قوائم ويندوز بالصور).
  final bool dividerBefore;
}

/// مكان القائمة بالنسبة للعنصر المضغوط.
enum RefMenuAlign {
  /// بنص العنصر بالعرض (قائمة العضو، الترحيب، الرسالة).
  center,

  /// حافتها اليمنى على حافة العنصر اليمنى (قائمة الثلاث شخطات).
  end,

  /// حافتها اليسرى على حافة العنصر اليسرى.
  start,

  /// الحاسبة: قائمة فرعية — يمين العنصر وبنفس مستواه، وإذا ما بقى مكان يمين
  /// تطلع يساره.
  cascade,
}

/// يرجع مستطيل العنصر على الشاشة (للاستعمال كـ anchorRect).
Rect? refGlobalRectOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize || !box.attached) return null;
  final topLeft = box.localToGlobal(Offset.zero);
  return topLeft & box.size;
}

/// يفتح قائمة المرجع الداكنة. [anchorRect] مستطيل العنصر المضغوط (إحداثيات
/// الشاشة)؛ القائمة تطلع تحته، وإذا ما بقى مكان تطلع فوقه.
Future<T?> showRefMenu<T>(
  BuildContext context, {
  required List<RefMenuEntry<T>> entries,
  Rect? anchorRect,
  Offset? anchorPoint,
  RefMenuAlign align = RefMenuAlign.center,
  double topOverlap = 0,
  double? width,
  double minWidth = 112,
}) {
  if (entries.isEmpty) return Future<T?>.value();
  final navigator = Navigator.of(context);
  final overlayBox =
      navigator.overlay?.context.findRenderObject() as RenderBox?;
  Rect anchor;
  Offset toLocal(Offset global) =>
      overlayBox == null ? global : overlayBox.globalToLocal(global);
  if (anchorRect != null) {
    anchor = Rect.fromPoints(
      toLocal(anchorRect.topLeft),
      toLocal(anchorRect.bottomRight),
    );
  } else if (anchorPoint != null) {
    final point = toLocal(anchorPoint);
    anchor = Rect.fromLTWH(point.dx, point.dy, 0, 0);
  } else {
    final size = overlayBox?.size ?? MediaQuery.sizeOf(context);
    anchor = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: 0,
      height: 0,
    );
  }
  return navigator.push<T>(
    RefPopupRoute<T>(
      anchor: anchor,
      align: align,
      topOverlap: topOverlap,
      builder: (routeContext) => _RefMenuPanel<T>(
        entries: entries,
        width: width,
        minWidth: minWidth,
      ),
    ),
  );
}

/// نافذة منبثقة بتلاشي بس (مثل PopupWindow بالأندرويد) بلا تعتيم.
class RefPopupRoute<T> extends PopupRoute<T> {
  RefPopupRoute({
    required this.anchor,
    required this.builder,
    this.align = RefMenuAlign.center,
    this.topOverlap = 0,
    this.preferAbove = false,
    this.gap = 0,
    this.fadeIn = kRefMenuFadeIn,
    this.fadeOut = kRefMenuFadeOut,
  });

  /// مستطيل العنصر بإحداثيات الـ Overlay.
  final Rect anchor;
  final WidgetBuilder builder;
  final RefMenuAlign align;
  final double topOverlap;

  /// تطلع فوق العنصر (مثل نافذة «ارسال صورة / كاميرا» فوك شريط الكتابة).
  final bool preferAbove;
  final double gap;
  final Duration fadeIn;
  final Duration fadeOut;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'إغلاق';

  @override
  Duration get transitionDuration => fadeIn;

  @override
  Duration get reverseTransitionDuration => fadeOut;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    final safe = EdgeInsets.only(
      top: media.padding.top,
      bottom: math.max(media.padding.bottom, media.viewInsets.bottom),
    );
    return Directionality(
      textDirection: roohUiDirection,
      child: CustomSingleChildLayout(
        delegate: _RefPopupLayout(
          anchor: anchor,
          align: align,
          topOverlap: topOverlap,
          safe: safe,
          preferAbove: preferAbove,
          gap: gap,
        ),
        child: Builder(builder: builder),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      ),
      child: child,
    );
  }
}

/* ═══════════ نافذة «...» بلا ما تسد الكيبورد ═══════════
 *
 * المستخدم: «من اني بالروم وداضغط ... كاعد تنسد صفحة مال كيبورد ليش؟
 * مفروض تضل وتظهر هاي خيارات سوية».
 *
 * السبب: أي Route جديد (حتى PopupRoute) ياخذ التركيز من مربع الكتابة،
 * فالكيبورد ينزل. هذي النافذة تنحط بالـOverlay مباشرة (مو Route)، فالتركيز
 * يبقى بمربع الكتابة والكيبورد يبقى مفتوح، والنافذة تطلع فوك شريط الكتابة.
 * زر الرجوع يسكّرها (LocalHistoryEntry) والضغط برّاها يسكّرها.
 */
_RefKeepFocusHandle? _activeKeepFocusPopup;

/// يسكّر نافذة «...» إذا مفتوحة (لزر الرجوع). يرجّع true إذا سكّر شي.
bool dismissRefKeepFocusPopup() {
  final active = _activeKeepFocusPopup;
  if (active == null) return false;
  active.close(null);
  return true;
}

class _RefKeepFocusHandle {
  _RefKeepFocusHandle(this._close);
  final void Function(Object? value) _close;
  void close(Object? value) => _close(value);
}

Future<T?> showRefPopupKeepingFocus<T>({
  required BuildContext context,
  required Rect anchor,
  required Widget Function(BuildContext context, void Function(T? value) close)
  builder,
  RefMenuAlign align = RefMenuAlign.center,
  bool preferAbove = false,
  double gap = 0,
  Duration fadeIn = kRefMenuFadeIn,
  Duration fadeOut = kRefMenuFadeOut,
}) {
  dismissRefKeepFocusPopup();
  final overlay = Overlay.of(context);
  final route = ModalRoute.of(context);
  final completer = Completer<T?>();
  final popupKey = GlobalKey<_KeepFocusPopupState>();
  OverlayEntry? entry;
  LocalHistoryEntry? history;
  var closed = false;
  late final _RefKeepFocusHandle handle;

  void finish(T? value, {bool fromHistory = false}) {
    if (closed) return;
    closed = true;
    if (identical(_activeKeepFocusPopup, handle)) _activeKeepFocusPopup = null;
    final pending = history;
    if (!fromHistory && pending != null) {
      try {
        route?.removeLocalHistoryEntry(pending);
      } catch (_) {}
    }
    void remove() {
      try {
        entry?.remove();
      } catch (_) {}
      entry = null;
      if (!completer.isCompleted) completer.complete(value);
    }

    final state = popupKey.currentState;
    if (state != null && state.mounted) {
      state.fadeOut().whenComplete(remove);
    } else {
      remove();
    }
  }

  handle = _RefKeepFocusHandle((value) => finish(value is T ? value : null));
  _activeKeepFocusPopup = handle;
  entry = OverlayEntry(
    builder: (overlayContext) {
      final media = MediaQuery.of(overlayContext);
      final safe = EdgeInsets.only(
        top: media.padding.top,
        bottom: math.max(media.padding.bottom, media.viewInsets.bottom),
      );
      return _KeepFocusPopup(
        key: popupKey,
        fadeIn: fadeIn,
        fadeOut: fadeOut,
        onBarrierTap: () => finish(null),
        child: CustomSingleChildLayout(
          delegate: _RefPopupLayout(
            anchor: anchor,
            align: align,
            topOverlap: 0,
            safe: safe,
            preferAbove: preferAbove,
            gap: gap,
          ),
          child: Builder(builder: (ctx) => builder(ctx, finish)),
        ),
      );
    },
  );
  overlay.insert(entry!);
  if (route != null) {
    final local = LocalHistoryEntry(
      onRemove: () => finish(null, fromHistory: true),
    );
    history = local;
    route.addLocalHistoryEntry(local);
  }
  return completer.future;
}

class _KeepFocusPopup extends StatefulWidget {
  const _KeepFocusPopup({
    super.key,
    required this.fadeIn,
    required this.fadeOut,
    required this.onBarrierTap,
    required this.child,
  });

  final Duration fadeIn;
  final Duration fadeOut;
  final VoidCallback onBarrierTap;
  final Widget child;

  @override
  State<_KeepFocusPopup> createState() => _KeepFocusPopupState();
}

class _KeepFocusPopupState extends State<_KeepFocusPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: widget.fadeIn,
    reverseDuration: widget.fadeOut,
  )..forward();

  Future<void> fadeOut() => _fade.reverse().orCancel.catchError((_) {});

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // كلها «جزء من مربع الكتابة»: الضغط عليها ما يفك تركيزه (حتى بالكمبيوتر).
    return TextFieldTapRegion(
      child: Directionality(
        textDirection: roohUiDirection,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onBarrierTap,
              ),
            ),
            Positioned.fill(
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: _fade,
                  curve: Curves.easeOut,
                  reverseCurve: Curves.easeIn,
                ),
                child: widget.child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RefPopupLayout extends SingleChildLayoutDelegate {
  _RefPopupLayout({
    required this.anchor,
    required this.align,
    required this.topOverlap,
    required this.safe,
    required this.preferAbove,
    required this.gap,
  });

  final Rect anchor;
  final RefMenuAlign align;
  final double topOverlap;
  final EdgeInsets safe;
  final bool preferAbove;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(
      0.0,
      constraints.maxWidth - kRefMenuEdgeMargin * 2,
    );
    final maxHeight = math.max(
      0.0,
      constraints.maxHeight - safe.top - safe.bottom - kRefMenuEdgeMargin * 2,
    );
    return BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const margin = kRefMenuEdgeMargin;
    final minX = margin;
    final maxX = math.max(minX, size.width - margin - childSize.width);
    final double x = switch (align) {
      RefMenuAlign.center => anchor.center.dx - childSize.width / 2,
      RefMenuAlign.end => anchor.right - childSize.width,
      RefMenuAlign.start => anchor.left,
      RefMenuAlign.cascade =>
        anchor.right + childSize.width <= size.width - margin
            ? anchor.right
            : anchor.left - childSize.width,
    };
    final topLimit = safe.top + margin;
    final bottomLimit = size.height - safe.bottom - margin;
    final maxY = math.max(topLimit, bottomLimit - childSize.height);
    if (align == RefMenuAlign.cascade) {
      return Offset(
        x.clamp(minX, maxX).toDouble(),
        (anchor.top - 3).clamp(topLimit, maxY).toDouble(),
      );
    }
    final below = anchor.bottom - topOverlap + gap;
    final above = anchor.top - childSize.height - gap;
    final fitsBelow = below + childSize.height <= bottomLimit;
    final fitsAbove = above >= topLimit;
    double y;
    if (preferAbove) {
      y = fitsAbove || !fitsBelow ? above : below;
    } else if (fitsBelow) {
      y = below;
    } else if (fitsAbove &&
        (anchor.top - topLimit) > (bottomLimit - anchor.bottom)) {
      // مثل الأندرويد: إذا ما تكفي تحت والمكان فوك أكثر، تطلع فوق العنصر.
      y = above;
    } else {
      y = bottomLimit - childSize.height;
    }
    return Offset(
      x.clamp(minX, maxX).toDouble(),
      y.clamp(topLimit, maxY).toDouble(),
    );
  }

  @override
  bool shouldRelayout(_RefPopupLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      align != oldDelegate.align ||
      topOverlap != oldDelegate.topOverlap ||
      safe != oldDelegate.safe ||
      preferAbove != oldDelegate.preferAbove ||
      gap != oldDelegate.gap;
}

class _RefMenuPanel<T> extends StatelessWidget {
  const _RefMenuPanel({
    required this.entries,
    required this.width,
    required this.minWidth,
  });

  final List<RefMenuEntry<T>> entries;
  final double? width;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    if (roohDesktop) return _desktopRefPanel<T>(entries);
    final children = <Widget>[
      for (var i = 0; i < entries.length; i++) ...[
        _RefMenuTile<T>(entry: entries[i]),
        if (i < entries.length - 1)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: kRefMenuEdgeMargin),
            child: SizedBox(
              height: 1,
              child: ColoredBox(color: kRefMenuDivider),
            ),
          ),
      ],
    ];
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    final sized = width != null
        ? SizedBox(width: width, child: column)
        : IntrinsicWidth(
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: minWidth),
              child: column,
            ),
          );
    return Material(
      color: kRefMenuSurface,
      elevation: 8,
      shadowColor: Colors.black,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(1.5),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: sized,
      ),
    );
  }
}

/* ═══ قوائم الحاسبة ═══
 * مثل صور «نسخة لابتوب» (قائمة كلك يمين على العضو، القائمة فوك…): قائمة
 * ويندوز بيضة رمادية، صفوف صغيرة، أيقونة يمين الكلام، وتتلوّن وانت ماشي
 * عليها بالماوس. نفس الخيارات ونفس الترتيب مالت الهاتف. */
Widget _desktopRefPanel<T>(List<RefMenuEntry<T>> entries) {
  {
    final withIcons = entries.any(
      (entry) =>
          (entry.icon != null && entry.icon is! SizedBox) ||
          _desktopMenuIcon(entry.label) != null,
    );
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0 && entries[i].dividerBefore)
            const Padding(
              padding: EdgeInsets.fromLTRB(30, 3, 4, 3),
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: Color(0xFFD0D0D0)),
              ),
            ),
          _DesktopRefMenuTile<T>(
            entry: entries[i],
            // الصور 6 و18: قوائم بلا أيقونات صفوفها 23؛ قائمة العضو (28) 30.
            rowHeight: withIcons ? 30 : 23,
          ),
        ],
      ],
    );
    return Material(
      color: const Color(0xFFF7F7F7),
      elevation: 6,
      shadowColor: Colors.black54,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Color(0xFF979797)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 150),
            child: column,
          ),
        ),
      ),
    );
  }
}

/// أيقونة لكل خيار معروف (مثل صور الحاسبة)، إذا الخيار ما بيه أيقونة.
IconData? _desktopMenuIcon(String label) {
  // مثل الصورة 28: أيقونات بس لقائمة العضو (والباقي بلا أيقونة مثل الصور).
  if (label.contains('محادثة خاصة')) return Icons.chat_bubble;
  if (label.contains('مشاهدة الكاميرا') || label.contains('مشاهدة الكامرا')) {
    return Icons.visibility;
  }
  if (label.contains('مشاهدة الملف')) return Icons.person;
  if (label.contains('تجاهل')) return Icons.block;
  if (label.endsWith(',')) return Icons.edit;
  return null;
}

class _DesktopRefMenuTile<T> extends StatefulWidget {
  const _DesktopRefMenuTile({required this.entry, this.rowHeight = 30});
  final RefMenuEntry<T> entry;
  final double rowHeight;

  @override
  State<_DesktopRefMenuTile<T>> createState() => _DesktopRefMenuTileState<T>();
}

class _DesktopRefMenuTileState<T> extends State<_DesktopRefMenuTile<T>> {
  bool _hover = false;
  bool _subOpen = false;
  Timer? _hoverTimer;

  @override
  void dispose() {
    _hoverTimer?.cancel();
    super.dispose();
  }

  /// يفتح القائمة الفرعية يمين الخيار (القائمة الأصلية تبقى). اختيار شي
  /// منها يسكّر الثنتين ويرجّع قيمته.
  Future<void> _openSubmenu() async {
    final submenu = widget.entry.submenu;
    if (_subOpen || submenu == null || submenu.isEmpty) return;
    final rect = refGlobalRectOf(context);
    if (rect == null) return;
    setState(() => _subOpen = true);
    final value = await showRefMenu<T>(
      context,
      entries: submenu,
      anchorRect: rect,
      align: RefMenuAlign.cascade,
    );
    if (!mounted) return;
    setState(() => _subOpen = false);
    if (value != null) Navigator.of(context).pop<T>(value);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final iconData = entry.icon == null ? _desktopMenuIcon(entry.label) : null;
    final color = entry.enabled
        ? (entry.textColor == null || entry.textColor == kRefMenuText
              ? const Color(0xFF1E1E1E)
              : entry.textColor!)
        : const Color(0xFFA0A0A0);
    final hasSubmenu = entry.submenu != null && entry.submenu!.isNotEmpty;
    // «خيارات المشرف ◄» بالهاتف: بالحاسبة السهم يطلع يمين (▸) مثل ويندوز.
    final label = entry.label.replaceAll(' ◄', '').replaceAll('◄', '').trim();
    final highlighted = (_hover || _subOpen) && entry.enabled;
    return MouseRegion(
      cursor: entry.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        setState(() => _hover = true);
        if (hasSubmenu && entry.enabled) {
          _hoverTimer?.cancel();
          _hoverTimer = Timer(const Duration(milliseconds: 380), () {
            if (mounted && _hover) unawaited(_openSubmenu());
          });
        }
      },
      onExit: (_) {
        _hoverTimer?.cancel();
        setState(() => _hover = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: !entry.enabled
            ? null
            : hasSubmenu
            ? () => unawaited(_openSubmenu())
            : () => Navigator.of(context).pop<T>(entry.value),
        child: Container(
          height: widget.rowHeight,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.only(left: 6, right: 8),
          // داخل الغرفة وردي (الصور 19 و64)، وبرّا أزرق ويندوز (الصورة 7).
          color: !highlighted
              ? Colors.transparent
              : activeRoomTheme.isRoomActive
              ? const Color(0xFFE2C6D2)
              : const Color(0xFF91C9F7),
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              SizedBox(
                width: 24,
                child: entry.icon != null
                    ? FittedBox(child: entry.icon!)
                    : iconData == null
                    ? null
                    : Icon(
                        iconData,
                        size: 20,
                        color: entry.enabled
                            ? const Color(0xFF3A3A3A)
                            : const Color(0xFFB5B5B5),
                      ),
              ),
              const SizedBox(width: 8),
              Flexible(
                fit: FlexFit.tight,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.left,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(color: color, fontSize: 13.5, height: 1.1),
                ),
              ),
              SizedBox(
                width: 22,
                child: hasSubmenu
                    ? const Icon(
                        Icons.arrow_right,
                        size: 20,
                        color: Color(0xFF444444),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RefMenuTile<T> extends StatefulWidget {
  const _RefMenuTile({required this.entry});

  final RefMenuEntry<T> entry;

  @override
  State<_RefMenuTile<T>> createState() => _RefMenuTileState<T>();
}

class _RefMenuTileState<T> extends State<_RefMenuTile<T>> {
  bool _down = false;
  bool _chosen = false;

  void _setDown(bool value) {
    if (_down == value || !mounted) return;
    setState(() => _down = value);
  }

  void _choose() {
    if (_chosen) return;
    setState(() => _chosen = true);
    // اللون البرتقالي يبقى ظاهر وهي تختفي (مثل المرجع).
    Navigator.of(context).pop<T>(widget.entry.value);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final lit = entry.enabled && (_down || _chosen);
    final textColor = entry.enabled
        ? (entry.textColor ?? kRefMenuText)
        : kRefMenuText.withValues(alpha: 0.45);
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(
        entry.label,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.right,
        textDirection: TextDirection.rtl,
        style: TextStyle(
          color: textColor,
          fontSize: kRefMenuFontSize,
          fontWeight: FontWeight.w400,
          height: 1.15,
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: entry.enabled,
      label: entry.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: entry.enabled ? (_) => _setDown(true) : null,
        onTapCancel: entry.enabled ? () => _setDown(false) : null,
        onTap: entry.enabled ? _choose : null,
        child: Container(
          height: kRefMenuItemHeight,
          color: lit ? kRefMenuPressed : Colors.transparent,
          padding: const EdgeInsets.only(
            right: kRefMenuTextPaddingRight,
            left: kRefMenuTextPaddingLeft,
          ),
          child: entry.icon == null
              ? Align(alignment: Alignment.centerRight, child: label)
              : Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: label,
                      ),
                    ),
                    const SizedBox(width: 12),
                    entry.icon!,
                  ],
                ),
        ),
      ),
    );
  }
}

/// صف ينضغط مثل المرجع: يصير رمادي (#BCBCBC) لحظة الضغط بلا موجة.
/// [onTap] ياخذ مستطيل الصف حتى القائمة تطلع تحته.
class RefPressableRow extends StatefulWidget {
  const RefPressableRow({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.feedback = kRefRowPressFeedback,
  });

  final Widget child;
  final void Function(Rect? rect, Offset? tapPosition)? onTap;
  final void Function(Rect? rect, Offset? tapPosition)? onLongPress;
  final Duration feedback;

  @override
  State<RefPressableRow> createState() => _RefPressableRowState();
}

class _RefPressableRowState extends State<RefPressableRow> {
  bool _pressed = false;
  Offset? _tapPosition;
  bool _busy = false;

  void _set(bool value) {
    if (!mounted || _pressed == value) return;
    setState(() => _pressed = value);
  }

  Future<void> _fire(
    void Function(Rect? rect, Offset? tapPosition)? action,
  ) async {
    if (action == null || _busy) return;
    _busy = true;
    _set(true);
    // لحظة الرمادي قبل القائمة حتى لو الضغطة سريعة (مثل المرجع).
    await Future<void>.delayed(widget.feedback);
    if (!mounted) {
      _busy = false;
      return;
    }
    final rect = refGlobalRectOf(context);
    _set(false);
    _busy = false;
    action(rect, _tapPosition);
  }

  /// كلك يمين: القائمة تطلع عند الماوس (بلا مستطيل الصف).
  Future<void> _fireAt(
    void Function(Rect? rect, Offset? tapPosition)? action,
  ) async {
    if (action == null || _busy) return;
    _busy = true;
    _set(true);
    await Future<void>.delayed(widget.feedback);
    _set(false);
    _busy = false;
    if (!mounted) return;
    action(null, _tapPosition);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null && widget.onLongPress == null
          ? null
          : (details) {
              _tapPosition = details.globalPosition;
              _set(true);
            },
      onTapCancel: () {
        if (!_busy) _set(false);
      },
      onTap: widget.onTap == null ? null : () => unawaited(_fire(widget.onTap)),
      onLongPress: widget.onLongPress == null
          ? null
          : () => unawaited(_fire(widget.onLongPress)),
      // نسخة الحاسبة: «كلك يمين» يفتح نفس القائمة (خيارات العضو، النسخ…)
      // ويطلعها مكان الماوس. بالهاتف ماكو كلك يمين فما يتغير شي.
      onSecondaryTapUp: widget.onTap == null && widget.onLongPress == null
          ? null
          : (details) {
              _tapPosition = details.globalPosition;
              unawaited(_fireAt(widget.onLongPress ?? widget.onTap));
            },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          color: _pressed ? kRefRowPressedOverlay : Colors.transparent,
        ),
        child: widget.child,
      ),
    );
  }
}
