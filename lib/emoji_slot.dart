import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_design.dart' show roomEmojiAsset, roomEmojiPerCategory;
import 'room_theme.dart' show RoomSystemFrame;

/// ═══════════ ارتفاع الكيبورد (مشترك للعام والخاص) ═══════════
///
/// لوحة السمايلات تاخذ نفس ارتفاع الكيبورد حتى شريط الكتابة ما ينط وقت
/// التبديل. قبل: كل صفحة تحفظ الارتفاع بنفسها، والحفظ صار **بكل إطار** من
/// حركة طلوع الكيبورد (كتابة على الذاكرة ١٥–٢٠ مرة بالثانية) = تعليك.
/// هسه متتبع واحد، والحفظ مرة وحدة بعد ما يستقر الكيبورد.
class RoomKeyboardHeight with WidgetsBindingObserver {
  RoomKeyboardHeight._();
  static final RoomKeyboardHeight i = RoomKeyboardHeight._();

  static const String _prefKey = 'rooh.keyboard.inset';

  bool _started = false;
  double _saved = 0;
  Timer? _saveTimer;
  Timer? _settleTimer;

  /// يبدأ المتابعة مرة وحدة (آمن تناديه أكثر من مرة).
  void ensureStarted() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_prefKey) ?? 0;
      if (saved > 150 && _saved <= 0) _saved = saved;
    } catch (_) {}
  }

  /// ارتفاع الكيبورد الحالي (منطقي) من أسفل الشاشة.
  static double currentInset() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return 0;
    final view = views.first;
    final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
    return view.viewInsets.bottom / dpr;
  }

  /// شريط أزرار النظام تحت (منطقي).
  static double navBarInset() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return 0;
    final view = views.first;
    final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
    return view.viewPadding.bottom / dpr;
  }

  /// ارتفاع الكيبورد كامل (آخر ارتفاع استقر عليه، أو تقدير لأول مرة).
  double get full {
    if (_saved > 150) return _saved;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return 320;
    final view = views.first;
    final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
    final height = view.physicalSize.height / dpr;
    return (height * 0.42).clamp(280.0, 380.0).toDouble();
  }

  /// نحفظ الارتفاع **بعد ما يستقر** الكيبورد (مو أعلى رقم بالحركة): إذا
  /// غيّرت الكيبورد أو صغر/كبر، لوحة السمايلات تاخذ نفس ارتفاعه بالضبط
  /// فالتبديل بينهم ما يحرّك شريط الكتابة ولا شعرة.
  @override
  void didChangeMetrics() {
    final inset = currentInset();
    _settleTimer?.cancel();
    if (inset <= 150) return;
    _settleTimer = Timer(const Duration(milliseconds: 220), () {
      final now = currentInset();
      if (now > 150 && (now - _saved).abs() > 1) {
        _saved = now;
        _scheduleSave();
      }
    });
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 900), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble(_prefKey, _saved);
      } catch (_) {}
    });
  }
}

/// ═══════════ مكان لوحة السمايلات تحت شريط الكتابة ═══════════
///
/// **ليش منفصل؟** قبل: الصفحة كلها (الدردشة، المايك، القائمة…) جانت تعيد
/// بناء نفسها بكل إطار من حركة الكيبورد لأنها تقرا ارتفاعه — هذا «الثكل»
/// وقت التبديل بين السمايلات والكيبورد. هسه بس هذا المربع الصغير يتحدث،
/// ولوحة السمايلات نفسها محفوظة (ما تنبني من جديد) ومرسومة مرة وحدة.
///
/// - [open]: اللوحة مفتوحة (الكيبورد نازل) → تاخذ مكان الكيبورد بالضبط.
/// - [retiring]: رجعنا للكيبورد → اللوحة تصغر بقدر ما يطلع الكيبورد،
///   فشريط الكتابة يبقى بمكانه، ولمن يكمل طلوعه تنادي [onRetired].
class RoomEmojiSlot extends StatefulWidget {
  const RoomEmojiSlot({
    super.key,
    required this.open,
    required this.retiring,
    required this.onRetired,
    required this.panel,
    this.reserveKeyboard = false,
    this.inputFocus,
    this.bottomColor,
  });

