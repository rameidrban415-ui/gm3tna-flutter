import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'build_safe_callback.dart';
import 'keep_alive.dart';
import 'gm3tna_brand.dart';
import 'desktop_flag.dart';

const Color defaultRoomBarColor = gm3tnaTeal;
const Color defaultProgramColor = gm3tnaTeal;
Color get roohSystemNavigationBarColor =>
    activeRoomTheme.systemNavigationSurfaceColor;
const Color defaultRoomChatColor = Color(0xFFFFFFFF);
const Color defaultRoomHighlightColor = Color(0xFFFFE58F);

const List<Color> roomBarPalette = <Color>[
  defaultRoomBarColor,
  Color(0xFFDA58B7),
  Color(0xFF9B9B9B),
  Color(0xFF2699B2),
  Color(0xFF3F70C4),
  Color(0xFF398568),
  Color(0xFFDD8246),
  Color(0xFF62558E),
  Color(0xFF48525A),
];

const List<Color> roomChatPalette = <Color>[
  defaultRoomChatColor,
  Color(0xFFF5F5F5),
  Color(0xFFFFF5FB),
  Color(0xFFF2F9FF),
  Color(0xFFFFFAEF),
  Color(0xFFF1FAF6),
];

const List<Color> roomHighlightPalette = <Color>[
  defaultRoomHighlightColor,
  Color(0xFFFFE6F2),
  Color(0xFFDFF5E9),
  Color(0xFFDAF3FF),
  Color(0xFFFFE7D5),
  Color(0xFFEEE6FF),
];

int _opaqueColorValue(Object? value, int fallback) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  if (parsed == null || parsed < 0xFF000000 || parsed > 0xFFFFFFFF) {
    return fallback;
  }
  if (((parsed >> 24) & 0xFF) != 0xFF) return fallback;
  return parsed;
}

// Android retains the legacy palette; Windows has a separate persisted palette.
const windowsRoomColorDefaults = <String, int>{
  'frame': 0xFF143E45,
  'bar': 0xFF27565B,
  'uiText': 0xFFFFFFFF,
  'chat': 0xFFFFFFFF,
  'chatText': 0xFF111827,
  'composer': 0xFFFFFFFF,
  'composerText': 0xFF111827,
};

Map<String, int> windowsRoomColors(Map<String, dynamic> settings) {
  final raw = settings['windowsRoomColors'];
  final colors = raw is Map ? raw : const <Object?, Object?>{};
  return {
    for (final entry in windowsRoomColorDefaults.entries)
      entry.key: _opaqueColorValue(colors[entry.key], entry.value),
  };
}

/// A missing server palette is not confirmation, even if the defaults match.
bool windowsRoomColorsConfirmed(
  Map<String, dynamic> settings, Map<String, int> expected,
) {
  final raw = settings['windowsRoomColors'];
  return raw is Map && expected.isNotEmpty &&
      expected.entries.every((entry) =>
          raw[entry.key] is int && raw[entry.key] == entry.value);
}