  /// لون المكان المحجوز تحت شريط الكتابة (مكان أزرار النظام «رجوع/الرئيسية»).
  /// المستخدم: «شنو البياض الجوة التحت اكتب رسالة؟ ومال رجوع ونص ليش مو
  /// نفس مال الاشعار؟ غامق». بلا لون جان يبين أبيض (خلفية الصفحة).
  final Color? bottomColor;

  final bool open;
  final bool retiring;
  final VoidCallback onRetired;

  /// الصفحة ما تتصغر وية الكيبورد (resizeToAvoidBottomInset: false) وهذا
  /// المربع ياخذ مكان الكيبورد/السمايلات/شريط الأزرار بنفسه.
  ///
  /// **ليش؟** التبديل بين السمايلات والكيبورد يصير فوري: مكانهم تحت شريط
  /// الكتابة يبقى نفس الارتفاع طول الحركة (اللوحة تحت الكيبورد لحد ما
  /// يكمل طلوعه/نزوله)، فالدردشة ما تنعاد ترتيبها بكل إطار ولا شي يتحرك.
  final bool reserveKeyboard;

  /// مربع الكتابة مال هاي الصفحة. المكان يكبر وية الكيبورد **بس** إذا
  /// الكيبورد طالع إله — مو لمربع ثاني (نافذة «رسالة عامة» أو «تحذير»):
  /// المستخدم: «من اضغط على رسالة العامة او التحذير … مربع اكتب هنا مال
  /// العام كاعد يصعد؟ مفروض ميصعد الا اذا اكون ضاغط على مربع العام».
  final FocusNode? inputFocus;

  /// يبني لوحة السمايلات بارتفاعها الكامل (تنبني مرة وحدة وتنحفظ).
  final Widget Function(double height) panel;

  @override
  State<RoomEmojiSlot> createState() => _RoomEmojiSlotState();
}

class _RoomEmojiSlotState extends State<RoomEmojiSlot>
    with WidgetsBindingObserver {
  Widget? _cachedPanel;
  double _cachedHeight = -1;

  Timer? _warmTimer;

  /// نتبع الكيبورد؟ (مربعنا عليه التركيز، أو تسكّر وكيبورده بعده نازل).
  bool _followKeyboard = false;

  void _attachFocus(FocusNode? node) {
    node?.addListener(_onInputFocus);
    _followKeyboard = node?.hasFocus ?? false;
  }

  void _onInputFocus() {
    final node = widget.inputFocus;
    if (node == null || !mounted) return;
    if (node.hasFocus) {
      if (!_followKeyboard) setState(() => _followKeyboard = true);
      return;
    }
    // فقد التركيز: إذا راح لمربع ثاني (نافذة) نوقف فوراً؛ وإذا الكيبورد
    // دا ينزل نبقى نتبعه لحد ما يكمل نزوله (شريط الكتابة ينزل وياه).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || node.hasFocus) return;
      final other = FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>();
      final keyboardGone = RoomKeyboardHeight.currentInset() <= 0;
      if ((other != null || keyboardGone) && _followKeyboard) {
        setState(() => _followKeyboard = false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant RoomEmojiSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.inputFocus != widget.inputFocus) {
      oldWidget.inputFocus?.removeListener(_onInputFocus);
      _attachFocus(widget.inputFocus);
    }
  }

  @override
  void initState() {
    super.initState();
    _attachFocus(widget.inputFocus);
    RoomKeyboardHeight.i.ensureStarted();
    WidgetsBinding.instance.addObserver(this);
    // نجهّز صور أول صفحة سمايلات بالخلفية (بعد ما تستقر الصفحة) حتى أول
    // ضغطة على السمايل تطلع اللوحة كاملة فوراً بلا مربعات فاضية.
    _warmTimer = Timer(const Duration(milliseconds: 1500), _warmEmoji);
  }

  void _warmEmoji() {
    if (!mounted) return;
    for (var n = 1; n <= roomEmojiPerCategory; n++) {
      unawaited(
        precacheImage(AssetImage(roomEmojiAsset(n)), context)
            .catchError((_) {}),
      );
    }
  }

  @override
  void dispose() {
    widget.inputFocus?.removeListener(_onInputFocus);
    _warmTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    if (!widget.reserveKeyboard && !widget.open && !widget.retiring) return;
    final focus = widget.inputFocus;
    if (focus != null &&
        _followKeyboard &&
        !focus.hasFocus &&
        RoomKeyboardHeight.currentInset() <= 0) {
      _followKeyboard = false;
    }
    if (widget.retiring &&
        RoomKeyboardHeight.currentInset() >= RoomKeyboardHeight.i.full - 2) {
      widget.onRetired();
      return;
    }
    setState(() {});
  }

  Widget _panelFor(double height) {
    if (_cachedPanel == null || (height - _cachedHeight).abs() > 0.5) {
      _cachedHeight = height;
      _cachedPanel = RepaintBoundary(child: widget.panel(height));
    }
    return _cachedPanel!;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reserveKeyboard) return _reservedArea();
    if (!widget.open && !widget.retiring) return const SizedBox.shrink();
    final keyboard = RoomKeyboardHeight.currentInset();
    final navBar = RoomKeyboardHeight.navBarInset();
    final full = RoomKeyboardHeight.i.full;
    final panelHeight = math.max(0.0, full - navBar);
    // وقت ما الكيبورد طالع/نازل إطار التطبيق يشيل شريط الأزرار، فاللوحة
    // تصغر بقدر الكيبورد؛ ولما يتسكر تماماً ترجع لحجمها.
    final visible = math.max(0.0, full - (keyboard > 0 ? keyboard : navBar));
    if (visible <= 0 || panelHeight <= 0) return const SizedBox.shrink();
    return SizedBox(
      height: visible,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: panelHeight,
          maxHeight: panelHeight,
          child: _panelFor(panelHeight),
        ),
      ),
    );
  }

  /// مكان ثابت تحت شريط الكتابة:
  /// - الكيبورد طالع: بارتفاع الكيبورد.
  /// - السمايلات مفتوحة (أو راجعين للكيبورد): بارتفاع الكيبورد الكامل —
  ///   اللوحة فوك وشريط الأزرار جوه، والكيبورد يطلع/ينزل فوكها.
  /// - ولا شي: صفر (شريط أزرار النظام يرسمه [RoomSystemFrame] تحت).
  ///
  /// **شريط أزرار النظام ينحسب مرة وحدة بس.** [RoomSystemFrame] (فوك كل
  /// البرنامج) يرسم مكان أزرار النظام (رجوع/الرئيسية) بنفسه لمن الكيبورد
  /// نازل، ويشيله من هوامش الصفحات. قبل جان هذا المربع يحجز نفس الشريط مرة
  /// ثانية فوكه — هذا «الشريط الأبيض تحت اكتب رسالة» (بارتفاع أزرار النظام
  /// بالضبط). هسه نطرح اللي رسمه الإطار (frameNav)، وبنفس قاعدته بالضبط
  /// (يرسمه بس والكيبورد نازل) حتى مكان شريط الكتابة ما يتحرك ولا شعرة وقت
  /// ما الكيبورد أو السمايلات تطلع/تنزل.
  Widget _reservedArea() {
    final keyboard = RoomKeyboardHeight.currentInset();
    final navBar = RoomKeyboardHeight.navBarInset();
    final framed =
        context.findAncestorWidgetOfExactType<RoomSystemFrame>() != null;
    final frameNav = framed && keyboard <= 0 ? navBar : 0.0;
    final panelShown = widget.open || widget.retiring;
    if (!panelShown) {
      final follow = widget.inputFocus == null || _followKeyboard;
      final own = follow ? math.max(keyboard, navBar) : navBar;
      // ⚠️ لازم العرض كامل: مربع فاضي بلا width عرضه صفر، فلونه ما ينرسم
      // ويبين أبيض الصفحة من وراه (لهذا تلوين 6.58.80 ما بيّن).
      return _tinted(
        SizedBox(
          width: double.infinity,
          height: math.max(0.0, own - frameNav),
        ),
      );
    }
    final full = math.max(RoomKeyboardHeight.i.full, navBar + 150);
    final panelHeight = math.max(0.0, full - navBar);
    return _tinted(SizedBox(
      width: double.infinity,
      height: math.max(0.0, math.max(full, keyboard) - frameNav),
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: panelHeight,
          // شريط الأزرار محسوب تحت اللوحة؛ فاللوحة ما تتأثر بتغيّر هوامش
          // الشاشة وقت طلوع/نزول الكيبورد (بلا نطّة داخل اللوحة).
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: _panelFor(panelHeight),
          ),
        ),
      ),
    ));
  }

  Widget _tinted(Widget child) {
    final color = widget.bottomColor;
    return color == null ? child : ColoredBox(color: color, child: child);
  }
}