class RoomTheme {
  static RoomTheme watch(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<RoomAppearanceScope>()
          ?.notifier
          ?.value ??
      activeRoomTheme;

  const RoomTheme({
    this.barColor = defaultRoomBarColor,
    this.chatColor = defaultRoomChatColor,
    this.highlightColor = defaultRoomHighlightColor,
    this.isRoomActive = false,
    this.frameColor,
    this.interfaceTextColor,
    this.chatTextColor,
    this.composerColor,
    this.composerTextColor,
  });

  final Color barColor;
  final Color chatColor;
  final Color highlightColor;
  final bool isRoomActive;
  final Color? frameColor;
  final Color? interfaceTextColor;
  final Color? chatTextColor;
  final Color? composerColor;
  final Color? composerTextColor;

  // Respect an explicitly selected personal message color.
  Color messageTextColor(int personalColor) => personalColor == 0xFF111827
      ? (chatTextColor ?? Color(personalColor)) : Color(personalColor);
  Color inputTextColor(int personalColor) => personalColor == 0xFF111827
      ? (composerTextColor ?? Color(personalColor)) : Color(personalColor);

  factory RoomTheme.fromSettings(
    Map<String, dynamic> settings, {
    bool isRoomActive = false,
    bool? forDesktop,
  }) {
    if (forDesktop ?? roohDesktop) {
      final colors = windowsRoomColors(settings);
      Color value(String key) => Color(colors[key]!);
      return RoomTheme(
        barColor: value('bar'),
        chatColor: value('chat'),
        frameColor: value('frame'),
        interfaceTextColor: value('uiText'),
        chatTextColor: value('chatText'),
        composerColor: value('composer'),
        composerTextColor: value('composerText'),
        isRoomActive: isRoomActive,
      );
    }
    final raw = settings['roomColors'];
    final colors = raw is Map ? raw : const <Object?, Object?>{};
    return RoomTheme(
      barColor: Color(
        _opaqueColorValue(colors['bar'], defaultRoomBarColor.toARGB32()),
      ),
      // مثل المرجع: خلفية المحادثة والخاص بيضة دايماً — بس الأشرطة تاخذ
      // لون الغرفة (من عجلة الألوان).
      chatColor: defaultRoomChatColor,
      highlightColor: Color(
        _opaqueColorValue(
          colors['highlight'],
          defaultRoomHighlightColor.toARGB32(),
        ),
      ),
      isRoomActive: isRoomActive,
    );
  }

  RoomTheme copyWith({bool? isRoomActive}) => RoomTheme(
    barColor: barColor,
    chatColor: chatColor,
    highlightColor: highlightColor,
    isRoomActive: isRoomActive ?? this.isRoomActive,
    frameColor: frameColor,
    interfaceTextColor: interfaceTextColor,
    chatTextColor: chatTextColor,
    composerColor: composerColor,
    composerTextColor: composerTextColor,
  );

  Map<String, int> toSettingsMap() => <String, int>{
    'bar': barColor.toARGB32(),
    'chat': chatColor.toARGB32(),
    'highlight': highlightColor.toARGB32(),
  };

  Color get barTextColor => interfaceTextColor ?? (barIconBrightness == Brightness.light
      ? Colors.white
      : const Color(0xFF171717));

  // مثل المرجع: الصفحات (العام، الخاص، القوائم) بيضة — اللون بس للأشرطة.
  Color get pageColor => chatColor;
  Color get roomSurfaceColor => chatColor;
  Color get interfaceColor => isRoomActive ? barColor : defaultProgramColor;
  Color get lightActionSurfaceColor => interfaceColor;
  Color get notificationSurfaceColor => isRoomActive
      ? Color.alphaBlend(Colors.white.withValues(alpha: 0.12), barColor)
      : defaultProgramColor;
  /// لون شريط الإشعارات وشريط أزرار الرجوع يطابقان اللون الفاتح للغرفة.
  Color get systemBarColor => notificationSurfaceColor;
  Color get systemNavigationSurfaceColor => systemBarColor;
  Color get controlSurfaceColor => interfaceColor;
  Color get roomMenuSurfaceColor =>
      Color.alphaBlend(barColor.withValues(alpha: 0.15), Colors.white);
  Color get actionColor => controlSurfaceColor;
  Color get actionTextColor => interfaceTextColor ?? (interfaceColor.computeLuminance() < 0.36
      ? Colors.white
      : const Color(0xFF171717));
  Color textColorOnSurface(Color surface) => surface.computeLuminance() < 0.36
      ? Colors.white
      : const Color(0xFF171717);
  Color get notificationTextColor =>
      notificationSurfaceColor.computeLuminance() < 0.36
      ? Colors.white
      : const Color(0xFF171717);
  Brightness get interfaceIconBrightness =>
      interfaceColor.computeLuminance() < 0.179
      ? Brightness.light
      : Brightness.dark;
  Brightness get systemNavigationIconBrightness =>
      systemNavigationSurfaceColor.computeLuminance() < 0.179
      ? Brightness.light
      : Brightness.dark;

  SystemUiOverlayStyle get systemOverlayStyle => SystemUiOverlayStyle(
    statusBarColor: systemBarColor,
    statusBarIconBrightness: interfaceIconBrightness,
    statusBarBrightness: interfaceIconBrightness == Brightness.light
        ? Brightness.dark
        : Brightness.light,
    systemNavigationBarColor: systemNavigationSurfaceColor,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: systemNavigationIconBrightness,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomTheme &&
      other.barColor == barColor &&
      other.chatColor == chatColor &&
      other.highlightColor == highlightColor &&
      other.frameColor == frameColor &&
      other.interfaceTextColor == interfaceTextColor &&
      other.chatTextColor == chatTextColor &&
      other.composerColor == composerColor &&
      other.composerTextColor == composerTextColor &&
      other.isRoomActive == isRoomActive;
  @override
  int get hashCode =>
      Object.hash(barColor, chatColor, highlightColor, isRoomActive,
          frameColor, interfaceTextColor, chatTextColor, composerColor, composerTextColor);

  Color get contactBarColor => interfaceColor;

  /// شريط اسم صاحب المحادثة بالخاص: لون الغرفة بدرجة أفتح (مثل المرجع) حتى
  /// يتميز عن شريط الغرفة اللي فوكاه.
  Color get dmNameStripColor => Color.lerp(interfaceColor, Colors.white, 0.45)!;

  Color get privateBackgroundColor =>
      Color.alphaBlend(barColor.withValues(alpha: 0.20), chatColor);

  Color get outgoingDmColor =>
      Color.alphaBlend(barColor.withValues(alpha: 0.26), chatColor);

  Color get incomingDmColor => Color.alphaBlend(
    highlightColor.withValues(alpha: 0.12),
    Color.alphaBlend(barColor.withValues(alpha: 0.22), chatColor),
  );

  Brightness get barIconBrightness =>
      barColor.computeLuminance() < 0.179 ? Brightness.light : Brightness.dark;
}

/// A single live palette for every route, including dialogs above the room.
class RoomAppearance extends ValueNotifier<RoomTheme> {
  RoomAppearance({this.forDesktop}) : super(const RoomTheme());
  final bool? forDesktop;
  RoomTheme _saved = const RoomTheme();
  RoomTheme? _preview;
  final _updates = BuildSafeCallback();
  void _publish() => _updates.run(() => value = _preview ?? _saved);

  @override
  void dispose() {
    _updates.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _lastSettings;
  bool? _lastJoined;

  void updateRoom(Map<String, dynamic> settings, {required bool joined}) {
    if (identical(settings, _lastSettings) && joined == _lastJoined &&
        (joined || _preview == null)) {
      return;
    }
    _lastSettings = settings;
    _lastJoined = joined;
    _saved = joined
        ? RoomTheme.fromSettings(settings, isRoomActive: true, forDesktop: forDesktop)
        : const RoomTheme();
    if (!joined) _preview = null;
    _publish();
  }

  void preview(RoomTheme theme) {
    _preview = theme.copyWith(isRoomActive: _saved.isRoomActive);
    _publish();
  }

  void endPreview() {
    _preview = null;
    _publish();
  }
}

class RoomAppearanceScope extends InheritedNotifier<RoomAppearance> {
  const RoomAppearanceScope({
    super.key,
    required RoomAppearance appearance,
    required super.child,
  }) : super(notifier: appearance);
}

final roomAppearance = RoomAppearance();
RoomTheme get activeRoomTheme => roomAppearance.value;

/* ═══ «من اختار غرفة وانطي دخول، شاشة الغرف تضلم بس الاشعارات ومال الرجوع
 * ما تضلم — مفروض نفس المنطق كلها» ═══
 * شريط الإشعارات وشريط أزرار الرجوع ينرسمون برا الـNavigator (بـRoomSystemFrame)،
 * فتعتيم أي نافذة (مربع الدخول، «بانتظار…»، التنبيهات، القوائم) جان يغطي
 * الصفحة بس. هسه نعرف أعلى نافذة معتّمة ونعتّم الشريطين بنفس اللون. */
final ValueNotifier<Color?> systemBarsDim = ValueNotifier<Color?>(null);

class SystemBarsDimObserver extends NavigatorObserver {
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];

  void _update() {
    void apply() => systemBarsDim.value = _currentDim();
    // ما نغيّر وإحنا بنص البناء (push/pop ممكن يصير أثناء build).
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  Color? _currentDim() {
    for (final route in _routes.reversed) {
      if (route is! ModalRoute) continue;
      final barrier = route.barrierColor;
      if (barrier != null && barrier.a > 0.02) return barrier;
      // صفحة كاملة فوك = ماكو نافذة ظاهرة فوكها.
      if (route.opaque) return null;
    }
    return null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) {
      _routes[index] = newRoute;
    } else {
      if (oldRoute != null) _routes.remove(oldRoute);
      if (newRoute != null) _routes.add(newRoute);
    }
    _update();
  }
}

final SystemBarsDimObserver roohSystemBarsDimObserver = SystemBarsDimObserver();

/// Paint real pixels behind system bars, including Android's enforced edge-to-edge.
/// Consume their padding exactly once so no route can leave a black strip or
/// place its controls under the back/home buttons. Keyboard insets stay intact.
String? _lastNavKey;
int _lastNavAt = 0;

class RoomSystemFrame extends StatelessWidget {
  const RoomSystemFrame({super.key, required this.theme, required this.child});
  final RoomTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Color?>(
    valueListenable: systemBarsDim,
    builder: (context, dim, _) => _buildFrame(context, dim),
  );

  Widget _buildFrame(BuildContext context, Color? dim) {
    final media = MediaQuery.of(context);
    final bottom = media.viewInsets.bottom > 0 ? 0.0 : media.viewPadding.bottom;
    Color dimmed(Color base) => dim == null ? base : Color.alphaBlend(dim, base);
    final statusColor = dimmed(theme.systemBarColor);
    // نثبّت لون شريط الرجوع من جهة أندرويد كمان (بعض الهواتف ما تطبّق
    // لون Flutter على شريط الأزرار).
    final navColor = dimmed(theme.systemNavigationSurfaceColor);
    final darkBars = dim != null && dim.a >= 0.35;
    final navLightIcons = darkBars ||
        theme.systemNavigationIconBrightness == Brightness.light;
    // نرسل لأندرويد بس لمن اللون يتغير — مو بكل بناء (أخف على التنقلات).
    // (وكل ثانيتين مرة كحد أقصى للتأكيد، إذا النظام رجّعه بعد الخلفية.)
    final navKey = '${navColor.toARGB32()}:$navLightIcons';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (navKey != _lastNavKey || nowMs - _lastNavAt > 2000) {
      _lastNavKey = navKey;
      _lastNavAt = nowMs;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(
          RoohKeepAlive.setNavColor(
            navColor.toARGB32(),
            lightIcons: navLightIcons,
          ),
        );
      });
    }
    final baseStyle = theme.systemOverlayStyle;
    final style = dim == null
        ? baseStyle
        : baseStyle.copyWith(
            statusBarColor: statusColor,
            systemNavigationBarColor: navColor,
            statusBarIconBrightness: darkBars
                ? Brightness.light
                : baseStyle.statusBarIconBrightness,
            statusBarBrightness: darkBars
                ? Brightness.dark
                : baseStyle.statusBarBrightness,
            systemNavigationBarIconBrightness: navLightIcons
                ? Brightness.light
                : Brightness.dark,
          );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: ColoredBox(
        color: theme.interfaceColor,
        child: Column(
          children: [
            ColoredBox(
              color: statusColor,
              child: SizedBox(
                width: double.infinity,
                height: media.viewPadding.top,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                child: child,
              ),
            ),
            ColoredBox(
              color: navColor,
              // ⚠️ لازم العرض كامل: بدون width الشريط عرضه صفر وما ينرسم،
              // فيبين لون الغرفة الفاتح مكان اللون الغامق (سبب الشكوى).
              child: SizedBox(width: double.infinity, height: bottom),
            ),
          ],
        ),
      ),
    );
  }
}
