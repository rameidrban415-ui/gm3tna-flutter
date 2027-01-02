import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart' show FilePicker, FileType;

import 'voice_client.dart';
import 'dm_chat.dart';
import 'keep_alive.dart';
import 'explore.dart';
import 'camera_view.dart';
import 'camera_quirks.dart';
import 'ephemeral_image.dart';
import 'music.dart';
import 'music_library.dart';
import 'room_settings.dart';
import 'device_id.dart';
import 'mic_status.dart';
import 'mic_status_card.dart';
import 'room_share_capture.dart' show RoomShareCapture;
import 'color_wheel.dart';
import 'crash_log.dart';
import 'minimize_guard.dart';
import 'about_screen.dart' show showDesktopAbout;
import 'desktop_photo_capture.dart' show pickChatImage;
import 'avatar_icons.dart';
import 'app_settings.dart';
import 'console.dart';
import 'room_theme.dart';
import 'gm3tna_brand.dart';
import 'glow_color_picker.dart' show nameGlowShadows, GlowColorPicker;
import 'moving_name.dart';
import 'desktop_royal_entry.dart';
import 'system_arabic_font.dart';
import 'member_status.dart';
import 'room_ui_metrics.dart';
import 'ref_popup_menu.dart';
import 'ref_page_transitions.dart';
import 'emoji_slot.dart';
import 'press_fx.dart';
import 'route_cover.dart';
import 'build_safe_callback.dart';
import 'bottom_pinned_scroll.dart';
import 'registered_profile.dart';
import 'profile_stories.dart';
import 'profile_crop.dart';
import 'chat_design.dart';
import 'chat_image_viewer.dart';
import 'ref_dialog.dart';
import 'server_address.dart';
import 'change_password.dart';
import 'member_drawer_gesture.dart';
import 'rooh_text.dart';
import 'i18n.dart';
import 'desktop_mode.dart';

export 'mic_status.dart' show memberIsCurrentlyOnMic;

const bool kAutoTest = bool.fromEnvironment('ROOH_AUTOTEST');

bool get kAutoTestNow {
  if (!kAutoTest) return false;
  if (kIsWeb) return true;
  try {
    return Platform.environment['ROOH_AUTOTEST'] != '0';
  } catch (_) {
    return true;
  }
}

const String _kServerOverride = String.fromEnvironment('ROOH_SERVER');
const String _kDefaultServerUrl = 'wss://gm3tnachat.devs.surf/ws';

String get kHttpBase {
  try {
    final u = Uri.parse(kServerUrl);
    final scheme = (u.scheme == 'wss' || u.scheme == 'https')
        ? 'https'
        : 'http';
    final port = u.hasPort ? ':${u.port}' : '';
    return '$scheme://${u.host}$port';
  } catch (_) {
    return 'https://gm3tnachat.devs.surf';
  }
}

String get kServerUrl {
  if (runtimeServerUrl.isNotEmpty) return runtimeServerUrl;
  if (_kServerOverride.isNotEmpty) return _kServerOverride;
  if (kIsWeb) {
    try {
      final u = Uri.base;
      final scheme = u.scheme == 'https' ? 'wss' : 'ws';
      final host = u.hasPort ? '${u.host}:${u.port}' : u.host;
      return '$scheme://$host/ws';
    } catch (_) {}
  }
  if (!kIsWeb) {
    try {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        return _kDefaultServerUrl;
      }
    } catch (_) {}
  }
  return _kDefaultServerUrl;
}

void main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      // برنامج ويندوز: إطارنا (بلا شريط ويندوز الأبيض) مثل صور Lgana.
      RoohWindow.ensureInitialized();
      // الويب على الحاسبة: كلك يمين يفتح قوائمنا مو قائمة المتصفح.
      if (kIsWeb && roohDesktop) {
        unawaited(BrowserContextMenu.disableContextMenu().catchError((Object _) {}));
      }
      // «اغلب اجهزة PC يعلك ويخرج» (v6.59.61): كل خطأ ينكتب بملف
      // %APPDATA%\RoohVoice\crash.log.
      CrashLog.init();
      if (!kIsWeb && Platform.isWindows) {
        try {
          JustAudioMediaKit.ensureInitialized(windows: true, linux: false);
        } catch (error, stack) {
          CrashLog.write('media_kit', error, stack);
        }
      }
      PlatformDispatcher.instance.onError = (error, stack) {
        debugPrint('uncaught: $error');
        CrashLog.write('uncaught', error, stack);
        return true;
      };
      FlutterError.onError = (details) {
        debugPrint('flutter error: ${details.exception}');
        CrashLog.write('flutter', details.exception, details.stack);
      };
      // إذا البرنامج طاح المرة الفاتت وهو ياخذ صوت الحاسبة، نطفي الخيار
      // حتى ما يرجع يطيح.
      await RoomShareCapture.recoverAfterCrash();
      await DeviceId.load();
      // هواتف الكامرة السودة (ريلمي/اوبو/MediaTek): WebRTC بالترميز البرمجي
      // — لازم ينطلب قبل أول استعمال لـWebRTC (بس على هاي الهواتف).
      await CameraQuirks.init();
      // آخر تبويب سمايلات استعملته (يرجع عليه لمن تفتح اللوحة).
      unawaited(_EmojiKeyboardState.preloadRememberedTab());
      // خط العربي نفس التطبيقات العادية (المرجع) — قبل أول رسم.
      await SystemArabicFont.load();
      await loadChatDesignPreference();
      await loadServerAddress();
      // لغة التطبيق (عربي/English) قبل أول رسم.
      await loadRoohLanguage();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      runApp(const RoohApp());
    },
    (error, stack) {
      debugPrint('zone error: $error');
      CrashLog.write('zone', error, stack);
    },
  );
}

VoiceClient? roohClient;

/// نفس roohClient بس يبلّغ لما يتجهّز (لطبقة الكامرة العائمة فوك كل الصفحات).
final ValueNotifier<VoiceClient?> roohClientListenable =
    ValueNotifier<VoiceClient?>(null);

/// مفتاح الـNavigator — طبقة الكامرة العائمة فوك الـNavigator تحتاجه حتى
/// تفتح قائمة «تبليغ / تكبير الحجم».
final GlobalKey<NavigatorState> roohNavigatorKey = GlobalKey<NavigatorState>();

/// ألوان الرتب مأخوذة بالبكسل من صور المرجع: الروت برتقالي #FF9A00
/// (قبل جان #FA9A00 — أغمق شعرة من المرجع، هذا الفرق اللي ينحس)،
/// الماستر وصاحب الروم أحمر #D20000، ماستر البنات وردي #E20CEB،
/// الأدمن أزرق غامق #1408B4.
Color rankColorFor(int rank, {bool support = false}) {
  switch (rank) {
    case 1:
      return const Color(0xFF92499E);
    case 9:
      return const Color(0xFFFF7A00);
    case 8:
      // الدعم الفني: ذهبي متوهج، مميز عن الكل.
      return const Color(0xFFE6A800);
    case 7:
      return const Color(0xFFFF9A00);
    case 6:
      return const Color(0xFFD20000);
    case 5:
      return const Color(0xFFE20CEB);
    case 4:
      return const Color(0xFFD20000);
    case 3:
      return const Color(0xFF07851C);
    case 2:
      return const Color(0xFF1408B4);
    default:
      if (support) return const Color(0xFFE6A800);
      // الزائر (يوزر) أسود صافي مثل صور المرجع.
      return const Color(0xFF000000);
  }
}

List<Shadow> rankGlowShadows(int rank) => rank == 9
    ? const [
        Shadow(color: Color(0xB3FF7A00), blurRadius: 7),
        Shadow(color: Color(0x66FFAA33), blurRadius: 14),
      ]
    : rank == 8
    ? const [
        // توهج ذهبي.
        Shadow(color: Color(0xE6FFC400), blurRadius: 6),
        Shadow(color: Color(0x99FFD54F), blurRadius: 14),
      ]
    : const [];

/// لون اسم العضو: الدعم الفني ياخذ لونه المختار من لوحة الدعم (إذا موجود)،
/// والباقي ألوان الرتب.
Color memberNameColor(Member member) {
  final custom = member.nameColor;
  if (custom != null && (member.role == 8 || member.support || member.registeredProfileType == 'premium')) {
    return Color(custom);
  }
  return rankColorFor(member.role, support: member.support);
}

/// 6.59.80: ألوان الاسم المميز المتحركة (فاضية = مطفي).
List<Color> memberMovingNameColors(Member member) =>
    member.registeredProfileType == 'premium' && member.nameColors.length >= 2
        ? [for (final value in member.nameColors) Color(value)]
        : const <Color>[];

/// الاسم بقائمة الأعضاء: إذا الاسم المميز إله ألوان متحركة تمشي على حروفه.
Widget memberListNameText(Member member, Widget text) {
  final colors = memberMovingNameColors(member);
  if (colors.isEmpty) return text;
  return MovingNameText(colors: colors, child: text);
}

/// وزن الاسم بقائمة الأعضاء (مثل المرجع): الرتب والدعم عريض، والزائر بلا
/// رتبة عادي. بالعام كل الأسماء عريضة.
FontWeight memberListNameWeight(Member member) =>
    member.role > 0 || member.support ? FontWeight.w700 : FontWeight.w400;

/// توهج الاسم: لون الدعم المختار يتوهج بلون التوهج اللي اختاره (أو بنفس
/// لونه) وبالقوة اللي حددها؛ والباقي مثل قبل.
List<Shadow> memberGlowShadows(Member member) {
  final custom = member.nameColor;
  if (member.role == 8 || member.support || member.registeredProfileType == 'premium') {
    if (custom != null ||
        member.nameGlow != null ||
        member.nameGlowStrength != null) {
      final base = custom != null ? Color(custom) : rankColorFor(8);
      return supportGlowShadows(
        base,
        glow: member.nameGlow == null ? null : Color(member.nameGlow!),
        strength: member.nameGlowStrength ?? 5,
      );
    }
  }
  return rankGlowShadows(member.role);
}

/// توهج اسم الدعم: [glow] لون الضل (null = نفس لون الاسم)، و[strength]
/// 0 (بلا توهج) .. 10 (توهج قوي)؛ 5 = الشكل الافتراضي القديم.
List<Shadow> supportGlowShadows(
  Color color, {
  Color? glow,
  int strength = 5,
}) => nameGlowShadows(color, glow: glow, strength: strength);

/// الترحيب: «%NAME%» (بأي حالة أحرف) تصير اسم اللي يشوف الترحيب.
String roomWelcomeForViewer(String welcome, String viewerName) {
  final name = viewerName.trim();
  return welcome.replaceAll(
    RegExp('%name%', caseSensitive: false),
    name.isEmpty ? 'زائر' : name,
  );
}

@visibleForTesting
Member? chatMemberForSender(Iterable<Member> members, String? senderId) {
  if (senderId == null || senderId.isEmpty) return null;
  for (final member in members) {
    if (member.id == senderId) return member;
  }
  return null;
}

/// شكل العضو مثل ما يبين برسائله (الاسم، اللون، التوهج، الصورة، الملف) —
/// بدون المايك والكلام والحاضرين.
int chatMemberLookHash(Member m) => Object.hash(
  m.id,
  m.deviceId,
  m.name,
  m.avatar,
  m.role,
  m.support,
  m.nameColor,
  m.nameGlow,
  m.nameGlowStrength,
  Object.hashAll(m.nameColors),
  m.registered,
  m.registeredProfileType,
  m.badge,
  m.badgeScale,
  m.textColor,
);

/// «اكو ثكل بالعام»: الشارات والخلفيات المرفوعة ممكن تكون صور كبيرة (أو
/// GIF متحرك بحجم كبير) — جانت تنفك بحجمها الكامل لكل إطار بكل رسالة وسطر
/// أعضاء. هسه تنفك بحجم صغير يكفي للعرض (أخف هواية على المعالج والذاكرة).
ImageProvider roohSmallNetImage(String url, {int size = 160, Map<String, String>? headers}) =>
    ResizeImage(
      NetworkImage(url, headers: headers),
      width: size,
      height: size,
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );

/// شكل كل الأعضاء — يتغيّر بس إذا تغيّر شي يبين بالعام (أو دخل/طلع أحد).
int chatMembersLookHash(Iterable<Member> members) =>
    Object.hashAll(members.map(chatMemberLookHash));

/// رسالة محفوظة بالعام ويه شكل صاحبها وقت ما انبنت.
class _CachedBubble {
  const _CachedBubble(this.look, this.widget);
  final int look;
  final Widget widget;
}

String rankNameFor(int rank, {bool support = false}) {
  switch (rank) {
    case 1:
      return 'ممبر';
    case 9:
      return 'صاحب البرنامج';
    case 8:
      return 'دعم فني';
    case 7:
      return 'ROOT';
    case 6:
      return 'ماستر رئيسي';
    case 5:
      return 'ماستر بنت';
    case 4:
      return 'ماستر';
    case 3:
      return 'سوبر أدمن';
    case 2:
      return 'أدمن';
    default:
      if (support) return 'دعم فني';
      return 'زائر';
  }
}

Color roohColorFor(String seed) {
  var hash = 0;
  for (final unit in seed.codeUnits) {
    hash = (hash * 31 + unit) % 360;
  }
  return HSLColor.fromAHSL(1, hash.toDouble(), 0.7, 0.55).toColor();
}

const kChatBg = Color(0xFFFFFFFF);

/// حجم السمايل داخل رسائل العام — ثابت وما يتأثر بحجم الخط.
const double kRoomChatEmojiSize = 30;

/* ═══ حجم خط العام بالحاسبة ═══
 * «من اكبر الخط من الاعدادات، العام كله يكبر: اسم المستخدم والنص والأيقونة
 * والوقت»: الحجم الأصلي 20 (زر «الحجم الأصلي»)، وأكبر شي 40. الاسم والصورة
 * والوقت والشريط الرمادي يكبرون بنفس النسبة — السمايلات تبقى بحجمها. الهاتف
 * ما يتغير. */
const double kDesktopChatBaseTextSize = 20;
const double kDesktopChatMaxTextSize = 40;

/// أعلى حجم خط للعام/الخاص بهذا الجهاز.
double get roomChatMaxTextSize =>
    roohDesktop ? kDesktopChatMaxTextSize : 30.0;

/// نسبة تكبير العام بالحاسبة (1 بالحجم الأصلي، 2 بأكبر حجم). الهاتف دائماً 1.
double desktopChatZoom(double textSize) => roohDesktop
    ? (textSize / kDesktopChatBaseTextSize).clamp(0.8, 2.0).toDouble()
    : 1.0;

/// تكبير/تصغير خط العام لكل الأسطر (v6.59.62): «من اكبر الخط او اصغره
/// رسالة عامة واسم الشخص ومال المشرف ما تكبر». الحاسبة = desktopChatZoom،
/// والهاتف نسبة للحجم الأصلي (18).
double roomChatScale(double textSize) => roohDesktop
    ? desktopChatZoom(textSize)
    : (textSize / 18).clamp(0.7, 2.0).toDouble();

class _RoomPngIcon extends StatelessWidget {
  const _RoomPngIcon(this.name, {this.size = roomHeaderActionIconSize});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/room_icons/$name.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
  );
}

/// أيقونة الخاص وقت توصل رسالة جديدة (pvt2: نفس الفقاعات ويا نقطة حمرة).
class _DmNewMessageIcon extends StatelessWidget {
  const _DmNewMessageIcon();

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/reference_icons/pvt2.png',
    width: roomHeaderActionIconSize,
    height: roomHeaderActionIconSize,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
  );
}

class RoohApp extends StatelessWidget {
  const RoohApp({super.key});

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    // اللغة: عربي (من اليمين) أو English (من اليسار) — كل البرنامج.
    return ValueListenableBuilder<String>(
      valueListenable: roohLanguage,
      builder: (context, lang, _) => ValueListenableBuilder<RoomTheme>(
      valueListenable: roomAppearance,
      builder: (context, palette, _) => MaterialApp(
        title: gm3tnaProductName,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          // العربي بخط واجهة النظام (نفس المرجع)؛ اللاتيني يبقى Roboto.
          fontFamilyFallback: SystemArabicFont.fallback,
          colorScheme: ColorScheme.fromSeed(
            seedColor: palette.interfaceColor,
            primary: palette.interfaceColor,
            onPrimary: palette.actionTextColor,
            surface: palette.chatColor,
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: palette.pageColor,
          appBarTheme: AppBarTheme(
            backgroundColor: palette.interfaceColor,
            foregroundColor: palette.actionTextColor,
            systemOverlayStyle: palette.systemOverlayStyle,
          ),
          visualDensity: VisualDensity.compact,
          splashFactory: InkSparkle.splashFactory,
          // فتح/رجوع الصفحات مثل المرجع: تنزلق من اليسار والقديمة تزحف يمين.
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: <TargetPlatform, PageTransitionsBuilder>{
              TargetPlatform.android: RefSlidePageTransitionsBuilder(),
              TargetPlatform.iOS: RefSlidePageTransitionsBuilder(),
              TargetPlatform.windows: RefSlidePageTransitionsBuilder(),
              TargetPlatform.linux: RefSlidePageTransitionsBuilder(),
              TargetPlatform.macOS: RefSlidePageTransitionsBuilder(),
              TargetPlatform.fuchsia: RefSlidePageTransitionsBuilder(),
            },
          ),
          dialogTheme: DialogThemeData(
            backgroundColor: palette.isRoomActive
                ? palette.roomMenuSurfaceColor
                : Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          snackBarTheme: SnackBarThemeData(
            backgroundColor: palette.notificationSurfaceColor,
            contentTextStyle: TextStyle(
              color: palette.notificationTextColor,
              fontSize: 13.5,
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: palette.isRoomActive
                ? palette.roomMenuSurfaceColor
                : Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 12,
            ),
            hintStyle: const TextStyle(color: kTextFaint, fontSize: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(30),
              borderSide: BorderSide.none,
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: palette.interfaceColor,
              disabledBackgroundColor: palette.interfaceColor,
              foregroundColor: palette.actionTextColor,
              disabledForegroundColor: palette.actionTextColor.withValues(
                alpha: 0.45,
              ),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              backgroundColor: palette.interfaceColor,
              disabledBackgroundColor: palette.interfaceColor,
              foregroundColor: palette.actionTextColor,
              disabledForegroundColor: palette.actionTextColor.withValues(
                alpha: 0.45,
              ),
              side: BorderSide(
                color: palette.interfaceColor.withValues(
                  alpha: palette.isRoomActive ? 0.38 : 0.28,
                ),
              ),
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.interfaceColor,
              disabledBackgroundColor: palette.interfaceColor,
              foregroundColor: palette.actionTextColor,
              disabledForegroundColor: palette.actionTextColor.withValues(
                alpha: 0.45,
              ),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: palette.interfaceColor,
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          iconTheme: const IconThemeData(color: kTextDim, size: 20),
          popupMenuTheme: PopupMenuThemeData(
            color: palette.isRoomActive ? palette.roomMenuSurfaceColor : null,
            surfaceTintColor: Colors.transparent,
          ),
        ),
        locale: Locale(lang),
        navigatorKey: roohNavigatorKey,
        // نعرف أي صفحة مخفية تحت صفحة كاملة (الغرفة تحت الخاص) حتى ما
        // تنبني على الفاضي — RouteCoverAwareState.
        navigatorObservers: roohNavigatorObservers,
        // جسر مؤقت: الحزم الخارجية اللي بعدها تستعمل flutter/material القديمة
        // تشوف نفس الثيم والترجمة (من دليل الانتقال لـmaterial_ui).
        // ignore: deprecated_member_use
        builder: (context, child) => MinimizeSizeGuard(child: MaterialUiCompatibilityBridge(child: RoohLang(
          lang: lang,
          child: Directionality(
          textDirection: lang == kRoohLangEnglish
              ? TextDirection.ltr
              : TextDirection.rtl,
          child: RoomAppearanceScope(
            appearance: roomAppearance,
            child: RoomSystemFrame(
              theme: palette,
              // نوافذ الكامرة العائمة فوك كل البرنامج (العام، قائمة الأعضاء،
              // الخاص، الملفات…) مو بس فوك العام — مثل المرجع.
              child: Stack(
                children: [
                  Positioned.fill(child: child ?? const SizedBox.shrink()),
                  Positioned.fill(
                    child: ValueListenableBuilder<VoiceClient?>(
                      valueListenable: roohClientListenable,
                      builder: (context, client, _) => client == null
                          ? const SizedBox.shrink()
                          : FloatingCameraWindows(client: client),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ))),
        home: const HomePage(),
      ),
      ),
    );
  }
}

class _SpeakingMark extends StatefulWidget {
  const _SpeakingMark();
  @override
  State<_SpeakingMark> createState() => _SpeakingMarkState();
}

class _SpeakingMarkState extends State<_SpeakingMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (t + i * 0.22) % 1.0;
            final h = 6 + (phase < 0.5 ? phase : 1 - phase) * 12;
            return Container(
              width: 3,
              height: h,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981),
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with WidgetsBindingObserver, RouteCoverAwareState<HomePage> {
  // تحديثات الغرفة تتجمع (كل ١٦ مِث مرة وحدة) — سيل رسائل أو حركة مايك
  // ما يعيد رسم الغرفة كاملة لكل رسالة: الدردشة أخف عند الكل.
  final _clientUiUpdates = BuildSafeCallback(
    coalesceWindow: const Duration(milliseconds: 16),
  );
  late final VoiceClient _client;
  final TextEditingController _nameController = TextEditingController(text: '');
  final FocusNode _nameFocus = FocusNode();
  final TextEditingController _chatInput = TextEditingController();
  final FocusNode _chatFocus = FocusNode();
  final Set<String> _chatMentionDeviceIds = <String>{};
  double _chatTextSize = roohDesktop ? kDesktopChatBaseTextSize : 18;

  bool _exploring = true;
  Map<String, dynamic>? _lastRoom;
  Timer? _ticker;
  Timer? _royalEntryTimer;
  int _seenRoyalEntry = 0;
  String? _royalEntryName;
  bool _busy = false;
  bool _appIsResumed = true;

  bool _emojiOpen = false;
  /// شريط الغرفة الفوكاني — القوائم (الثلاث شخطات/الحالة) تطلع تحته.
  final GlobalKey _roomHeaderKey = GlobalKey();
  /// شريط الكتابة — نافذة «ارسال صورة / كاميرا» تطلع فوكه.
  final GlobalKey _composerKey = GlobalKey();

  /// مكان القائمة وقت السحب — notifier حتى بس القائمة تتحدث مع الإصبع.
  final ValueNotifier<double?> _membersDrawerDragLeft = ValueNotifier<double?>(
    null,
  );
  double _membersDrawerDragStartX = 0;
  double _membersDrawerDragStartLeft = 0;
  bool _membersDrawerDragging = false;

  static const double _kDrawerRatio = 0.90;
  static const double _kDrawerEdgeWidth = 56;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _claimBackButton());
    _client = VoiceClient(serverUrl: kServerUrl)..addListener(_onChange);
    roohClient = _client;
    roohClientListenable.value = _client;
    roomMentionHandler = _mentionMember;
    if (kAutoTestNow) {
      _client.diagSink = (line) {
        try {
          (_client as dynamic).sendDiag(line);
        } catch (_) {}
      };
    }
    unawaited(_loadSavedProfile());
    unawaited(loadIgnoredRoomMembers());
    RoomKeyboardHeight.i.ensureStarted();
    _client.connect();
    // تشغيل جديد: نعرض الدول والغرف — إلا إذا النظام قتل التطبيق وهو بالغرفة
    // (انسحب من الخلفية) والإشعار بعده موجود: نرجّعه لنفس الغرفة.
    unawaited(_restoreRoomAfterKill());
    unawaited(_client.loadFavorites());
    unawaited(_askPermissions());
    // «اتصال» تلقائي: إذا إجاني اتصال واني بالغرفة الحالة تتحول «اتصال»
    // ومن ينسد ترجع مثل ما كانت.
    _callWatch = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_syncPhoneCallStatus());
    });
    _ticker = Timer.periodic(const Duration(seconds: 10), (_) {
      // نبضة «بعدني بالغرفة» — حتى لو النظام قتل التطبيق نرجعه للغرفة.
      if (_client.joined) {
        unawaited(
          SharedPreferences.getInstance().then(
            (prefs) => prefs.setInt(
              'rooh.inRoomAt',
              DateTime.now().millisecondsSinceEpoch,
            ),
          ),
        );
      }
      if (!_appIsResumed ||
          !_client.joined ||
          _client.status != LinkStatus.online) {
        return;
      }
      unawaited(_client.refreshDiagnostics());
    });
  }

  /// المستخدم: «من اسحبه من الخلفية وهو بالإشعارات وأضغط الإشعار يرجعني
  /// للدول — مفروض بعدني بالغرفة». بعض الهواتف تقتل التطبيق عند السحب بس
  /// خدمة الإشعار ترجع تشتغل. إذا الخدمة شغالة والغرفة محفوظة، ندخل نفس
  /// الغرفة بنفس الاسم والدخول آلياً.
  Future<void> _restoreRoomAfterKill() async {
    SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final inRoom = prefs.getBool('rooh.inRoom') == true;
    final roomId = prefs.getString('rooh.roomId') ?? '';
    final joinName = (prefs.getString('rooh.joinName') ?? '').trim();
    final serviceAlive = await RoohKeepAlive.serviceRunning();
    // آخر مرة جان بالغرفة (نبضة كل 10 ثواني). بعض الهواتف تقتل التطبيق
    // وخدمته سوية لمن ينسحب من الخلفية، فما نعتمد بس على الخدمة.
    final lastAliveAt = prefs.getInt('rooh.inRoomAt') ?? 0;
    final recentlyInRoom = lastAliveAt > 0 &&
        DateTime.now().millisecondsSinceEpoch - lastAliveAt <
            const Duration(minutes: 30).inMilliseconds;
    if (!inRoom ||
        roomId.isEmpty ||
        joinName.length < 2 ||
        !(serviceAlive || recentlyInRoom)) {
      await _clearSavedRoom();
      if (serviceAlive && !inRoom) await RoohKeepAlive.stop();
      return;
    }
    final joinAvatar = prefs.getString('rooh.joinAvatar') ?? _avatar;
    // نفس الدخول (عضو / اسم مسجل) من آخر دخول ناجح.
    try {
      final raw = prefs.getString('rooh.lastLogin');
      if (raw != null && raw.isNotEmpty) {
        final last = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final user = (last['name'] ?? '').toString();
        final pass = (last['pass'] ?? '').toString();
        if (user.trim().toLowerCase() == joinName.toLowerCase() &&
            pass.isNotEmpty) {
          if (last['isRegistered'] == true) {
            _client.queueRegisteredLogin(
              user,
              pass,
              (last['permissionPass'] ?? '').toString(),
            );
          } else if (last['isMember'] == true) {
            _client.queueLogin(user, pass);
          }
        }
      }
    } catch (_) {}
    // ننتظر الاتصال بالسيرفر (أقصى شي 15 ثانية).
    for (var i = 0; i < 30; i++) {
      if (!mounted) return;
      if (_client.status == LinkStatus.online) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (!mounted || _client.joined) return;
    final room = <String, dynamic>{
      'id': roomId,
      'name': prefs.getString('rooh.roomName') ?? '',
      'country': prefs.getString('rooh.roomCountry') ?? '',
    };
    setState(() {
      _avatar = joinAvatar;
      _lastRoom = room;
    });
    _resumeJoinPending = true;
    _client.joinRoom(room, joinName, joinAvatar, resuming: true);
  }

  bool _permissionsAsked = false;

  Future<void> _askPermissions() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted || _permissionsAsked) return;
    // التطبيق ممكن يقوم بالخلفية بلا شاشة (خدمة الإشعار رجّعته للغرفة):
    // الأذونات تنطلب بس لمن الشاشة ظاهرة.
    // الحاسبة: الأذونات تنطلب مرة وحدة بالتشغيل — مو أول ما ترجع النافذة من
    // التصغير وانت على المايك (6.59.84).
    if (!roohDesktop &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _permissionsAsked = true;
    try {
      await _client.requestStartupPermissions();
      await RoohKeepAlive.askBattery();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _openSettings() async {
    await _client.openSystemSettings();
    await Future<void>.delayed(const Duration(seconds: 1));
    await _client.refreshPermissions();
    if (mounted) setState(() {});
  }

  /// يرسل لون/حجم/عريض خطي للسيرفر — رسائلي تطلع بيهم عند الكل.
  Future<void> _pushMyTextStyle({int? color, double? size}) async {
    final prefs = await SharedPreferences.getInstance();
    _client.updatePublicProfile(
      textColor: color,
      textSize: size ?? prefs.getDouble('rooh.chat.textSize') ?? 18,
      textBold: prefs.getBool('ui.boldText') ?? false,
      textItalic: prefs.getBool('ui.italicText') ?? false,
    );
  }

  Future<void> _openUiSettings({int initialTab = 0}) async {
    final registeredSelf = _client.members.any(
      (member) =>
          member.registered &&
          (member.id == _client.selfId ||
              member.deviceId == _client.selfDeviceId),
    );
    // الحاسبة: نافذة «أنا» (Capture20/21) — تبويب كلمة المرور يقصّرها.
    final windowSize = ValueNotifier<Size>(const Size(390, 700));
    await Navigator.of(context).push<void>(
      roohPageRoute<void>(
        desktopSize: const Size(390, 700),
        desktopSizeNotifier: windowSize,
        builder: (_) => AppSettingsScreen(
          client: _client.joined ? _client : null,
          windowSize: windowSize,
          initialTab: registeredSelf ? initialTab : 0,
          onEditProfile: registeredSelf
              ? () => unawaited(_showRegisteredProfileEditor())
              : null,
          // «صورة الملف»: صفحة التعديل على تبويب «صور» (الصورة والخلفية
          // والنموذج الحي). «الصور»: ألبوم صوري بملفي.
          onProfilePhoto: registeredSelf
              ? () => unawaited(_showRegisteredProfileEditor(initialTab: 1))
              : null,
          onProfileGallery: registeredSelf
              ? () => unawaited(_openOwnProfilePhotos())
              : null,
          // «صلاحياتي ما تظهر أصلاً إذا ما داخل بصلاحية» (v6.59.66).
          onPermissions: _client.joined && _client.myRank > 0
              ? () => unawaited(_showMyPermissions())
              : null,
          onSaved: (color, size) {
            unawaited(_pushMyTextStyle(color: color, size: size));
            unawaited(
              SharedPreferences.getInstance().then((prefs) {
                roohChatBold.value = prefs.getBool('ui.boldText') ?? false;
                if (mounted) setState(() {});
              }),
            );
            if (mounted) setState(() => _chatTextSize = size);
          },
        ),
      ),
    );
    windowSize.dispose();
    await _loadSavedProfile();
  }

  Future<bool> _confirmExit() =>
      showRefConfirm(context, 'هل تريد مغادرة البرنامج ؟');

  Future<void> _confirmLeaveRoom() async {
    roohMembersOpen.value = false;
    final ok = await showRefConfirm(context, 'هل تريد مغادرة الغرفة ؟');
    if (!ok || !mounted) return;
    final roomsReturn = _roomsListReturn();
    setState(() {
      _exploring = true;
      _lastRoom = roomsReturn;
    });
    _client.leave();
    unawaited(_clearSavedRoom());
  }

  /// «من اضغط منيو وخروج من الغرفة المفروض يرجعني للغرف، ديرجعني للدول»:
  /// الخروج يفتح قائمة غرف نفس الدولة مباشرة.
  Map<String, dynamic>? _roomsListReturn() {
    final country = _client.roomCountry;
    if (country.isEmpty) return _lastRoom;
    return {
      ...?_lastRoom,
      'id': _client.roomId,
      'name': _client.roomName,
      'country': country,
      'returnToCountry': true,
    };
  }

  @override
  void dispose() {
    _clientUiUpdates.dispose();
    _membersDrawerDragLeft.dispose();
    _ticker?.cancel();
    _royalEntryTimer?.cancel();
    _callWatch?.cancel();
    _client.removeListener(_onChange);
    _client.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _nameFocus.dispose();
    _nameController.dispose();
    _emojiRetireTimer?.cancel();
    _chatInput.dispose();
    _chatFocus.dispose();
    super.dispose();
  }

  bool _keyboardWasOpen = false;

  /* ═══ لوحة السمايلات مثل المرجع ═══
   * ارتفاعها نفس ارتفاع الكيبورد بالضبط (RoomKeyboardHeight)، فلما تتبدل
   * بين الكيبورد والسمايلات شريط الكتابة يبقى بمكانه وما ينط.
   * ⚠️ الصفحة هنا ما تقرا ارتفاع الكيبورد بالـbuild: لو تقراه تنبني كلها
   * بكل إطار من حركة الكيبورد (هذا جان سبب الثكل). RoomEmojiSlot يتكفل. */
  bool _emojiRetiring = false;
  Timer? _emojiRetireTimer;

  /// إذا الكيبورد تسكّر (زر الرجوع مثلاً) نفك تركيز مربع الكتابة،
  /// حتى ما يرجع الكيبورد لحاله بعدين لما أدوس على العام.
  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final inset = RoomKeyboardHeight.currentInset();
    final open = inset > 0;
    // الكيبورد كمل طلوعه: نشيل لوحة السمايلات اللي كانت ماسكة مكانه.
    if (_emojiRetiring && inset >= RoomKeyboardHeight.i.full - 2) {
      _finishEmojiRetire();
    }
    if (_keyboardWasOpen && !open && !_emojiOpen && _chatFocus.hasFocus) {
      _chatFocus.unfocus();
    }
    _keyboardWasOpen = open;
  }

  void _finishEmojiRetire() {
    _emojiRetireTimer?.cancel();
    _emojiRetireTimer = null;
    if (!_emojiRetiring) return;
    if (mounted) {
      setState(() => _emojiRetiring = false);
    } else {
      _emojiRetiring = false;
    }
  }

  /// من السمايلات للكيبورد: اللوحة تبقى ماسكة المكان لحد ما يطلع الكيبورد.
  void _switchEmojiToKeyboard() {
    if (!_emojiOpen) return;
    _emojiRetireTimer?.cancel();
    setState(() {
      _emojiOpen = false;
      _emojiRetiring = true;
    });
    _emojiRetireTimer = Timer(
      const Duration(milliseconds: 650),
      _finishEmojiRetire,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    _client.setBackground(!_appIsResumed);
    if (!_appIsResumed) return;
    if (roohDesktop) {
      /* 6.59.84: بعد ما ترجع النافذة من التصغير نجبر رسم جديد (مرتين —
       * وحدة فوراً ووحدة بعد ما ويندوز يرجّع الحجم)، حتى الصفحة ما تبقى
       * على آخر صورة قبل التصغير. */
      WidgetsBinding.instance.scheduleForcedFrame();
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted) WidgetsBinding.instance.scheduleForcedFrame();
      });
    }
    _claimBackButton();
    if (!_permissionsAsked) unawaited(_askPermissions());
    _client.ensureAlive();
    // Do not automatically rejoin a room when the app returns to foreground.
  }

  /* «حذفت التطبيق من الخلفية وضل بالاشعارات، رجعت طبيت عليه ورجعت للغرفة —
   * زر الرجوع ما يطلع هل تريد مغادرة الغرفة، يطلعني فوراً برا»: البرنامج
   * يبقى شغال (المحرك والإشعار)، والصفحة اللي تنفتح من الإشعار جديدة ما تعرف
   * إن زر الرجوع يروح لـFlutter (أندرويد الجديد: الرجوع التنبؤي)، فتنسد.
   * هسه كل ما يرجع البرنامج للواجهة نبلّغ أندرويد إن الرجوع علينا — فتطلع
   * «هل تريد مغادرة الغرفة» مثل العادة. */
  void _claimBackButton() {
    if (kIsWeb || !Platform.isAndroid) return;
    unawaited(SystemNavigator.setFrameworkHandlesBack(true).catchError((Object _) {}));
  }

  bool _autoRan = false;
  String _avatar = '';
  bool _avatarOpen = false;
  bool _wasKeepingRoom = false;
  bool _wasMic = false;

  void _onChange() => _clientUiUpdates.run(_applyClientChange);

  void _applyClientChange() {
    if (!mounted) return;
    roomAppearance.updateRoom(_client.roomSettings, joined: _client.joined);
    if (!_client.joined) {
      _royalEntryTimer?.cancel();
      _royalEntryName = null;
      _seenRoyalEntry = _client.royalEntryRevision;
    } else if (_seenRoyalEntry != _client.royalEntryRevision) {
      _seenRoyalEntry = _client.royalEntryRevision;
      _royalEntryName = _client.royalEntryName;
      _royalEntryTimer?.cancel();
      _royalEntryTimer = Timer(Duration(seconds: roohDesktop ? 6 : 5), () {
        if (mounted) setState(() => _royalEntryName = null);
      });
    }
    // الغرفة مخفية تحت الخاص (أو صفحة ثانية): ما تنبني على الفاضي وانت
    // تكتب — تنبني مرة وحدة لمن ترجع (RouteCoverAwareState).
    refreshUnlessCovered();
    _syncKeepAlive();
    _maybeAutoTest();
    _syncJoinedAvatar();
    _checkKickedOrBanned();
    _checkModerationNotice();
    _checkJoinError();
    _checkGateRequests();
    _checkWarning();
    _checkStopNotice();
    _guardCamera();
    if (roohDesktop) _syncDesktopDmTabs();
  }

  /// نسخة الحاسبة: رسالة خاص جديدة من أحد ما عنده تبويب = يطلع تبويبه
  /// (بلا ما ينفتح فوك العام)، ويتلوّن لحد ما تفتحه.
  void _syncDesktopDmTabs() {
    final tabs = DesktopDmTabs.i;
    tabs.attached = _client.joined;
    if (!_client.joined) {
      tabs.reset();
      return;
    }
    for (final entry in _client.dmUnread.entries) {
      if (entry.value <= 0 || tabs.tabFor(entry.key) != null) continue;
      final member = _client.memberByDevice(entry.key);
      if (member == null) continue;
      tabs.open(member, select: false);
    }
  }

  /// «اختار ايقونة وادخل للغرفة وارجع اغادر — ما تطلع نفس المختارة»:
  /// صفحة الغرف تنشال أول ما يصير الدخول (قبل ما توصل لـonEntered)، فالايقونة
  /// اللي ثبتها السيرفر ما جانت توصل لهنا ولا تنحفظ. هسه نزامنها أول ما
  /// ندخل — فمربع الدخول الجاي يطلع بنفس الايقونة المختارة.
  void _syncJoinedAvatar() {
    if (!_client.joined) return;
    final serverAvatar = _client.selfAvatar.trim();
    if (serverAvatar.isEmpty || serverAvatar == _avatar) return;
    _avatar = serverAvatar;
    unawaited(_saveAvatar(serverAvatar));
  }

  /// تحذير من مشرف: نفس نافذة المرجع بزر «موافق».
  bool _warningOpen = false;
  void _checkWarning() {
    final warning = _client.pendingWarning;
    if (warning == null || _warningOpen) return;
    _client.pendingWarning = null;
    _warningOpen = true;
    unawaited(
      showRefNotice(
        context,
        'تحذير من ${warning.byName}\n${warning.text}',
        bold: false,
      ).whenComplete(() => _warningOpen = false),
    );
  }

  /// «تم ايقافك من قبل…» — نفس نافذة المرجع.
  bool _stopNoticeOpen = false;
  void _checkStopNotice() {
    final notice = _client.pendingStopNotice;
    if (notice == null || _stopNoticeOpen) return;
    _client.pendingStopNotice = null;
    _stopNoticeOpen = true;
    final duration = notice.minutes > 0
        ? '${notice.minutes} دقيقة'
        : 'غير محددة';
    final by = notice.byName.isEmpty ? '' : ' ${notice.byName}';
    const labels = <String, String>{
      'chat': 'الرسائل العامة',
      'dm': 'الرسائل الخاصة',
      'talk': 'التحدث',
      'camera': 'الكاميرا',
    };
    final scopes = notice.scopes.isEmpty
        ? labels.keys.toList()
        : notice.scopes;
    final blocked = [
      for (final key in labels.keys)
        if (scopes.contains(key)) labels[key]!,
    ].join('\n');
    unawaited(
      showRefNotice(
        context,
        'تم ايقافك من قبل$by..!!\n'
        'المدة: $duration\n'
        'انت الان محظور من استخدام :\n'
        '$blocked',
      ).whenComplete(() => _stopNoticeOpen = false),
    );
  }

  /// المشرف: نافذة قبول/رفض لكل زائر واقف عند بوابة الغرفة.
  bool _gateDialogOpen = false;
  void _checkGateRequests() {
    if (_gateDialogOpen || !_client.joined || _client.gateRequests.isEmpty) {
      return;
    }
    final request = _client.gateRequests.first;
    _gateDialogOpen = true;
    unawaited(
      showRefDialog<bool>(
        context,
        message: '«${request.$2}» يطلب الدخول للغرفة',
        actions: const [
          RefDialogAction<bool>('قبول', true),
          RefDialogAction<bool>('رفض', false),
        ],
      ).then((answer) {
        _gateDialogOpen = false;
        if (!mounted) return;
        if (answer == null) {
          // أُغلقت بدون جواب: نشيلها من القائمة حتى ما ترجع تطلع بكل تحديث.
          _client.gateRequests.removeWhere((r) => r.$1 == request.$1);
        } else {
          _client.answerGate(request.$1, answer);
        }
        _checkGateRequests();
      }),
    );
  }

  bool _camGuardBusy = false;
  void _guardCamera() {
    if (_camGuardBusy) return;
    if (_client.camera.isOn && !_client.joined) {
      _camGuardBusy = true;
      unawaited(
        _client.camera.stop().whenComplete(() {
          _camGuardBusy = false;
        }),
      );
    }
  }

  /* «الكامرة ليش هيج مرتين موافقة؟ … هاي علامة منبثقة الغية»: طلبات
   * مشاهدة كامرتي ما تطلع بنافذة منبثقة بعد — بس بقائمة الكامرة (قبول /
   * رفض / تجاهل). إذا انت بصفحة ثانية (الخاص…) الطلب ينتظرك بالقائمة. */

  Future<void> _toggleCamera() async {
    final cam = _client.camera;
    if (cam.isOn) {
      await cam.stop();
      if (mounted) setState(() {});
      return;
    }
    final denial = _client.cameraStartDenial;
    if (denial != null) {
      await showRefNotice(context, denial);
      return;
    }
    final ok = await cam.start();
    if (mounted) setState(() {});
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(cam.lastError ?? 'تعذّر فتح الكامرة')),
      );
    }
  }

  /* «هاي واجهات شنو ضفتة … كاعد يظهرن ثنينهن»: لمن تدخل غرفة من القائمة،
   * شاشة الغرف (explore) هي اللي تعرض الخطأ بنافذة المرجع («يرجى ادخال
   * كلمة مرور صحيحة» بزر موافق). هنا جانت تطلع نافذة ثانية فوكها بنفس
   * الوقت. هسه هذي تشتغل بس لرجوع الغرفة التلقائي (resume)، وبنفس نافذة
   * المرجع. */
  bool _resumeJoinPending = false;

  void _checkJoinError() {
    if (_client.joined) _resumeJoinPending = false;
    if (_client.awaitingJoinResult) return;
    final err = _client.joinError;
    if (err == null || err.isEmpty) return;
    if (_exploring && !_resumeJoinPending) return;
    if (_joinErrShown) return;
    _resumeJoinPending = false;
    _joinErrShown = true;
    _client.joinError = null;
    unawaited(_clearSavedRoom());
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() {
        _exploring = true;
        _lastRoom = null;
      });
      _joinErrShown = false;
      unawaited(showRefNotice(context, err));
    });
  }

  bool _joinErrShown = false;

  void _checkKickedOrBanned() {
    final kicked = _client.kickedReason;
    final banned = _client.bannedReason;
    if (kicked == null && banned == null) return;
    if (_kickShown) return;
    _kickShown = true;
    _resumeJoinPending = false;
    _client.clearKickBan();
    unawaited(_clearSavedRoom());
    // الصفحة اللي وره النافذة هي قائمة غرف نفس الدولة من هسه (مو قائمة
    // الدول) — حتى ما تطلع الدول لحظة وبعدها الغرف.
    final kickedCountry = _client.roomCountry;
    setState(() {
      _exploring = true;
      _lastRoom = {
        ...?_lastRoom,
        if (kickedCountry.isNotEmpty) 'country': kickedCountry,
        'returnToCountry': kickedCountry.isNotEmpty,
      };
    });
    // مثل المرجع: النافذة تطلع فوك الغرفة («تم فصل اتصالك بالغرفة عن طريق
    // X» / «تم حظرك…») وبعد «موافق» نرجع لقائمة الغرف.
    Future<void>.delayed(const Duration(milliseconds: 120), () async {
      if (!mounted) return;
      await showRefNotice(context, banned ?? kicked!);
      if (!mounted) return;
      // قائمة غرف نفس الدولة صارت وره النافذة من أول لحظة (فوك).
      _kickShown = false;
    });
  }

  bool _kickShown = false;
  String? _lastNotice;

  // ignore: unused_element — retained for future owner-authentication UI.
  Future<void> _claimAppOwner() async {
    if (!_client.joined) {
      _toast('ادخل غرفة أول، بعدين اضغط مطوّل على الشعار');
      return;
    }
    if (_client.isAppOwner) {
      _toast('أنت أصلاً صاحب البرنامج على هذا الجهاز');
      return;
    }
    var typed = '';
    var typedUser = 'owner';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: activeRoomTheme.isRoomActive
            ? activeRoomTheme.roomMenuSurfaceColor
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Text('👑', style: TextStyle(fontSize: 20)),
            SizedBox(width: 8),
            Text('صاحب البرنامج', style: TextStyle(fontSize: 17, color: kText)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اكتب اسم المستخدم والرمز المعتمدين لصاحب البرنامج.',
              style: TextStyle(fontSize: 12.5, height: 1.7, color: kTextDim),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: 'owner',
              style: const TextStyle(fontSize: 15),
              onChanged: (v) => typedUser = v,
              decoration: InputDecoration(
                hintText: 'اسم المستخدم',
                filled: true,
                fillColor: kCardSoft,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              autofocus: true,
              obscureText: true,
              style: const TextStyle(fontSize: 15),
              onChanged: (v) => typed = v,
              onFieldSubmitted: (_) => Navigator.of(context).pop(true),
              decoration: InputDecoration(
                hintText: 'الرمز السري',
                filled: true,
                fillColor: kCardSoft,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء', style: TextStyle(color: kTextDim)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('ثبّت'),
          ),
        ],
      ),
    );
    final code = typed.trim();
    if (ok != true || code.isEmpty || typedUser.trim().isEmpty) return;
    _client.claimAppOwner(typedUser.trim(), code);
    _toast('نرسلنا الطلب — انتظر شوي');
  }

  void _checkModerationNotice() {
    final notice = _client.moderationNotice;
    if (notice == null) return;
    final asDialog = _client.moderationNoticeAsDialog;
    // نافذة (مثل «تم الغاء ايقافك») تطلع كل مرة حتى لو نفس النص.
    if (!asDialog && notice == _lastNotice) return;
    _lastNotice = notice;
    _client.moderationNoticeAsDialog = false;
    _client.clearModerationNotice();
    if (asDialog) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final navigator = Navigator.of(context, rootNavigator: true);
        unawaited(showRefNotice(navigator.context, notice));
      });
      return;
    }
    _toast(notice);
  }

  void _syncKeepAlive() {
    final keepRoomSession = _client.wantsRoomSession;
    if (keepRoomSession != _wasKeepingRoom) {
      _wasKeepingRoom = keepRoomSession;
      if (keepRoomSession) {
        _lastNotifyKey = '';
        RoohKeepAlive.start(
          '🔊 ${_micInfoDisplay().title}',
          title: _client.roomName,
        );
      } else {
        RoohKeepAlive.stop();
      }
    }
    if (!keepRoomSession) return;
    final mic = _client.micOn && _client.microphoneReady;
    if (mic != _wasMic) {
      _wasMic = mic;
      unawaited(_saveMicOn(mic));
    }
    // الإشعار مثل المرجع: اسم الغرفة عنوان، وتحته 🔊 مين على المايك.
    final notifyTitle = _client.roomName;
    final notifyText = '🔊 ${_micInfoDisplay().title}';
    final key = '$notifyTitle|$notifyText|$mic';
    if (key != _lastNotifyKey) {
      _lastNotifyKey = key;
      RoohKeepAlive.update(notifyText, onMic: mic, title: notifyTitle);
    }
  }

  String _lastNotifyKey = '';

  Future<void> _maybeAutoTest() async {
    if (!kAutoTestNow || _autoRan) return;
    if (_client.status != LinkStatus.online) return;
    _autoRan = true;
    await Future<void>.delayed(const Duration(seconds: 2));
    String autoName = 'جهاز الاختبار';
    if (!kIsWeb) {
      try {
        autoName = Platform.environment['ROOH_NAME'] ?? autoName;
      } catch (_) {}
    }
    _nameController.text = autoName;
    _join();
    await Future<void>.delayed(const Duration(seconds: 4));
    final toggleMode = !kIsWeb && Platform.environment['ROOH_MIC_TEST'] == '1';
    if (!toggleMode) {
      await _toggleMic();
      return;
    }
    await _toggleMic();
    await Future<void>.delayed(const Duration(seconds: 7));
    await _toggleMic();
    await Future<void>.delayed(const Duration(seconds: 5));
    await _toggleMic();
  }

  Future<void> _toggleMic() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.toggleMic().timeout(const Duration(seconds: 40));
    } catch (e) {
      _client.noteExternalError('تعذّر تشغيل المايك — جرّب مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _sendChat() {
    final text = _chatInput.text.trim();
    if (text.isEmpty) return;
    // الحاسبة: تبويب خاص مختار → الكتابة تروح للخاص (الصورة 31).
    if (roohDesktop && DesktopDmTabs.i.selected.isNotEmpty) {
      final target = desktopDmTargets[DesktopDmTabs.i.selected];
      if (target != null && target.send(text)) _chatInput.clear();
      return;
    }
    final mentionIds = _chatMentionDeviceIds.where((deviceId) {
      final member = _client.members.where((item) => item.deviceId == deviceId);
      return member.isNotEmpty && text.contains('@${member.first.name}');
    }).toList();
    roohClient?.sendChat(text, mentions: mentionIds);
    _chatMentionDeviceIds.clear();
    _chatInput.clear();
  }

  void _prepareJoinWelcome(String name) {
    if (_client.stoppedChat || !_client.joined) return;
    final draft = [
      if (_chatInput.text.trim().isNotEmpty) _chatInput.text.trimRight(),
      joinWelcomeText,
      name,
    ].join(' ');
    _chatInput.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    if (_emojiOpen) _switchEmojiToKeyboard();
    _chatFocus.requestFocus();
  }

  void _mentionMember(Member member) {
    final deviceId = member.deviceId.trim();
    if (deviceId.isEmpty) return;
    final token = '@${member.name}';
    final current = _chatInput.text;
    final base = current.trimRight();
    final separator = base.isEmpty ? '' : ' ';
    final next = base.contains(token) ? '$base ' : '$base$separator$token ';
    _chatMentionDeviceIds.add(deviceId);
    _chatInput.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    roohMembersOpen.value = false;
    if (mounted) setState(() {});
    FocusScope.of(context).requestFocus(_chatFocus);
  }

  /// الصور والكاميرا-لقطة للاسم المسجل (صاحب ملف) فقط — حتى الماستر بدون
  /// اسم مسجل تطلعله «متاح للأسماء المسجلة فقط»، مثل ما السيرفر يفرضها.
  bool get _canSendRoomMedia =>
      _client.joined &&
      _client.members.any(
        (member) =>
            member.registered &&
            (member.id == _client.selfId ||
                member.deviceId == _client.selfDeviceId),
      );

  Future<void> _pickRoomImage({
    ImageSource source = ImageSource.gallery,
    bool ephemeral = false,
  }) async {
    if (!_canSendRoomMedia) {
      await showRefNotice(context, 'متاح للأسماء المسجلة فقط');
      return;
    }
    // الصورة المؤقتة: أول شي المدة، وبعدين الصورة.
    var ephemeralSeconds = 0;
    if (ephemeral) {
      final seconds = await pickEphemeralSeconds(context);
      if (seconds == null || !mounted) return;
      ephemeralSeconds = seconds;
    }
    if (!mounted) return;
    try {
      // «التقاط صورة» بالحاسبة: نافذة الكامرة مالتنا (ويندوز ما يدعم كامرة
      // ImagePicker).
      final picked = await pickChatImage(context, source: source);
      if (picked == null) return;
      final bytes = picked.bytes;
      if (bytes.isEmpty || bytes.length > 400 * 1024) {
        _toast('الصورة كبيرة؛ اختار صورة متوسطة أقل من 400KB');
        return;
      }
      final mime = picked.mime;
      // الصورة تنرفع بطلب لحاله وبهدوء (الصوت ما يوكف) — تاخذ ثانية–ثنتين.
      if (_client.canUploadSeparately) _toast('جاري إرسال الصورة…');
      final sent = await _client.sendImageChat(
        media: base64Encode(bytes),
        mime: mime,
        ephemeralSeconds: ephemeralSeconds,
      );
      if (!sent && mounted) {
        _toast(_client.moderationNotice ?? 'تعذر إرسال الصورة');
      }
    } catch (_) {
      _toast('تعذر اختيار أو إرسال الصورة');
    }
  }

  void _showComposerActions(String action) {
    switch (action) {
      case 'console':
        FocusManager.instance.primaryFocus?.unfocus();
        unawaited(
          Navigator.of(context).push(
            roohPageRoute<void>(
              desktopSize: const Size(980, 640),
              builder: (_) => const ControlConsoleScreen(),
            ),
          ),
        );
        return;
      case 'camera':
        unawaited(_toggleCamera());
        return;
      case 'snapshot':
        unawaited(_pickRoomImage(source: ImageSource.camera));
        return;
      case 'image':
        unawaited(_pickRoomImage());
        return;
      case 'ephemeral':
        unawaited(_pickRoomImage(ephemeral: true));
        return;
      case 'phone-audio':
        unawaited(_togglePhoneAudioSharing());
        return;
    }
  }

  Future<void> _togglePhoneAudioSharing() async {
    if (_client.usesWindowsDirectAudio) return;
    if (!_client.micOn || !_client.microphoneReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('شغّل المايك أولاً حتى تشارك صوت الجهاز')),
      );
      return;
    }
    final wasSharing = _client.phoneAudioSharing;
    final started = await _client.togglePhoneAudioSharing();
    if (!mounted) return;
    final message = (kIsWeb || !Platform.isAndroid)
        ? (wasSharing
              ? 'تم إيقاف مشاركة صوت الجهاز'
              : started
              ? 'تم بدء مشاركة صوت الجهاز'
              : (_client.phoneAudioError ??
                    'تعذّرت المشاركة؛ اختار تبويب أو شاشة وفعّل «مشاركة الصوت»'))
        : wasSharing
        ? 'تم إيقاف مشاركة صوت الهاتف'
        : started
        ? 'تم بدء مشاركة صوت الهاتف. بعض التطبيقات قد تمنع التقاط صوتها.'
        : (_client.phoneAudioError ?? 'تعذّرت المشاركة؛ تحتاج Android 10 أو أحدث وموافقة النظام.');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _insertEmoji(String emoji) {
    final value = _chatInput.value;
    final text = value.text;
    final selection = value.selection;
    var start = selection.isValid ? selection.start : text.length;
    var end = selection.isValid ? selection.end : text.length;
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    start = _safeTextOffset(text, start);
    end = _safeTextOffset(text, end);
    // السمايل ينحط وين ما المؤشر (يمين أو يسار الكلام) بلا ما يقطع
    // سمايل ثاني من النص — كان القطع يخلي الرسالة تطلع «?» أو ما تطلع.
    final next = text.replaceRange(start, end, emoji);
    // بلا setState: المربع يتحدث من الـcontroller، والغرفة ما تنبني من
    // جديد مع كل سمايل.
    _chatInput.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
      composing: TextRange.empty,
    );
  }

  /// يتأكد إن الموضع مو بنص حرف إيموجي (زوج UTF-16).
  static int _safeTextOffset(String text, int offset) {
    if (offset <= 0) return 0;
    if (offset >= text.length) return text.length;
    final unit = text.codeUnitAt(offset);
    final before = text.codeUnitAt(offset - 1);
    final splitsPair = unit >= 0xDC00 && unit <= 0xDFFF &&
        before >= 0xD800 && before <= 0xDBFF;
    return splitsPair ? offset + 1 : offset;
  }

  // «السمايلات غير مفعلة» من لوحة التحكم: زر السمايلات يبقى شغال (مو
  // رمادي) — بس بالعام السمايل يطلع اختصاره (مثل «:10.») بدل الصورة.
  void _toggleEmojiKeyboard() {
    if (roohDesktop) {
      // الحاسبة: لوحة السمايلات نافذة صغيرة فوك الكتابة، والكتابة تبقى.
      setState(() => _emojiOpen = !_emojiOpen);
      _chatFocus.requestFocus();
      return;
    }
    if (_emojiOpen) {
      _backToKeyboard();
      return;
    }
    _finishEmojiRetire();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _emojiOpen = true);
  }

  /// زر الكيبورد (مكان السمايل وهي مفتوحة) يرجع الكيبورد بنفس المكان.
  void _backToKeyboard() {
    _switchEmojiToKeyboard();
    _chatFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (roohDesktop) _syncDesktopWindowForRoom(_client.joined);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // نافذة «...» مفتوحة: الرجوع يسكّرها بس.
        if (dismissRefKeepFocusPopup()) return;
        final nav = Navigator.of(context);
        if (nav.canPop()) {
          nav.pop();
          return;
        }
        if (_emojiOpen) {
          setState(() => _emojiOpen = false);
          return;
        }
        if (roohMembersOpen.value) {
          roohMembersOpen.value = false;
          return;
        }
        if (_client.joined) {
          unawaited(_confirmLeaveRoom());
          return;
        }
        if (_exploring && roohExploreStep.value == 1) {
          roohExploreStep.value = 0;
          return;
        }
        if (await _confirmExit()) {
          // خروج صريح: نطلع من الغرفة فوراً (بلا مهلة الـ30 ثانية).
          if (_client.joined) _client.leave();
          await _clearSavedRoom(clearProfile: true);
          await RoohKeepAlive.stop();
          await SystemNavigator.pop();
          // المحرّك صار يعيش وية العملية، فالخروج من البرنامج لازم يسدها
          // فعلاً — حتى ما يبقى متصل بالخلفية.
          if (!kIsWeb && Platform.isAndroid) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
            exit(0);
          }
        }
      },
      child: Scaffold(
        backgroundColor: _client.joined ? activeRoomTheme.pageColor : kBg,
        // داخل الغرفة الصفحة ما تتصغر وية الكيبورد: RoomEmojiSlot ياخذ مكان
        // الكيبورد/السمايلات بنفسه، فالتبديل بينهم فوري وما يتحرك شي.
        resizeToAvoidBottomInset: !_client.joined,
        body: _client.joined
            ? Stack(
                children: [
                  Positioned.fill(child: _room()),
                  if (!roohDesktop && _royalEntryName != null)
                    Positioned(
                      top: 42, left: 10, right: 10,
                      child: IgnorePointer(
                        child: SafeArea(
                          bottom: false,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 660),
                              child: _RoyalEntryBanner(
                                key: ValueKey(_seenRoyalEntry),
                                name: _royalEntryName!,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              )
            : _desktopExploreChrome(SafeArea(
                bottom: false,
                child: _exploring
                    ? ExploreFlow(
                        client: _client,
                        playerName: _nameController.text.trim(),
                        avatar: _avatar,
                        lastRoom: _lastRoom,
                        onEntered: () {
                          if (!mounted) return;
                          // الايقونة اللي ثبتها السيرفر (المختارة بمربع
                          // الدخول، أو ايقونة الملف المحفوظة) تصير ايقونة
                          // الجهاز — فمربع الدخول الجاي يعرض نفسها.
                          final serverAvatar = _client.selfAvatar.trim();
                          if (serverAvatar.isNotEmpty &&
                              serverAvatar != _avatar) {
                            unawaited(_saveAvatar(serverAvatar));
                          }
                          setState(() {
                            _exploring = false;
                            if (serverAvatar.isNotEmpty) {
                              _avatar = serverAvatar;
                            }
                            _lastRoom = {
                              'id': _client.roomId,
                              'name': _client.roomName,
                              'country': _client.roomCountry,
                            };
                          });
                          unawaited(_saveRoom());
                          unawaited(_saveInRoom(true));
                        },
                        onExit: () {
                          if (mounted) setState(() {});
                        },
                        onOpenConsole: () => _showComposerActions('console'),
                      )
                    : _joinCard(),
              )),
      ),
    );
  }

  /* ═══ نافذة الحاسبة (مثل الصور 3 و8 و13) ═══
   * برّا الغرف: إطار وردي وفوك الشعار والاسم وأزرار النافذة بالأبيض.
   * دخول الغرفة يكبّر النافذة (مثل صور الغرفة)، والطلعة ترجّعها. */
  bool? _desktopWindowJoined;
  bool _desktopAutoMaximized = false;

  void _syncDesktopWindowForRoom(bool joined) {
    if (_desktopWindowJoined == joined) return;
    final first = _desktopWindowJoined == null;
    _desktopWindowJoined = joined;
    if (first && !joined) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (joined) {
        if (!roohWindowMaximized.value) {
          _desktopAutoMaximized = true;
          unawaited(RoohWindow.maximize());
        }
      } else if (_desktopAutoMaximized) {
        _desktopAutoMaximized = false;
        unawaited(RoohWindow.restore());
      }
    });
  }

  Widget _desktopExploreChrome(Widget child) {
    if (!roohDesktop || !roohCustomFrame) return child;
    // مقاسات الصورة: حافة غامقة 1، وردي 6، حافة غامقة 1 (8 بالمجموع)، وفوك
    // شريط العنوان الوردي 28.
    const edge = Color(0xFF9ABABD);
    return ValueListenableBuilder<bool>(
      valueListenable: roohWindowMaximized,
      builder: (context, maximized, inner) => Container(
        decoration: BoxDecoration(
          color: _kDesktopShell,
          border: maximized ? null : Border.all(color: edge),
        ),
        child: Column(
          children: [
            _desktopExploreCaption(),
            Expanded(
              child: Padding(
                padding: maximized
                    ? EdgeInsets.zero
                    : const EdgeInsets.fromLTRB(2, 0, 2, 2),
                child: DecoratedBox(
                  decoration: maximized
                      ? const BoxDecoration()
                      : const BoxDecoration(
                          border: Border(
                            left: BorderSide(color: edge),
                            right: BorderSide(color: edge),
                            bottom: BorderSide(color: edge),
                          ),
                        ),
                  child: inner,
                ),
              ),
            ),
          ],
        ),
      ),
      child: child,
    );
  }

  Widget _desktopExploreCaption() {
    return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 40,
            color: _kDesktopShell,
            child: Row(
              textDirection: TextDirection.ltr,
              children: [
                Expanded(
                  child: DesktopCaption(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Row(
                        textDirection: TextDirection.ltr,
                        children: [
                          Image.asset(
                            'assets/gm3tna_logo.png',
                            width: 29,
                            height: 29,
                            filterQuality: FilterQuality.high,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            gm3tnaHomeTitle,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _kDesktopGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const DesktopWindowButtons(color: Colors.white, height: 28),
              ],
            ),
          ),
        ],
    );
  }

  Widget _joinCard() {
    final ready = _client.status == LinkStatus.online;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Gm3tnaLogo(size: 124, animated: true),
              const SizedBox(height: 16),
              const Text(
                gm3tnaHomeTitle,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: kText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                ready ? 'ادخل الغرفة وابدأ السوالف' : 'لا يتوفر اتصال بالخادم',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ready ? kTextDim : const Color(0xFFEF4444),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() => _avatarOpen = !_avatarOpen);
                          },
                          child: Container(
                            width: 50,
                            height: 50,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: kPink,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              _avatar,
                              style: const TextStyle(fontSize: 24),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _nameController,
                            focusNode: _nameFocus,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _join(),
                            style: const TextStyle(fontSize: 15),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'اكتب اسمك…',
                              filled: true,
                              fillColor: kCardSoft,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(30),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(30),
                                borderSide: const BorderSide(color: kBorder),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(30),
                                borderSide: BorderSide(
                                  color: kPink,
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: _avatarOpen
                          ? Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: _AvatarPicker(
                                selected: _avatar,
                                onPick: (value) {
                                  setState(() {
                                    _avatar = value;
                                    _avatarOpen = false;
                                  });
                                  _saveAvatar(value);
                                  _nameFocus.requestFocus();
                                },
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (!_client.micGranted && _client.permissionsAsked)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.mic_off_rounded,
                            size: 18,
                            color: Color(0xFFEF4444),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'إذن المايك غير مفعّل',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.6,
                                color: Color(0xFFB91C1C),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _openSettings,
                          icon: const Icon(Icons.settings_rounded, size: 16),
                          label: const Text('فتح إعدادات التطبيق'),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: ready ? _join : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: activeRoomTheme.lightActionSurfaceColor,
                    disabledBackgroundColor:
                        activeRoomTheme.lightActionSurfaceColor,
                    foregroundColor: activeRoomTheme.actionTextColor,
                    disabledForegroundColor: activeRoomTheme.actionTextColor
                        .withValues(alpha: 0.45),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.login_rounded, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'دخول الغرفة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!ready) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _reconnect,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('إعادة الاتصال'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadSavedProfile() async {
    await _client.loadSavedAccount();
    try {
      final prefs = await SharedPreferences.getInstance();
      final avatar = prefs.getString('rooh.avatar');
      final name = prefs.getString('rooh.name');
      final textColor = prefs.getInt('rooh.profile.textColor') ?? 0xFF111827;
      final textSize =
          prefs.getDouble('rooh.chat.textSize') ??
          (roohDesktop ? kDesktopChatBaseTextSize : 18);
      _client.updatePublicProfile(
        textColor: textColor,
        textSize: textSize,
        textBold: prefs.getBool('ui.boldText') ?? false,
        textItalic: prefs.getBool('ui.italicText') ?? false,
      );
      roohChatBold.value = prefs.getBool('ui.boldText') ?? false;
      if (!mounted) return;
      setState(() {
        _chatTextSize = textSize.clamp(12.0, roomChatMaxTextSize).toDouble();
        if (avatar != null && avatar.isNotEmpty) _avatar = avatar;
        if (name != null && name.isNotEmpty) _nameController.text = name;
      });
    } catch (_) {}
  }

  Future<void> _changeIconFromMembers() async {
    final picked = await showRoohAvatarPicker(context, _avatar);
    if (picked == null || !mounted) return;
    _client.changeAvatar(picked);
    await _saveAvatar(picked);
    if (mounted) setState(() => _avatar = picked);
  }

  Future<void> _saveAvatar(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('rooh.avatar', value);
  }

  Future<void> _saveName(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('rooh.name', value);
  }

  Timer? _callWatch;
  bool _onPhoneCall = false;
  String _statusBeforeCall = '';
  bool _statusChangedForCall = false;

  Future<void> _syncPhoneCallStatus() async {
    if (!_client.joined) {
      _statusChangedForCall = false;
      _onPhoneCall = false;
      return;
    }
    final active = await RoohKeepAlive.phoneCallActive();
    if (!mounted || active == _onPhoneCall) return;
    _onPhoneCall = active;
    // خيارات «اعدادات الواجهة ← عام» صارت تشتغل فعلاً:
    //  • تحويل الحالة لهاتف أثناء المكالمات
    //  • عند وجود مكالمة هاتفية اسحب (المايك) مني
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final changeStatus = prefs.getBool('ui.callState') ?? true;
    final pullMic = prefs.getBool('ui.pullAway') ?? true;
    if (active) {
      _statusBeforeCall = _client.profileStatus;
      _statusChangedForCall = changeStatus;
      if (changeStatus) _client.updatePublicProfile(status: 'اتصال');
      if (pullMic && _client.micOn) unawaited(_toggleMic());
    } else if (_statusChangedForCall) {
      _statusChangedForCall = false;
      _client.updatePublicProfile(status: _statusBeforeCall);
    }
    setState(() {});
  }

  void _setProfileStatus(String status) {
    _client.updatePublicProfile(status: status);
    if (mounted) setState(() {});
  }

  Future<void> _reportCurrentRoom() async {
    // مثل المرجع: «تبليغ — هل تريد التبليغ عن هذه الغرفة ؟» (نعم / لا / الغاء)
    // وبعدها توست «تم التبليغ».
    final confirmed = await showRefReportDialog(
      context,
      'هل تريد التبليغ عن هذه الغرفة ؟',
    );
    if (!confirmed || !mounted) return;
    _client.reportRoom('');
    _toast('تم التبليغ');
  }

  /// «الصور» بنافذة «أنا»: ألبوم ملفي (اضافة وحذف).
  Future<void> _openOwnProfilePhotos() async {
    Member? me;
    for (final member in _client.members) {
      if (member.id == _client.selfId ||
          member.deviceId == _client.selfDeviceId) {
        me = member;
        break;
      }
    }
    if (me == null || !me.registered) {
      _toast('الصور متاحة للاسم المسجل فقط');
      return;
    }
    await showOwnRegisteredProfilePhotos(context, me, _client);
  }

  /// «صلاحياتي» بنافذة «أنا» (Capture20/21): رتبتي وكل صلاحية عندي أو لا.
  Future<void> _showMyPermissions() async {
    const labels = <(String, String)>[
      ('ban', 'حظر جهاز'),
      ('stop', 'ايقاف'),
      ('kick', 'طرد'),
      ('mic', 'دور المايك'),
      ('clear', 'مسح النص للجميع'),
      ('public', 'رسالة عامة'),
      ('unban', 'الغاء الحظر'),
      ('logs', 'السجل'),
      ('accounts', 'ادارة الحسابات'),
      ('settings', 'اعدادات الغرفة'),
      ('reports', 'تقارير المشرفين'),
    ];
    final rank = rankNameFor(_client.myRank, support: _client.isSupport);
    final lines = <String>[
      'الرتبة : $rank',
      for (final (key, label) in labels)
        '${_client.roomPermission(key, legacyFallback: _client.canModerate) ? '✔' : '✘'}  $label',
    ];
    await showRefNotice(context, lines.join('\n'), bold: false);
  }

  Future<void> _showRegisteredProfileEditor({int initialTab = 0}) async {
    // الحاسبة (v6.59.65): «من قائمة الأعضاء ← تعديل الملف الشخصي يطببني على
    // مال التلفون» — يفتح نافذة «أنا» على تبويب «تعديل الملف». صفحة الصور
    // (initialTab 1) هي نافذة الحاسبة الخاصة.
    if (roohDesktop && initialTab == 0) {
      await _openUiSettings(initialTab: 1);
      return;
    }
    Member? currentMember;
    for (final member in _client.members) {
      if (member.id == _client.selfId ||
          member.deviceId == _client.selfDeviceId) {
        currentMember = member;
        break;
      }
    }
    if (currentMember == null || !currentMember.registered) {
      _toast('تعديل الملف متاح للاسم المسجل فقط');
      return;
    }
    final member = currentMember;
    var avatar = kAvatarChoices.contains(member.avatar)
        ? member.avatar
        : kAvatarChoices.contains(_avatar)
        ? _avatar
        : kAvatarChoices.first;
    final result = await Navigator.of(context)
        .push<_RegisteredProfileEditResult>(
          roohPageRoute<_RegisteredProfileEditResult>(
            builder: (_) => _RegisteredProfileEditorPage(
              member: member,
              initialAvatar: avatar,
              initialTab: initialTab,
              profileImageUrl: registeredProfileImageUrl(
                member.registeredProfileImage,
                _client.httpBase,
              ),
            ),
          ),
        );
    if (result == null) return;
    _client.updateRegisteredProfile(
      avatar: result.avatar,
      background: hasRoyalCard(member.registeredProfileType)
          ? result.background
          : null,
      profileImageBytes: result.profileImageBytes,
      removeProfileImage: result.removeProfileImage,
      city: result.city,
      work: result.work,
      realName: result.realName,
      gender: result.gender,
      birthday: result.birthday,
      country: result.country,
      bio: result.bio,
      statusColor: result.statusColor,
      statusText: result.statusText,
      socialStatus: result.socialStatus,
      social: result.social,
      bgStrength: result.bgStrength,
    );
    final newBanner = result.bannerBytes;
    if (newBanner != null) {
      // خلفية الاسم الجديدة تنرفع بس هسه (بعد «حفظ»)، بعد تحديث الملف.
      unawaited(_client.profileMedia(member.id, 'banner', bytes: newBanner).then((res) {
        if (res['ok'] != true) {
          _toast(res['message']?.toString() ?? 'تعذر رفع خلفية الاسم');
        }
      }));
    }
    avatar = result.avatar;
    await _saveAvatar(avatar);
    if (mounted) setState(() => _avatar = avatar);
    _toast('تم إرسال تحديث الملف الشخصي');
  }

  Future<void> _showProfileSettings() async {
    // الحاسبة: «نمط الخط ولونه» يفتح نافذة «أنا» — بيها اللون والعريض
    // والمائل وتكبير/تصغير الخط (مكان واحد مثل Lgana).
    if (roohDesktop) {
      await _openUiSettings();
      return;
    }
    var size = _chatTextSize;
    var color = _client.profileTextColor;
    const colors = <int>[
      0xFF111827,
      0xFF2563EB,
      0xFFDC2626,
      0xFF059669,
      0xFF9333EA,
      0xFFEA580C,
      0xFF0891B2,
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('تنسيق نص الدردشة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('لون نص الرسالة — يشوفه الكل'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: colors
                    .map(
                      (c) => InkWell(
                        onTap: () => setS(() => color = c),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: color == c ? Colors.black : Colors.white,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Text('حجم الخط عندك: ${size.round()}'),
              Slider(
                value: size,
                min: 12,
                max: 22,
                divisions: 10,
                onChanged: (v) => setS(() => size = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    _client.updatePublicProfile(textColor: color, textSize: size);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('rooh.profile.textColor', color);
    await prefs.setDouble('rooh.chat.textSize', size);
    if (mounted) setState(() => _chatTextSize = size);
  }

  /// قائمة الثلاث شخطات مثل المرجع: داكنة، عرضها حسب أطول عنصر، تطلع تحت
  /// الشريط يمين وتتلاشى بس.
  Future<void> _openRoomMenu(bool canManage) async {
    final registeredSelf = _client.members.any(
      (member) =>
          member.registered &&
          (member.id == _client.selfId ||
              member.deviceId == _client.selfDeviceId),
    );
    final entries = <RefMenuEntry<String>>[
      const RefMenuEntry('status', 'الحالة'),
      const RefMenuEntry('settings', 'الاعدادات'),
      if (registeredSelf)
        const RefMenuEntry('edit_profile', 'تعديل الملف الشخصي'),
      RefMenuEntry(
        'favorite',
        _client.favoriteRooms.contains(_client.roomId)
            ? 'إزالة من المفضلة'
            : 'اضف للمفضلة',
      ),
      if (_client.micOn) const RefMenuEntry('music', 'مكتبة الأصوات'),
      const RefMenuEntry('clear', 'مسح النص'),
      if (_client.canModerate &&
          _client.roomPermission('clear', legacyFallback: true))
        const RefMenuEntry('clear_all', 'مسح النص للجميع'),
      if (canManage) const RefMenuEntry('room_settings', 'ادارة الغرفة'),
      // v6.59.71: «داخل باسم مسجل يظهر تغيير كلمة المرور — بس إذا داخل
      // بصلاحية (رتبة)».
      if (_client.accountUser != null && _client.myRank > 0)
        const RefMenuEntry('password', 'تغيير كلمة المرور'),
      const RefMenuEntry('report', 'تبليغ'),
      const RefMenuEntry('leave', 'خروج'),
    ];
    final value = await showRefMenu<String>(
      context,
      entries: entries,
      anchorRect: _roomHeaderKey.currentContext == null
          ? null
          : refGlobalRectOf(_roomHeaderKey.currentContext!),
      align: RefMenuAlign.end,
      // بالمرجع حافة القائمة الفوكانية داخلة ~6 على الشريط.
      topOverlap: 6,
    );
    if (value == null || !mounted) return;
    switch (value) {
      case 'status':
        unawaited(_showStatusSettings());
        break;
      case 'edit_profile':
        unawaited(_showRegisteredProfileEditor());
        break;
      case 'style':
        unawaited(_showProfileSettings());
        break;
      case 'settings':
        unawaited(_openUiSettings());
        break;
      case 'clear':
        _client.clearRoomChat();
        break;
      case 'report':
        unawaited(_reportCurrentRoom());
        break;
      case 'music':
        unawaited(
          Navigator.of(context).push(
            roohPageRoute<void>(
              builder: (_) =>
                  MusicScreen(client: _client),
            ),
          ),
        );
        break;
      case 'favorite':
        unawaited(_toggleCurrentRoomFavorite());
        break;
      case 'room_settings':
        showRoomSettings(context);
        break;
      case 'clear_all':
        _client.clearRoomChatForAll();
        break;
      case 'password':
        unawaited(
          Navigator.of(context).push(
            roohPageRoute<void>(
              builder: (_) =>
                  ChangePasswordScreen(client: _client),
            ),
          ),
        );
        break;
      case 'leave':
        unawaited(_leaveRoomToExplore());
        break;
    }
  }

  // ✅ قائمة الحالة الداكنة المطابقة للصورة رقم 4 — نفس قوائم المرجع (تتلاشى).
  Future<void> _showStatusSettings() async {
    final selected = await showRefMenu<String>(
      context,
      entries: [
        for (final option in kMemberStatusOptions)
          RefMenuEntry(
            option.value,
            option.label,
            icon: option.icon != null
                ? Image.asset(
                    'assets/reference_icons/${option.icon}.png',
                    width: 32,
                    height: 32,
                  )
                : const SizedBox(width: 32, height: 32),
          ),
      ],
      anchorRect: _roomHeaderKey.currentContext == null
          ? null
          : refGlobalRectOf(_roomHeaderKey.currentContext!),
      align: RefMenuAlign.end,
      topOverlap: 6,
    );
    if (selected != null) _setProfileStatus(selected);
  }

  Future<void> _leaveRoomToExplore() async {
    final ok = await showRefConfirm(context, 'هل تريد مغادرة الغرفة ؟');
    if (!ok || !mounted) return;
    // نرجع للغرف فوراً، والحفظ وإيقاف الخدمة بالخلفية (قبل جان ينتظرهن
    // والمايك شغال — فالصفحة تعلك لحظة).
    _statusChangedForCall = false;
    _onPhoneCall = false;
    final roomsReturn = _roomsListReturn();
    _client.leave();
    setState(() {
      _exploring = true;
      _lastRoom = roomsReturn;
    });
    unawaited(_clearSavedRoom(clearProfile: false));
    unawaited(RoohKeepAlive.stop());
  }

  Future<void> _saveInRoom(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('rooh.inRoom', value);
    } catch (_) {}
  }

  Future<void> _clearSavedRoom({bool clearProfile = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('rooh.inRoom', false);
      await prefs.setBool('rooh.micOn', false);
      await prefs.remove('rooh.roomId');
      await prefs.remove('rooh.roomName');
      await prefs.remove('rooh.roomCountry');
      await prefs.remove('rooh.roomCountryName');
      await prefs.remove('rooh.roomFlag');
      if (clearProfile) {
        await prefs.remove('rooh.name');
        await prefs.remove('rooh.avatar');
      }
    } catch (_) {}
  }

  Future<void> _saveMicOn(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('rooh.micOn', value);
    } catch (_) {}
  }

  Future<void> _saveRoom() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('rooh.roomId', _client.roomId);
      // الاسم والأيقونة اللي دخلت بيهن — حتى نرجع لنفس الغرفة إذا انقتل
      // التطبيق والإشعار بعده موجود.
      await prefs.setString('rooh.joinName', _client.name);
      await prefs.setString('rooh.joinAvatar', _client.selfAvatar);
      await prefs.setString('rooh.roomName', _client.roomName);
      await prefs.setString('rooh.roomCountry', _client.roomCountry);
      final match = _client.countries.firstWhere(
        (c) => c['code'] == _client.roomCountry,
        orElse: () => const <String, dynamic>{},
      );
      await prefs.setString(
        'rooh.roomCountryName',
        (match['name'] ?? '').toString(),
      );
      await prefs.setString(
        'rooh.roomFlag',
        (match['flag'] ?? '🌍').toString(),
      );
    } catch (_) {}
  }

  void _join() {
    final name = _nameController.text.trim();
    if (name.runes.length > 30) {
      unawaited(showRefNotice(context,'اسم المستخدم طويل جدا\nمسموح فقط 30 حرف'));
      return;
    }
    if (name.length < 2) {
      _toast('اكتب اسمك أول — حرفين على الأقل');
      return;
    }
    unawaited(_saveName(name));
    setState(() => _exploring = true);
  }

  Future<void> _toggleCurrentRoomFavorite() async {
    final roomId = _client.roomId;
    if (roomId.isEmpty) return;
    final snapshot = <String, dynamic>{};
    for (final room in _client.rooms) {
      if ((room['id'] ?? '').toString() == roomId) {
        snapshot.addAll(room);
        break;
      }
    }
    Map<String, dynamic>? country;
    for (final item in _client.countries) {
      if ((item['code'] ?? '').toString() == _client.roomCountry) {
        country = item;
        break;
      }
    }
    String ownerName = '';
    for (final member in _client.members) {
      if (member.role == 6) {
        ownerName = member.name;
        break;
      }
    }
    snapshot.addAll({
      'id': roomId,
      'name': _client.roomName,
      'country': _client.roomCountry,
      'countryName': (country?['name'] ?? _client.roomCountry).toString(),
      'flag': (country?['flag'] ?? '🌍').toString(),
      'ownerName': ownerName,
      'count': _client.members.length,
    });
    await toggleFavoriteRoom(_client, snapshot);
    _toast(_client.isFavorite(roomId) ? 'انضافت للمفضلة' : 'انشالت من المفضلة');
  }

  /// توست مثل المرجع (حبة رمادية غامقة فوك شريط الكتابة).
  void _toast(String text) {
    if (!mounted) return;
    showRefToast(context, text);
  }

  Future<void> _reconnect() async {
    _client.reconnectNow();
    _toast('جاري إعادة الاتصال…');
  }

  void _startMembersDrawerDrag(
    DragStartDetails details,
    double drawerWidth, {
    required bool opening,
  }) {
    _membersDrawerDragging = true;
    _membersDrawerDragStartX = details.globalPosition.dx;
    _membersDrawerDragStartLeft = opening ? -drawerWidth : 0;
    _membersDrawerDragLeft.value = _membersDrawerDragStartLeft;
  }

  void _updateMembersDrawerDrag(DragUpdateDetails details, double drawerWidth) {
    if (!_membersDrawerDragging) return;
    final left = memberDrawerLeftForDrag(
      startingLeft: _membersDrawerDragStartLeft,
      deltaX: details.globalPosition.dx - _membersDrawerDragStartX,
      drawerWidth: drawerWidth,
    );
    _membersDrawerDragLeft.value = left;
  }

  void _finishMembersDrawerDrag(double drawerWidth, double velocityX) {
    if (!_membersDrawerDragging) return;
    final currentLeft = _membersDrawerDragLeft.value ??
        (roohMembersOpen.value ? 0 : -drawerWidth);
    final shouldOpen = shouldKeepMemberDrawerOpen(
      currentLeft: currentLeft,
      drawerWidth: drawerWidth,
      velocityX: velocityX,
    );
    _membersDrawerDragging = false;
    _membersDrawerDragLeft.value = null;
    roohMembersOpen.value = shouldOpen;
  }

  /* ═══ «تعليك العام داحسة نفس ديتحدث او ثكيل» ═══
   * الغرفة تنبني ويه أي تحديث (المايك، الحاضرين، الكامرة…). قبل: العام
   * وقائمة الأعضاء جانوا ينبنون كلهم ويه كل تحديث — كل الرسائل الظاهرة
   * تنحسب من جديد (الأسماء، السمايلات، الذكر…). هسه نفس الويدجت ترجع
   * (Flutter يتخطاها) وكل وحدة تتحدث لحالها بس لمن يتغيّر شي يخصها. */
  Widget? _chatCardWidget;
  double _chatCardTextSize = -1;
  Color? _chatCardBackground;

  Widget get _chatCardCached {
    final background = roohDesktop ? activeRoomTheme.chatColor : Colors.white;
    if (_chatCardWidget == null || _chatCardTextSize != _chatTextSize ||
        _chatCardBackground != background) {
      _chatCardBackground = background;
      _chatCardTextSize = _chatTextSize;
      _chatCardWidget = _ChatCard(
        onWelcome: _prepareJoinWelcome,
        localTextSize: _chatTextSize,
        backgroundColor: background,
      );
    }
    return _chatCardWidget!;
  }

  late final Widget _membersBodyCached = _MembersBody(
    onMention: _mentionMember,
    onEditProfile: _showRegisteredProfileEditor,
    onChangeIcon: () => unawaited(_changeIconFromMembers()),
    // القائمة مسكّرة: ما تنبني ويه كل تحديث — تتحدث لمن تنفتح/تنسحب.
    visibility: Listenable.merge(<Listenable>[
      roohMembersOpen,
      _membersDrawerDragLeft,
    ]),
    // الحاسبة: القائمة ظاهرة دائماً (يسار)، فتتحدث دائماً.
    isVisible: () =>
        roohDesktop ||
        roohMembersOpen.value ||
        _membersDrawerDragLeft.value != null,
  );

  /* ═══════════════════ نسخة الحاسبة: شكل الغرفة ═══════════════════
   * مثل صور «نسخة لابتوب»: الأعضاء يسار بعرض ثابت، يمينهم تبويبات
   * («الجميع» + كل خاص بتبويب)، وتحت: «تحدث» و«كتم» والوقت والكامرا تحت
   * الأعضاء، والكتابة تحت العام. كلك يمين على العضو أو الرسالة يفتح
   * خياراتها. كل الأزرار تستعمل نفس دوال الهاتف. */
  static const Color _kDesktopPanelLine = Color(0xFF9ABABD);
  static const Color _kDesktopShell = Color(0xFF143E45);
  static const Color _kDesktopGold = Color(0xFFE8C477);

  Widget _desktopRoom() {
    final roomTheme = RoomTheme.fromSettings(_client.roomSettings, isRoomActive: true);
    final offline = _client.wantsRoomSession && _client.status != LinkStatus.online;
    final me = _client.memberById(_client.selfId);
    final micDisplay = _micInfoDisplay();
    final currentSpeaker = micDisplay.title == kMicFreeTitle ? 'لا يوجد متحدث' : micDisplay.title;
    final bar = roomTheme.frameColor ?? _kDesktopShell;
    final barText = roomTheme.barTextColor;
    final panelBar = roomTheme.barColor;
    const gap = 8.0;
    return DesktopWindowBorder(
      color: bar,
      child: ColoredBox(
        color: bar,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final membersWidth = (constraints.maxWidth * .29).clamp(410.0, 480.0).toDouble();
            BoxDecoration panel(Color color) => BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Color.lerp(bar, Colors.white, .48)!),
            );
            return Column(
              children: [
                Container(
                  height: roohCustomFrame ? 42 : 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      Expanded(
                        child: DesktopCaption(
                          child: Row(
                            textDirection: TextDirection.ltr,
                            children: [
                              Image.asset('assets/gm3tna_logo.png', width: 29, height: 29,
                                  filterQuality: FilterQuality.high),
                              const SizedBox(width: 8),
                              const Text('Gm3tna.Chat', style: TextStyle(
                                  color: _kDesktopGold, fontSize: 14, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(_client.roomName, maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.rtl,
                                  textAlign: TextAlign.left,
                                  style: TextStyle(color: barText, fontSize: 14,
                                      fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                      ),
                      DesktopWindowButtons(color: barText, height: 26,
                        onClose: () => unawaited(_leaveRoomToExplore())),
                    ],
                  ),
                ),
                Container(
                  height: 36,
                  margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                  decoration: BoxDecoration(
                    color: panelBar,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      const SizedBox(width: 6),
                      Builder(builder: (menuContext) => TextButton(
                        onPressed: () async {
                          final selected = await showRefMenu<String>(
                            context, anchorRect: refGlobalRectOf(menuContext),
                            align: RefMenuAlign.start,
                            entries: const [
                              RefMenuEntry('save', 'حفظ المحادثة'),
                              RefMenuEntry('leave', 'خروج من الغرفة'),
                            ],
                          );
                          if (!mounted) return;
                          if (selected == 'save') await _savePublicChat();
                          if (selected == 'leave') await _leaveRoomToExplore();
                        },
                        child: Text('ملف', style: TextStyle(color: barText)),
                      )),
                      Builder(builder: (menuContext) => TextButton(
                        onPressed: () => unawaited(_desktopSelfMenu(menuContext)),
                        child: Text('خيارات', style: TextStyle(color: barText)),
                      )),
                      TextButton(
                        onPressed: () => unawaited(showDesktopAbout(context)),
                        child: Text('مساعدة', style: TextStyle(color: barText)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    key: _roomHeaderKey,
                    height: 50,
                    child: Row(
                      textDirection: TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: membersWidth,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: panel(panelBar),
                          child: Row(
                            textDirection: TextDirection.ltr,
                            children: [
                              Builder(
                                builder: (selfContext) => InkWell(
                                  onTap: () => unawaited(_desktopSelfMenu(selfContext)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    textDirection: TextDirection.ltr,
                                    children: [
                                      ClipOval(child: avatarVisual(me?.avatar ?? _avatar, size: 30)),
                                      const SizedBox(width: 6),
                                      Text('أنا', style: TextStyle(
                                          fontSize: 14, fontWeight: FontWeight.w700, color: barText)),
                                      Icon(Icons.arrow_drop_down, size: 20, color: barText),
                                    ],
                                  ),
                                ),
                              ),
                              const Spacer(),
                              ValueListenableBuilder<Member?>(
                                valueListenable: desktopSelectedMember,
                                builder: (context, _, _) => Row(
                                  mainAxisSize: MainAxisSize.min,
                                  textDirection: TextDirection.ltr,
                                  children: _desktopModeratorTools(),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: gap),
                        Expanded(
                          child: Container(
                            decoration: panel(panelBar),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.bottomLeft,
                            padding: const EdgeInsets.fromLTRB(5, 4, 5, 0),
                            child: _desktopTabStrip(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (offline)
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFF59E0B),
                    padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 12),
                    child: const Text('يتم إعادة الاتصال...', textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 12.5,
                          fontWeight: FontWeight.w800)),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: membersWidth,
                          decoration: panel(Colors.white),
                          clipBehavior: Clip.antiAlias,
                          child: _membersBodyCached,
                        ),
                        const SizedBox(width: gap),
                        Expanded(
                          child: Container(
                            decoration: panel(roomTheme.chatColor),
                            clipBehavior: Clip.antiAlias,
                            child: TextFieldTapRegion(
                              child: Stack(
                                children: [
                                  Positioned.fill(child: _desktopTabBody()),
                                  if (_royalEntryName != null)
                                    Positioned.fill(
                                      child: Padding(
                                        padding: const EdgeInsets.all(10),
                                        child: Align(
                                          alignment: Alignment.topCenter,
                                          child: DesktopRoyalEntry(
                                            key: ValueKey(_seenRoyalEntry),
                                            name: _royalEntryName!,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Positioned(left: 8, top: 8, child: CameraStrip(client: _client)),
                                  if (_emojiOpen)
                                    Positioned(
                                      left: 6, bottom: 4, width: 372, height: 282,
                                      child: Material(
                                        elevation: 8,
                                        clipBehavior: Clip.antiAlias,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          side: const BorderSide(color: _kDesktopPanelLine),
                                        ),
                                        child: _EmojiKeyboard(height: 282, onPick: _insertEmoji),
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
                Container(
                  key: _composerKey,
                  padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                  child: TextFieldTapRegion(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_client.usesWindowsDirectAudio)
                          Tooltip(
                            message: _client.phoneAudioError ??
                                'صوت الجهاز منفصل عن المايك. ينتهي البث عند نزولك من المايك؛ يمكن إيقافه من الإعدادات.',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Text(_client.windowsAudioStatus,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: barText, fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        if (_client.phoneAudioSharing) _shareVolumeBar(),
                        SizedBox(
                          height: 116,
                          child: Row(
                            textDirection: TextDirection.ltr,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: membersWidth,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        decoration: panel(panelBar),
                                        clipBehavior: Clip.antiAlias,
                                        child: _desktopMicControls(barText),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      height: 56,
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      decoration: BoxDecoration(
                                        color: Color.lerp(bar, Colors.black, .28),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: _kDesktopGold),
                                      ),
                                      child: Row(
                                        textDirection: TextDirection.ltr,
                                        children: [
                                          Image.asset('assets/gm3tna_logo.png', width: 43, height: 43,
                                            filterQuality: FilterQuality.high),
                                          const SizedBox(width: 12),
                                          const Expanded(
                                            child: Text('جمعتنا الصوتي',
                                              textAlign: TextAlign.center,
                                              textDirection: TextDirection.rtl,
                                              style: TextStyle(color: _kDesktopGold,
                                                  fontSize: 21, fontWeight: FontWeight.w800)),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: gap),
                              Expanded(
                                child: Container(
                                  decoration: panel(panelBar),
                                  child: _desktopComposer(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: 29,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        const Icon(Icons.people_outline, color: _kDesktopGold, size: 16),
                        const SizedBox(width: 5),
                        Text('عدد المتصلين: ${_client.members.length}',
                          style: TextStyle(color: barText, fontSize: 12)),
                        const SizedBox(width: 18),
                        Text('اسم المستخدم: ${me?.name ?? _client.myName}',
                          style: TextStyle(color: barText, fontSize: 12)),
                        const SizedBox(width: 18),
                        const Icon(Icons.mic_none, color: _kDesktopGold, size: 16),
                        const SizedBox(width: 5),
                        Text('المتحدث الآن: $currentSpeaker',
                          style: TextStyle(color: barText, fontSize: 12)),
                        const SizedBox(width: 18),
                        Text('اسم الروم: ${_client.roomName}',
                          style: TextStyle(color: barText, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// قائمة «أنا ▾» مثل صور الحاسبة: الحالة، Language، الاعدادات، تغيير كلمة
  /// المرور — وبعدها باقي خيارات قائمة الغرفة (الملف، المفضلة، مسح النص،
  /// ادارة الغرفة، تبليغ، خروج).
  Future<void> _desktopSelfMenu(BuildContext anchorContext) async {
    final canManage = _client.myRank == 3 || _client.canManageRoomSettings;
    final rect = refGlobalRectOf(anchorContext);
    final value = await showRefMenu<String>(
      context,
      anchorRect: rect,
      align: RefMenuAlign.start,
      entries: [
        // الصورة 19: «الحالة ▸» تفتح الحالات يمينها والقائمة تبقى.
        RefMenuEntry(
          'status',
          'الحالة',
          submenu: [
            for (final option in kMemberStatusOptions)
              RefMenuEntry(
                'status:${option.value}',
                option.label,
                icon: option.icon != null
                    ? Image.asset(
                        'assets/reference_icons/${option.icon}.png',
                        width: 22,
                        height: 22,
                      )
                    : const SizedBox(width: 22, height: 22),
              ),
          ],
        ),
        // الصورة 20: «Language ▸» → اللغة العربية / English.
        const RefMenuEntry(
          'language',
          'Language',
          submenu: [
            RefMenuEntry('lang:ar', 'اللغة العربية'),
            RefMenuEntry('lang:en', 'English'),
          ],
        ),
        const RefMenuEntry('settings', 'الاعدادات'),
        // «من اطب برتبة، أنا ▾ يظهر تغيير كلمة المرور حتى أغيّر رمز الرتبة»
        // (v6.59.67) — بس للي داخل برتبة (حساب الغرفة).
        if (_client.accountUser != null && _client.myRank > 0)
          const RefMenuEntry(
            'password',
            'تغيير كلمة المرور',
            dividerBefore: true,
          ),
        // «من ادوس أنا، خيار المحادثات الخاصة ينحذف»: الخاص بالحاسبة تبويبات
        // فوك العام. «تعديل الملف الشخصي» هم انشال من هنا (v6.59.61): صار
        // تبويب «تعديل الملف» بنافذة «أنا» (الاعدادات) مثل لقانا.
        RefMenuEntry(
          'favorite',
          _client.favoriteRooms.contains(_client.roomId)
              ? 'إزالة من المفضلة'
              : 'اضف للمفضلة',
        ),
        if (_client.micOn) const RefMenuEntry('music', 'مكتبة الأصوات'),
        const RefMenuEntry('clear', 'مسح النص'),
        if (canManage) const RefMenuEntry('room_settings', 'ادارة الغرفة'),
        // «ضيفلي خيار من اضغط على أنا: لوحة تحكم الغرفة — تفتح اللوحة اللي
        // تطلب اسم المستخدم والرمز مالتي» (v6.59.61): نفس «لوحة التحكم»
        // اللي جانت بالمزيد — دائماً موجودة.
        const RefMenuEntry('console', 'لوحة تحكم الغرفة'),
        const RefMenuEntry('report', 'تبليغ'),
        // «معلومات عن البرنامج نفس الصورة» (v6.59.63).
        const RefMenuEntry('about', 'معلومات'),
        const RefMenuEntry('leave', 'خروج من الغرفة'),
      ],
    );
    if (value == null || !mounted) return;
    if (value.startsWith('status:')) {
      _setProfileStatus(value.substring('status:'.length));
      return;
    }
    if (value.startsWith('lang:')) {
      final language = value == 'lang:en' ? 'English' : 'العربية';
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('ui.language', language);
      } catch (_) {}
      applyRoohLanguage(roohLanguageCodeFor(language));
      if (mounted) setState(() {});
      return;
    }
    switch (value) {
      case 'status':
        final selected = await showRefMenu<String>(
          context,
          anchorRect: rect,
          align: RefMenuAlign.start,
          entries: [
            for (final option in kMemberStatusOptions)
              RefMenuEntry(
                option.value,
                option.label,
                icon: option.icon != null
                    ? Image.asset(
                        'assets/reference_icons/${option.icon}.png',
                        width: 18,
                        height: 18,
                      )
                    : null,
              ),
          ],
        );
        if (selected != null) _setProfileStatus(selected);
        break;
      case 'language':
        // اللغة نفسها بصفحة الاعدادات (نفس الهاتف).
        unawaited(_openUiSettings());
        break;
      case 'settings':
        unawaited(_openUiSettings());
        break;
      case 'password':
        unawaited(
          Navigator.of(context).push(
            roohPageRoute<void>(
              // Capture18: نافذة صغيرة (الحالية، الجديدة، التأكيد،
              // اظهار الحروف).
              builder: (_) => ChangePasswordScreen(client: _client),
              desktopSize: const Size(300, 214),
            ),
          ),
        );
        break;
      case 'favorite':
        unawaited(_toggleCurrentRoomFavorite());
        break;
      case 'music':
        unawaited(
          Navigator.of(context).push(
            roohPageRoute<void>(builder: (_) => MusicScreen(client: _client)),
          ),
        );
        break;
      case 'clear':
        _client.clearRoomChat();
        break;
      case 'room_settings':
        showRoomSettings(context);
        break;
      case 'about':
        unawaited(showDesktopAbout(context));
        break;
      case 'console':
        _showComposerActions('console');
        break;
      case 'report':
        unawaited(_reportCurrentRoom());
        break;
      case 'leave':
        unawaited(_leaveRoomToExplore());
        break;
    }
  }

  /// أدوات المشرف بالحاسبة مثل صورة لقانا: طرد، حظر، معلومات المستخدم،
  /// مسح النص للجميع، رسالة عامة، قفل الغرفة، اعدادات الغرفة.
  /// «من اطب يوزر ماكو هذني الايقونات — بس اذا عندي صلاحية يطلعن، واذا ما
  /// عندي صلاحية تصير رمادية نفس الصورة»: الشريط يطلع بس للمشرف، وكل أداة
  /// ملوّنة بس إذا عنده صلاحيتها، غير هيج رمادية وما تنضغط. الطرد والحظر
  /// والمعلومات على العضو المختار بالقائمة (آخر واحد ضغطت عليه).
  List<Widget> _desktopModeratorTools() {
    if (!_client.canModerate) return const [];
    final canManage = _client.myRank == 3 || _client.canManageRoomSettings;
    bool allowed(String key) =>
        _client.roomPermission(key, legacyFallback: true);
    final selected = desktopSelectedMember.value;
    final target = selected == null
        ? null
        : _client.memberByDevice(selected.deviceId);
    final locked =
        (_client.roomSettings['closeMode'] ?? 'open').toString() == 'staff';

    Widget tool(String asset, String tip, bool enabled, VoidCallback onTap) {
      // أيقونات لقانا نفسها (v6.59.63): ملوّنة إذا عندك الصلاحية، ونسختها
      // الرمادية (_off) إذا ما عندك.
      final Widget icon = Image.asset(
        'assets/room_icons/${enabled ? asset : '${asset}_off'}.png',
        width: 24,
        height: 24,
        filterQuality: FilterQuality.medium,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Tooltip(
          message: tip,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              // رمادية: تنضغط بس تكول «لا تتوفر لديك صلاحية» (v6.59.67).
              onTap: enabled
                  ? onTap
                  : () => unawaited(
                      showRefNotice(context, 'لا تتوفر لديك صلاحية'),
                    ),
              child: SizedBox(width: 26, height: 26, child: Center(child: icon)),
            ),
          ),
        ),
      );
    }

    /// العضو المختار — إذا ماكو، تنبيه «اختار اسم».
    Member? chosen() {
      final t = target;
      if (t == null) _toast('اختار اسم من قائمة الأعضاء أولاً');
      return t;
    }

    Future<void> punish(String what) async {
      final t = chosen();
      if (t == null) return;
      final isSelf =
          t.id == _client.selfId || t.deviceId == _client.selfDeviceId;
      if (isSelf || !_MemberTile._canActOn(_client, t, false)) {
        _toast(what == 'kick' ? 'ما تكدر تطرد ${t.name}' : 'ما تكدر تحظر ${t.name}');
        return;
      }
      final ok = await showRefConfirm(
        context,
        what == 'kick' ? 'هل تريد طرد ${t.name} ؟' : 'هل تريد حظر ${t.name} ؟',
      );
      if (!ok || !mounted) return;
      if (what == 'kick') {
        _client.kick(t.deviceId);
      } else {
        _client.ban(t.deviceId);
      }
    }

    Future<void> toggleLock() async {
      final ok = await showRefConfirm(
        context,
        locked
            ? 'هل تريد فتح الغرفة للجميع ؟'
            : 'هل تريد قفل الغرفة ؟ (يدخلها الاعضاء والمشرفين فقط)',
      );
      if (!ok || !mounted) return;
      // closeMode بس — باقي إعدادات الغرفة ما تتغير.
      _client.updateRoomSettings({'closeMode': locked ? 'open' : 'staff'});
    }

    return [
      tool('tb_kick', 'طرد', allowed('kick'), () => unawaited(punish('kick'))),
      tool('tb_ban', 'حظر', allowed('ban'), () => unawaited(punish('ban'))),
      tool('tb_info', 'معلومات المستخدم', true, () {
        final t = chosen();
        if (t != null) unawaited(showMemberDetails(context, _client, t));
      }),
      tool('tb_clear', 'مسح النص للجميع', allowed('clear'),
          _client.clearRoomChatForAll),
      tool('tb_broadcast', 'رسالة عامة', allowed('public'), () async {
        final composed = await showRefComposeDialog(
          context,
          title: 'رسالة عامة',
          checkboxLabel: 'ارسال للمشرفين فقط',
        );
        if (composed != null) {
          _client.sendBroadcast(composed.$1, moderatorsOnly: composed.$2);
        }
      }),
      tool('tb_lock', locked ? 'فتح الغرفة' : 'قفل الغرفة', canManage,
          () => unawaited(toggleLock())),
      tool('tb_settings', 'اعدادات الغرفة', canManage,
          () => showRoomSettings(context)),
    ];
  }

  /// تحت العام: السمايل، الخط (▾)، مربع الكتابة، والإرسال — مثل صور الحاسبة.
  Widget _desktopComposer() => AnimatedBuilder(
    animation: DesktopDmTabs.i,
    builder: (context, _) => _desktopComposerBody(),
  );

  Widget _desktopComposerBody() {
    final theme = RoomTheme.fromSettings(_client.roomSettings, isRoomActive: true);
    final dmId = DesktopDmTabs.i.selected;
    final dmBlocked = dmId.isEmpty
        ? null
        : desktopDmTargets[dmId]?.blockedReason();
    final stopped = dmId.isEmpty ? _client.stoppedChat : dmBlocked != null;
    if (stopped && _emojiOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _emojiOpen) setState(() => _emojiOpen = false);
      });
    }
    final imagesOff = _client.roomSettings['allowImages'] == false;
    final canClear = dmId.isEmpty && _client.canModerate &&
        _client.roomPermission('clear', legacyFallback: true);
    Widget action(IconData icon, Color color, String label, VoidCallback callback,
        {bool enabled = true}) => Tooltip(
      message: label,
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 34),
        icon: Icon(icon, size: 23, color: enabled ? color : Colors.grey),
        onPressed: enabled ? callback : null,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            textDirection: TextDirection.ltr,
            children: [
              Expanded(child:           SizedBox(
            height: 36,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  action(Icons.emoji_emotions, const Color(0xFFFFD45C), 'السمايلات', _toggleEmojiKeyboard, enabled: !stopped),
                  action(Icons.videocam, const Color(0xFFF18BC1), 'الكاميرا', () => unawaited(_toggleCamera()), enabled: _client.cameraAllowed && !_client.stoppedCamera),
                  action(Icons.content_paste, const Color(0xFFA4D9FF), 'الحافظة', () => unawaited(_pasteDesktopText(dmId)), enabled: !stopped),
                  action(Icons.image, const Color(0xFF9DDD83), 'رفع صورة', () => _desktopPickImage(dmId), enabled: !stopped && !imagesOff),
                  action(Icons.delete_sweep, const Color(0xFFFF8585), 'مسح النص للجميع', () => unawaited(_confirmDesktopClear()), enabled: canClear),
                  action(Icons.format_size, const Color(0xFFEDEDED), 'تغيير الخط', () => unawaited(_showProfileSettings()), enabled: !stopped),
                  action(Icons.palette, const Color(0xFFD6A2FF), 'لون الخط', () => unawaited(_showProfileSettings()), enabled: !stopped),
                  if (_client.supportsDeviceShare && !_client.usesWindowsDirectAudio) action(_client.phoneAudioSharing ? Icons.volume_up : Icons.volume_off, const Color(0xFFA4D9FF), _client.phoneAudioSharing ? 'إيقاف بث صوت الجهاز' : 'بث صوت الجهاز', () => unawaited(_togglePhoneAudioSharing()), enabled: _client.micOn && _client.microphoneReady),
                ],
              ),
            ),
          )),
              const SizedBox(width: 8),
              Tooltip(
                message: 'إرسال الرسالة',
                child: TextButton.icon(
                  onPressed: stopped ? null : _sendChat,
                  icon: const Icon(Icons.send_rounded, size: 17, color: Color(0xFFE8C477)),
                  label: Text('إرسال', style: TextStyle(color: theme.barTextColor)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
          Expanded(
            child: Container(
              height: 49,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: theme.composerColor ?? Colors.white,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: _kDesktopPanelLine),
              ),
              // «مربع الكتابة، الكتابة دتصير يمنة — مفروض يسرة»: مثل Lgana
              // الكتابة تبدي من اليسار (الحروف العربية تنكتب بشكلها الطبيعي).
              child: TextField(
                controller: _chatInput,
                focusNode: _chatFocus,
                inputFormatters: [RoomEmojiCodeFormatter()],
                enabled: !stopped,
                readOnly: stopped,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.send,
                onEditingComplete: _sendChat,
                maxLines: 1,
                textAlign: TextAlign.left,
                style: TextStyle(fontSize: 16, color: theme.inputTextColor(_client.profileTextColor)),
                decoration: InputDecoration(
                  hintText: dmId.isNotEmpty
                      ? (dmBlocked ?? '')
                      : stopped
                      ? 'تم ايقافك'
                      : 'اكتب رسالة...',
                  hintTextDirection: TextDirection.rtl,
                  hintStyle: TextStyle(fontSize: 15, color: (theme.composerTextColor ?? kTextFaint).withValues(alpha: .65)),
                  filled: false,
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pasteDesktopText(String tab) async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || !_client.joined || DesktopDmTabs.i.selected != tab) return;
      if (tab.isEmpty ? _client.stoppedChat : desktopDmTargets[tab]?.blockedReason() != null) return;
      final text = data?.text;
      if (text == null || text.isEmpty) return;
      final current = _chatInput.value;
      final start = current.selection.isValid ? current.selection.start : current.text.length;
      final end = current.selection.isValid ? current.selection.end : current.text.length;
      final inserted = text.replaceAll(RegExp(r'[\r\n]+'), ' ');
      final next = current.text.replaceRange(start, end, inserted);
      _chatInput.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + inserted.length));
      _chatFocus.requestFocus();
    } catch (_) {}
  }

  void _desktopPickImage(String tab) {
    if (_client.roomSettings['allowImages'] == false) return;
    if (tab.isNotEmpty) {
      final target = desktopDmTargets[tab];
      if (target != null && target.blockedReason() == null) target.image(false);
    } else if (!_client.stoppedChat) {
      unawaited(_pickRoomImage(source: ImageSource.gallery));
    }
  }

  Future<void> _confirmDesktopClear() async {
    final room = _client.roomId;
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('مسح النص للجميع'),
      content: const Text('مسح رسائل العام لدى جميع الموجودين في الغرفة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مسح')),
      ],
    ));
    if (confirm == true && mounted && _client.joined && room == _client.roomId &&
        DesktopDmTabs.i.selected.isEmpty && _client.canModerate &&
        _client.roomPermission('clear', legacyFallback: true)) {
      _client.clearRoomChatForAll();
    }
  }

  /// «الجميع» + تبويب لكل خاص (بصورته واسمه وزر ×). اللي بيه رسائل ما
  /// انقرت يتلوّن أصفر.
  Widget _desktopTabStrip() => AnimatedBuilder(
    animation: DesktopDmTabs.i,
    builder: (context, _) {
      final tabs = DesktopDmTabs.i;
      return LayoutBuilder(
        builder: (context, box) {
      // الصورة 37: إذا التبويبات هواية ما تكفي بأسمائها، تصير أيقونات بس
      // (الصورة و×) — والاسم يطلع لمن توكف عليها.
      final compact = (tabs.tabs.length + 1) * 128.0 > box.maxWidth;
      Widget tab({
        required String id,
        required String label,
        required Widget leading,
        bool closable = false,
      }) {
        final selected = tabs.selected == id;
        final unread = id.isEmpty ? 0 : (_client.dmUnread[id] ?? 0);
        // الصور 34 و37: الخاص اللي بيه رسائل جديدة أزرق.
        final blue = !selected && unread > 0;
        return Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 500),
          child: GestureDetector(
          onTap: () => tabs.select(id),
          // كلك الوسط يسكّر التبويب (مثل المتصفح).
          onTertiaryTapUp: closable && id.isNotEmpty ? (_) => tabs.close(id) : null,
          child: Container(
            margin: const EdgeInsets.only(right: 4),
            padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 8),
            constraints: const BoxConstraints(maxWidth: 180, minHeight: 40),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
              color: blue
                  ? null
                  : selected
                  ? const Color(0xFFEAF4F2)
                  : const Color(0xFFB5D4D3),
              gradient: blue
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF45BDEB), Color(0xFF1C95D3)],
                    )
                  : null,
              border: Border.all(
                color: blue ? const Color(0xFF1A7FB5) : const Color(0xFF78A8A8),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                SizedBox(
                  width: compact ? 30 : 26,
                  height: compact ? 30 : 26,
                  child: leading,
                ),
                if (!compact) ...[
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: blue ? Colors.white : const Color(0xFF333333),
                    ),
                  ),
                ),
                ],
                if (closable) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'اغلاق',
                    child: InkWell(
                      // «الجميع ×» (الصورة 13): يطلع من الغرفة.
                      onTap: () => id.isEmpty
                          ? unawaited(_leaveRoomToExplore())
                          : tabs.close(id),
                      child: Icon(
                        Icons.close,
                        size: 14,
                        color: blue ? Colors.white : const Color(0xFF333333),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ),
        );
      }

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          textDirection: TextDirection.ltr,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            tab(
              id: '',
              label: 'الجميع',
              leading: Image.asset('assets/settings_icons/users.png', width: 26, height: 26),
              closable: true,
            ),
            for (final t in tabs.tabs)
              tab(
                id: t.member.deviceId,
                label: t.member.name,
                leading: avatarVisual(t.member.avatar, size: compact ? 30 : 26),
                closable: true,
              ),
          ],
        ),
      );
        },
      );
    },
  );

  /// العام أو الخاص المختار. الخاص ينبني بـNavigator صغير خاص بيه: أي صفحة
  /// يفتحها (الملف…) تطلع داخل التبويب، ورجوعه يسكّر التبويب بس.
  Widget _desktopTabBody() => AnimatedBuilder(
    animation: DesktopDmTabs.i,
    builder: (context, _) {
      final tabs = DesktopDmTabs.i;
      final tab = tabs.selected.isEmpty ? null : tabs.tabFor(tabs.selected);
      if (tab == null) {
        // كلك يمين على فراغ العام: مسح النص (والمسح للكل للمشرف).
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (details) =>
              unawaited(_desktopChatMenu(details.globalPosition)),
          child: _chatCardCached,
        );
      }
      final id = tab.member.deviceId;
      final dmPageKey = ValueKey<String>('dm-page-$id');
      return Navigator(
        key: ValueKey<String>('dm-nav-$id'),
        pages: [
          const MaterialPage<void>(
            key: ValueKey<String>('dm-base'),
            child: SizedBox.shrink(),
          ),
          MaterialPage<void>(
            key: dmPageKey,
            child: DmChatPage(
              member: tab.member,
              client: _client,
              departed: tab.departed,
            ),
          ),
        ],
        onDidRemovePage: (page) {
          if (page.key != dmPageKey) return;
          WidgetsBinding.instance.addPostFrameCallback((_) => tabs.close(id));
        },
      );
    },
  );

  /* ═══ كلك يمين على العام (الصورة 50) ═══
   * ايقاف النص (يوكف النزول التلقائي لحد ما ترجع تشغله)، نسخ (كل النص)،
   * مسح النص (ومسح النص للجميع للمشرف)، وخط وتحته حفظ (ملف نص). */
  Future<void> _desktopChatMenu(Offset position) async {
    final paused = desktopChatPaused.value;
    final value = await showRefMenu<String>(
      context,
      anchorPoint: position,
      entries: [
        RefMenuEntry('pause', paused ? 'تشغيل النص' : 'ايقاف النص'),
        const RefMenuEntry('copy', 'نسخ'),
        const RefMenuEntry('clear', 'مسح النص'),
        if (_client.canModerate &&
            _client.roomPermission('clear', legacyFallback: true))
          const RefMenuEntry('clear_all', 'مسح النص للجميع'),
        const RefMenuEntry('save', 'حفظ', dividerBefore: true),
      ],
    );
    if (!mounted) return;
    switch (value) {
      case 'pause':
        desktopChatPaused.value = !paused;
        break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: _publicChatAsText()));
        break;
      case 'clear':
        _client.clearRoomChat();
        break;
      case 'clear_all':
        _client.clearRoomChatForAll();
        break;
      case 'save':
        await _savePublicChat();
        break;
    }
  }

  /// نص العام كله: «الوقت الاسم: الرسالة» سطر لكل رسالة.
  String _publicChatAsText() {
    final lines = <String>[];
    for (final message in _client.chat) {
      final text = message.text.trim();
      if (text.isEmpty) continue;
      final at = message.at?.toLocal();
      final time = at == null
          ? ''
          : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}:${at.second.toString().padLeft(2, '0')} ';
      final name = (message.name ?? '').trim();
      lines.add(
        message.system || name.isEmpty ? '$time$text' : '$time$name: $text',
      );
    }
    return lines.join('\n');
  }

  /// «حفظ»: يحفظ العام بملف نص (تختار مكانه).
  Future<void> _savePublicChat() async {
    final text = _publicChatAsText();
    final now = DateTime.now();
    final fileName =
        'chat-${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.txt';
    try {
      if (kIsWeb) {
        await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ النص',
          fileName: fileName,
          bytes: Uint8List.fromList(utf8.encode(text)),
        );
        return;
      }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ النص',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['txt'],
      );
      if (path == null) return;
      await File(path).writeAsString(text, encoding: utf8);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ما گدرت أحفظ الملف')),
      );
    }
  }

  /// تحت الأعضاء: «تحدث» و«كتم» ووقت المايك والكامرا (مثل صور الحاسبة).
  Widget _desktopMicControls(Color barText) {
    final on = (_client.micOn && _client.microphoneReady) || _client.onMicByServer;
    final talkStopped = _client.stoppedTalk || !_client.canTalkByPolicy;
    Widget button(
      String asset,
      String label,
      VoidCallback onTap, {
      bool active = false,
      String? tooltip,
    }) => Tooltip(
      message: tooltip ?? label,
      child: GestureDetector(
        onTap: onTap,
        child: RoomPressFx(
          active: active,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                Image.asset(asset, width: 30, height: 30, filterQuality: FilterQuality.medium),
                if (label.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: barText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        _stoppedLook(
          talkStopped,
          button(
            on ? 'assets/settings_icons/mic.png' : 'assets/reference_icons/talkx.png',
            'تحدث',
            () => unawaited(_toggleMic()),
            active: on && !talkStopped,
            tooltip: on ? 'النزول من المايك وإيقاف بث الجهاز' : (_client.usesWindowsDirectAudio ? 'تشغيل المايك وبث صوت الجهاز تلقائياً' : 'تشغيل المايك'),
          ),
        ),
        const SizedBox(width: 4),
        button(
          _client.deafened
              ? 'assets/reference_icons/muted.png'
              : 'assets/reference_icons/spk4.png',
          'كتم',
          _client.toggleDeafen,
          active: _client.deafened,
          tooltip: _client.deafened ? 'تشغيل صوت الغرفة' : 'كتم سماع الغرفة',
        ),
        _DesktopAudioMeters(client: _client),
        Expanded(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: EdgeInsets.zero,
              child: ValueListenableBuilder<int>(
                valueListenable: _client.micClock,
                builder: (context, _, _) {
                  final display = _micInfoDisplay();
                  final free = display.title == kMicFreeTitle;
                  return Text(
                    free ? '' : display.subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: barText,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        button(
          'assets/reference_icons/video.png',
          '',
          () => unawaited(_toggleCamera()),
          active: _client.camera.isOn,
          tooltip: _client.camera.isOn ? 'اغلاق الكامرا' : 'فتح الكامرا',
        ),
      ],
    );
  }

  Widget _room() {
    if (roohDesktop) return _desktopRoom();
    // sizeOf (مو MediaQuery.of): ما تنبني الصفحة كلها من يتحرك الكيبورد.
    final width = MediaQuery.sizeOf(context).width;
    final roomTheme = RoomTheme.fromSettings(_client.roomSettings);
    final drawerWidth = width * _kDrawerRatio;
    final micCardMaxWidth = width - 132;
    final canManage = _client.myRank == 3 || _client.canManageRoomSettings;
    // paddingOf (مو viewPaddingOf): هامش الأسفل بـviewPadding يتغيّر ويه
    // حركة الكيبورد، فكانت الغرفة كلها تنبني بأول إطارات طلوعه. الأعلى نفسه
    // (الإطار شايله) — صفر بالحالتين.
    final topPadding = MediaQuery.paddingOf(context).top;
    final offline = _client.wantsRoomSession && _client.status != LinkStatus.online;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: ValueListenableBuilder<bool>(
        valueListenable: roohMembersOpen,
        builder: (context, open, _) => Container(
          color: roomTheme.chatColor,
          child: Column(
            children: [
              // الهيدر (بطاقة Mic Free البيضاء)
              Container(
                key: _roomHeaderKey,
                color: roomTheme.barColor,
                padding: EdgeInsets.only(top: topPadding),
                child: SizedBox(
                  height: 54,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        // عدّاد المايك يتحدث لحاله كل ثانية (micClock) —
                        // بلا ما تنبني الغرفة كلها ويه كل ثانية.
                        ValueListenableBuilder<int>(
                          valueListenable: _client.micClock,
                          builder: (context, _, _) {
                            final micDisplay = _micInfoDisplay();
                            final micFree = micDisplay.title == kMicFreeTitle &&
                                _client.micQueue.isEmpty;
                            return MicStatusCard(
                              maxWidth: micCardMaxWidth,
                              title: offline
                                  ? 'جاري الاتصال…'
                                  : micFree
                                  ? 'Mic Free'
                                  : micDisplay.title,
                              subtitle: offline
                                  ? ''
                                  : micFree
                                  ? '--:--'
                                  : micDisplay.subtitle,
                              tooltip: _client.deafened
                                  ? 'تشغيل صوت الغرفة'
                                  : 'كتم سماع الغرفة',
                              onToggleAudio: _client.toggleDeafen,
                              // سماعة المرجع: مفتوحة بموجات، أو مشطوبة إذا
                              // كاتم.
                              leading: _RoomPngIcon(
                                _client.deafened ? 'mute' : 'mute_open',
                                size: 30,
                              ),
                            );
                          },
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () {
                            _membersDrawerDragging = false;
                            _membersDrawerDragLeft.value = null;
                            roohMembersOpen.value = !roohMembersOpen.value;
                          },
                          tooltip: 'المتواجدون',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 44,
                            height: 48,
                          ),
                          // عدد المتواجدين بالغرفة مدموج تحت أيقونة الأعضاء.
                          icon: RoomMembersIcon(count: _client.members.length),
                        ),
                        IconButton(
                          onPressed: () =>
                              unawaited(showDmInbox(context, _client)),
                          tooltip: 'الرسائل',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 44,
                            height: 48,
                          ),
                          // «بمكان رقم 1 يصير هاي ايقونة من تجي رسالة pvt2»:
                          // رسالة خاص جديدة = أيقونة الفقاعات بالنقطة الحمرة
                          // (pvt2) بدل الرقم.
                          icon: _client.dmUnreadTotal > 0
                              ? const _DmNewMessageIcon()
                              : const _RoomPngIcon(
                                  'private_chat',
                                  size: roomHeaderActionIconSize,
                                ),
                        ),
                        Tooltip(
                          message: 'القائمة',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => unawaited(_openRoomMenu(canManage)),
                            child: const SizedBox(
                              width: 40,
                              height: 48,
                              child: Center(
                                child: _RoomPngIcon(
                                  'menu',
                                  size: roomHeaderActionIconSize,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              if (offline)
                Container(
                  width: double.infinity,
                  color: const Color(0xFFF59E0B),
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 12,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'يتم إعادة الاتصال...',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),

              CameraStrip(client: _client),

              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: _chatCardCached),
                    if (!open)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        left: 0,
                        width: _kDrawerEdgeWidth,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: (details) =>
                              _startMembersDrawerDrag(
                                details,
                                drawerWidth,
                                opening: true,
                              ),
                          onHorizontalDragUpdate: (details) =>
                              _updateMembersDrawerDrag(details, drawerWidth),
                          onHorizontalDragEnd: (details) =>
                              _finishMembersDrawerDrag(
                                drawerWidth,
                                details.primaryVelocity ?? 0,
                              ),
                          onHorizontalDragCancel: () =>
                              _finishMembersDrawerDrag(drawerWidth, 0),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    // القائمة وحدها تتحرك وية الإصبع (قبل: الغرفة كلها جانت تنعاد
                    // رسمتها بكل حركة إصبع = سحب ثقيل). تنفتح ~170ms وتتسكر ~115ms.
                    ValueListenableBuilder<double?>(
                      valueListenable: _membersDrawerDragLeft,
                      child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: (details) =>
                              _startMembersDrawerDrag(
                                details,
                                drawerWidth,
                                opening: false,
                              ),
                          onHorizontalDragUpdate: (details) =>
                              _updateMembersDrawerDrag(details, drawerWidth),
                          onHorizontalDragEnd: (details) =>
                              _finishMembersDrawerDrag(
                                drawerWidth,
                                details.primaryVelocity ?? 0,
                              ),
                          onHorizontalDragCancel: () =>
                              _finishMembersDrawerDrag(drawerWidth, 0),
                          // حافة القائمة مثل المرجع: ظل داخلي خفيف يمين
                          // القائمة وبعده خط رمادي غامق رفيع.
                          child: Container(
                            decoration: BoxDecoration(
                              color: roomTheme.roomSurfaceColor,
                              border: const Border(
                                right: BorderSide(
                                  color: Color(0xFF888888),
                                  width: 1.6,
                                ),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                Positioned.fill(child: _membersBodyCached),
                                const Positioned(
                                  top: 0,
                                  bottom: 0,
                                  right: 0,
                                  width: 5,
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                          colors: [
                                            Color(0x00000000),
                                            Color(0x26000000),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      builder: (context, dragLeft, drawer) => AnimatedPositioned(
                        duration: _membersDrawerDragging
                            ? Duration.zero
                            : open
                            ? const Duration(milliseconds: 170)
                            : const Duration(milliseconds: 115),
                        curve: open ? Curves.decelerate : Curves.easeIn,
                        top: 0,
                        bottom: 0,
                        left: dragLeft ?? (open ? 0 : -drawerWidth),
                        width: drawerWidth,
                        child: IgnorePointer(
                          ignoring: !open && dragLeft == null,
                          child: TickerMode(enabled: open || dragLeft != null, child: drawer!),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Container(
                key: _composerKey,
                decoration: BoxDecoration(
                  color: roomTheme.barColor,
                  border: Border(
                    top: BorderSide(
                      color: roomTheme.barTextColor.withValues(alpha: 0.16),
                      width: 1,
                    ),
                  ),
                ),
                // شريط الكتابة كله (الأزرار + المربع) يعتبر «داخل» الكتابة،
                // فالضغط على الإرسال أو السمايل ما يسكّر الكيبورد.
                // شريط أزرار النظام/الكيبورد/السمايلات كلها تحت بـRoomEmojiSlot.
                child: TextFieldTapRegion(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_client.phoneAudioSharing) _shareVolumeBar(),
                      _bottomBar(),
                    ],
                  ),
                ),
              ),

              // لوحة السمايلات بنفس ارتفاع الكيبورد. وقت التبديل بينهم اللوحة
              // تصغر بقدر ما يطلع/ينزل الكيبورد، فشريط الكتابة ما يتحرك.
              // (بس هذا المربع يتحدث مع حركة الكيبورد — مو الصفحة كلها.)
              TextFieldTapRegion(
                child: RoomEmojiSlot(
                  open: _emojiOpen,
                  retiring: _emojiRetiring,
                  onRetired: _finishEmojiRetire,
                  reserveKeyboard: true,
                  inputFocus: _chatFocus,
                  // مكان أزرار النظام تحت: نفس لون شريط الإشعارات (غامق).
                  bottomColor: roohSystemNavigationBarColor,
                  panel: (height) =>
                      _EmojiKeyboard(height: height, onPick: _insertEmoji),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  MicStatusDisplay _micInfoDisplay() {
    final activeNames = <String>[];
    if (_client.micMode == 'timed') {
      final activeIds = <String>{
        if (_client.micHolder.isNotEmpty) _client.micHolder,
        ..._client.micShared,
      };
      for (final deviceId in activeIds) {
        Member? found;
        for (final member in _client.members) {
          if (member.deviceId == deviceId) {
            found = member;
            break;
          }
        }
        if (found != null && (found.muted || found.stopped)) continue;
        final knownName = found?.name.trim() ?? '';
        final name = knownName.isNotEmpty
            ? knownName
            : deviceId == _client.micHolder &&
                  _client.micHolderName.trim().isNotEmpty
            ? _client.micHolderName.trim()
            : 'عضو';
        activeNames.add(name);
      }
      if (activeNames.isEmpty &&
          _client.micHolder.isNotEmpty &&
          _client.micHolderName.trim().isNotEmpty) {
        activeNames.add(_client.micHolderName.trim());
      }
    } else {
      for (final member in _client.members) {
        if (memberIsCurrentlyOnMic(
          mode: _client.micMode,
          deviceId: member.deviceId,
          muted: member.muted,
          stopped: member.stopped,
          speaking: member.speaking,
          holderId: _client.micHolder,
          sharedIds: _client.micShared,
        )) {
          activeNames.add(member.name);
        }
      }
    }
    return micStatusDisplay(
      mode: _client.micMode,
      activeMicCount: activeNames.length,
      holderId: _client.micHolder,
      holderName: _client.micHolderName,
      selfDeviceId: _client.myDeviceId,
      secondsLeft: _client.micLeftLive,
      activeNames: activeNames,
      queueNames: _client.micQueueNames,
      unlimited: _client.micUnlimited,
    );
  }

  /// نافذة «ارسال صورة / كاميرا» مثل المرجع: تتلاشى فوك شريط الكتابة من
  /// اليسار، بيضة بظل، وبيها مربعين رماديين فاتحين. «مشاركة صوت الهاتف»
  /// تطلع بس والمايك شغّال، و«لوحة التحكم» للمشرفين — حتى الزائر يشوفها
  /// نفس المرجع بالضبط.
  Future<void> _openMorePopup() async {
    final composerContext = _composerKey.currentContext;
    final composerRect = composerContext == null
        ? null
        : refGlobalRectOf(composerContext);
    final overlayBox =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    Rect anchor;
    if (composerRect != null && overlayBox != null) {
      final topLeft = overlayBox.globalToLocal(composerRect.topLeft);
      anchor = Rect.fromLTWH(
        topLeft.dx + 10,
        topLeft.dy,
        composerRect.width - 20,
        composerRect.height,
      );
    } else {
      final size = MediaQuery.sizeOf(context);
      anchor = Rect.fromLTWH(10, size.height - 60, size.width - 20, 60);
    }
    // المتصفح هم: «مشاركة صوت الجهاز» (تبويب/شاشة/صوت الكمبيوتر).
    final showPhoneAudio = _client.supportsDeviceShare && !_client.usesWindowsDirectAudio;
    // «لوحة التحكم» دائماً موجودة بالقائمة (مو بس لمن أدخل بلون).
    // ⚠️ مو Route: الكيبورد يبقى مفتوح والخيارات تطلع فوك شريط الكتابة.
    final picked = await showRefPopupKeepingFocus<String>(
      context: context,
      anchor: anchor,
      align: RefMenuAlign.start,
      preferAbove: true,
      gap: 6.5,
      fadeIn: const Duration(milliseconds: 150),
      fadeOut: const Duration(milliseconds: 200),
      builder: (menuContext, close) => roomAttachMenuCard(
        onPick: close,
        cameraOn: _client.camera.isOn,
        imagesEnabled: _client.roomSettings['allowImages'] != false,
        showPhoneAudio: showPhoneAudio,
        phoneAudioSharing: _client.phoneAudioSharing,
        showEphemeral: true,
      ),
    );
    if (!mounted || picked == null) return;
    _showComposerActions(picked);
  }

  /// الموقوف: أيقونة رمادية باهتة وما تنضغط (مثل المرجع).
  static const ColorFilter _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  Widget _stoppedLook(bool stopped, Widget child) => stopped
      ? IgnorePointer(
          child: Opacity(
            opacity: 0.5,
            child: ColorFiltered(colorFilter: _greyscale, child: child),
          ),
        )
      : child;

  /// «من اسوي مشاركة يظهر شريط انصّي المشاركة أو أعلّيها ويصير فوك اكتب
  /// رسالة بحافة الشريط»: يطلع بس وانت مشارك، والمستوى يتطبق عند الكل.
  Widget _shareVolumeBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: const Color(0xFFB8B8B8), width: 1),
          boxShadow: const [
            BoxShadow(color: Color(0x1F000000), blurRadius: 2.5, offset: Offset(0, 1)),
          ],
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: _client.shareVolume,
          builder: (context, level, _) {
            final percent = (level * 100).round();
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Icon(
                    level <= 0.001
                        ? Icons.volume_off_rounded
                        : (level < 0.6 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
                    size: 20,
                    color: const Color(0xFF4B5563),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      ),
                      child: Slider(
                        value: level.clamp(0.0, 1.0).toDouble(),
                        min: 0,
                        max: 1,
                        divisions: 20,
                        onChanged: (value) => _client.setShareVolume(value),
                        onChangeEnd: (value) => _client.setShareVolume(value, done: true),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: roohDesktop ? 86 : 64,
                    child: Text(
                      // الحاسبة: صوت البرامج كله (الاغاني واليوتيوب) — مو «مشاركة».
                      roohDesktop ? 'صوت الحاسبة $percent%' : 'المشاركة $percent%',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF374151),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _bottomBar({bool desktop = false}) {
    // مضغوط إذا المايك شغّال عندي، أو السيرفر صعّدني (بالدور/مشترك).
    final on =
        (_client.micOn && _client.microphoneReady) || _client.onMicByServer;
    // «من يوقفوني ما أكدر أكتب ولا أدوس سمايل ولا المايك» — مثل المرجع:
    // المربع يكتب «تم ايقافك» والأزرار رمادية ما تنضغط.
    // الإيقاف حسب النوع: الرسائل العامة تقفل الكتابة/السمايل/الإرسال،
    // والتحدث يقفل المايك.
    final stopped = _client.stoppedChat;
    // إذا المايك مسكّر للأعضاء (لا أحد / الرتب فقط / المسجلين) واني ما
    // يحقلي: زر المايك رمادي وما ينضغط، والسيرفر ينزلني ويلغي إيدي.
    final talkStopped = _client.stoppedTalk || !_client.canTalkByPolicy;
    if (stopped && _emojiOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _emojiOpen) setState(() => _emojiOpen = false);
      });
    }
    if (stopped && _chatFocus.hasFocus) _chatFocus.unfocus();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          // الأيقونات تبقى بالأسفل لما مربع الكتابة يكبر لعدة أسطر.
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // الحاسبة: المايك صار تحت الأعضاء («تحدث»).
            if (!desktop) _stoppedLook(talkStopped, GestureDetector(
              onTap: _toggleMic,
              child: RoomPressFx(
                // المايك شغّال: مربع فاتح ثابت خلف الأيقونة مثل المرجع.
                active: on && !talkStopped,
                child: SizedBox(
                  width: roomComposerControlWidth,
                  height: roomComposerControlHeight,
                  child: Center(
                    child: Tooltip(
                      message: on ? 'كتم المايك' : 'تشغيل المايك',
                      // أيقونة المرجع للمايك بشريط الكتابة.
                      child: Image.asset(
                        'assets/reference_icons/talkx.png',
                        width: roomComposerActionIconSize,
                        height: roomComposerActionIconSize,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
                ),
              ),
            )),
            const SizedBox(width: 5),
            Tooltip(
              message: 'المزيد',
              child: GestureDetector(
                onTap: () => unawaited(_openMorePopup()),
                child: const RoomPressFx(
                  child: SizedBox(
                    width: roomComposerControlWidth,
                    height: roomComposerControlHeight,
                    child: Center(
                      child: _RoomPngIcon(
                        'more',
                        size: roomComposerActionIconSize,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Container(
                // يبدأ بسطر واحد ويكبر مع الكتابة لحد 8 أسطر ثم يصير تمرير.
                constraints: const BoxConstraints(
                  minHeight: roomComposerFieldHeight,
                  maxHeight: 178,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFE9E9E9), Colors.white, Colors.white],
                    stops: [0, 0.32, 1],
                  ),
                  borderRadius: BorderRadius.circular(roomComposerFieldRadius),
                  border: Border.all(
                    color: const Color(0xFFB8B8B8),
                    width: roomComposerFieldBorderWidth,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 2.5,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _chatInput,
                  focusNode: _chatFocus,
                  // رمز السمايل (:1.) وحدة وحدة: ينمسح كله.
                  inputFormatters: [RoomEmojiCodeFormatter()],
                  enabled: !stopped,
                  readOnly: stopped,
                  textDirection: TextDirection.rtl,
                  // زر الكيبورد ينزل سطر جديد (↵)؛ الإرسال من زر الإرسال فقط.
                  // نسخة الويب: «انتر» يرسل الكلام على طول (طلب المستخدم).
                  // والحاسبة هم: «انتر» يرسل.
                  keyboardType: kIsWeb || desktop
                      ? TextInputType.text
                      : TextInputType.multiline,
                  textInputAction: kIsWeb || desktop
                      ? TextInputAction.send
                      : TextInputAction.newline,
                  onEditingComplete: kIsWeb || desktop ? _sendChat : null,
                  minLines: 1,
                  maxLines: 8,
                  textAlign: TextAlign.right,
                  // ⚠️ بلا setState بكل حرف: جان يعيد بناء الغرفة كلها مع كل
                  // ضغطة (تعليك وقت الكتابة). المربع يتحدث بنفسه.
                  onTap: () {
                    // مثل المرجع: الكيبورد ياخذ مكان السمايلات بلا قفزة.
                    if (_emojiOpen) _switchEmojiToKeyboard();
                  },
                  // الكيبورد يطلع بس من أدوس «اكتب رسالة». الضغط على العام
                  // أو أي مكان ثاني يفك التركيز، فلما تتسكر قائمة أو نافذة
                  // ما يرجع الكيبورد من كيفه.
                  onTapOutside: (_) {
                    if (desktop) return;
                    if (_chatFocus.hasFocus) _chatFocus.unfocus();
                  },
                  style: TextStyle(fontSize: 16, color: Color(_client.profileTextColor)),
                  decoration: InputDecoration(
                    hintText: stopped ? 'تم ايقافك' : 'اكتب رسالة',
                    hintStyle: const TextStyle(fontSize: 16, color: kTextFaint),
                    filled: false,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            // السمايل؛ ووقت ما تكون اللوحة مفتوحة يصير أيقونة كيبورد المرجع
            // (keyb) ترجّع الكيبورد.
            _stoppedLook(stopped, GestureDetector(
              onTap: _toggleEmojiKeyboard,
              child: RoomPressFx(
                child: SizedBox(
                  width: roomComposerControlWidth,
                  height: roomComposerControlHeight,
                  child: Center(
                    child: _emojiOpen && !desktop
                        ? Image.asset(
                            'assets/reference_icons/keyb.png',
                            width: roomComposerActionIconSize,
                            height: roomComposerActionIconSize,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                          )
                        : const _RoomPngIcon(
                            'emoji',
                            size: roomComposerActionIconSize,
                          ),
                  ),
                ),
              ),
            )),
            const SizedBox(width: 4),
            _stoppedLook(stopped, GestureDetector(
              onTap: _sendChat,
              child: const RoomPressFx(
                child: SizedBox(
                  width: roomComposerControlWidth,
                  height: roomComposerControlHeight,
                  child: Center(
                    child: _RoomPngIcon(
                      'send',
                      size: roomComposerActionIconSize,
                    ),
                  ),
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }
}

/// أيقونة الأعضاء وتحتها عدد المتواجدين (رقم صغير بكبسولة بيضاء).
class RoomMembersIcon extends StatelessWidget {
  const RoomMembersIcon({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: roomHeaderActionIconSize + 8,
      height: roomHeaderActionIconSize + 8,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          const _RoomPngIcon('users', size: roomHeaderActionIconSize),
          if (count > 0)
            Positioned(
              bottom: -3,
              child: MediaQuery.withNoTextScaling(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 15,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: activeRoomTheme.barColor,
                      width: 1,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x33000000), blurRadius: 2),
                    ],
                  ),
                  child: Text(
                    count > 999 ? '999+' : '$count',
                    style: const TextStyle(
                      fontSize: 10.5,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF222222),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// نفس لوحة سمايلات العام — تنستخدم بالخاص هم حتى تطلع نفسها بالضبط.
class RoomEmojiKeyboard extends StatelessWidget {
  const RoomEmojiKeyboard({
    super.key,
    required this.height,
    required this.onPick,
  });
  final double height;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) =>
      _EmojiKeyboard(height: height, onPick: onPick);
}

class _EmojiKeyboard extends StatefulWidget {
  const _EmojiKeyboard({required this.height, required this.onPick});

  /// نفس ارتفاع الكيبورد (مع شريط أزرار النظام تحت).
  final double height;
  final ValueChanged<String> onPick;

  @override
  State<_EmojiKeyboard> createState() => _EmojiKeyboardState();
}

/// لوحة السمايلات مثل فيديو المرجع: شريط رمادي بأيقونات التبويبات (الأخيرة،
/// الوجوه، الأيادي، القلوب، الأشياء، وبعدها مجموعات «كلاسيك» المتحركة: الوردة،
/// QQ، البرتقالية، الملصقات، الكبار) — المختارة ملوّنة والباقي رمادية —
/// وتحته شبكة على خلفية بيضاء. اللوحة تعرض صور ثابتة؛ المتحرك بالرسالة.
class _EmojiKeyboardState extends State<_EmojiKeyboard> {
  /// 0 = الأخيرة (الساعة)، 1..4 = مجموعات البرنامج، 5.. = مجموعات كلاسيك.
  late int _cat = _rememberedTab.clamp(0, _tabCount - 1);

  static const int _builtInTabs = 5;

  /* ═══ «من ارجع افتح قائمة الايقونات وين ما جنت» (v6.58.91) ═══
   * آخر تبويب يبقى محفوظ (بالجلسة وبعد ما يتسكر التطبيق)، ومكان التمرير
   * بكل تبويب يرجع مثل ما تركته. */
  static int _rememberedTab = 1;
  static bool _tabLoaded = false;
  final PageStorageBucket _scrollMemory = PageStorageBucket();
  static const String _tabPrefKey = 'rooh.emoji.tab';

  /// يقرا آخر تبويب من الذاكرة مرة وحدة (من main، قبل أول فتح للوحة).
  static Future<void> preloadRememberedTab() async {
    if (_tabLoaded) return;
    _tabLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_tabPrefKey);
      if (saved != null) _rememberedTab = saved;
    } catch (_) {}
  }

  static void _rememberTab(int tab) {
    if (_rememberedTab == tab) return;
    _rememberedTab = tab;
    unawaited(
      SharedPreferences.getInstance()
          .then((prefs) => prefs.setInt(_tabPrefKey, tab))
          .catchError((_) => false),
    );
  }

  /* «تسوي سحب تنقل بين سمايلات يمين ويسار»: الشبكات صفحات تنسحب بالإصبع،
   * والشريط فوك يتبعها. الضغط على تبويب ينقل فوراً بلا حركة. */
  late final PageController _pages = PageController(initialPage: _cat);

  int get _tabCount => _builtInTabs + roomSmileyGroups.length;

  RoomSmileyGroup? _groupOf(int tab) =>
      tab >= _builtInTabs ? roomSmileyGroups[tab - _builtInTabs] : null;

  List<int> _numbersOf(int tab) {
    if (tab == 0) return List<int>.of(roomRecentEmoji);
    final group = _groupOf(tab);
    if (group != null) return group.codes;
    final start = (tab - 1) * roomEmojiPerCategory + 1;
    return List<int>.generate(roomEmojiPerCategory, (i) => start + i);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _pick(int number) {
    if (!isRoomEmojiCode(number)) return;
    rememberRoomEmoji(number);
    _rememberTab(_cat);
    // مثل المرجع: السمايل ينكتب رمز «:رقم.» وينعرض صورة بالرسالة.
    widget.onPick(roomEmojiCode(number));
  }

  void _selectTab(int index) {
    if (index == _cat) return;
    setState(() => _cat = index);
    _rememberTab(index);
    if (_pages.hasClients) _pages.jumpToPage(index);
  }

  Widget _categoryButton(int index) {
    final selected = index == _cat;
    // أيقونات المرجع نفسها: emog1..10 ملوّنة، وemogNx رمادية.
    final asset =
        'assets/reference_icons/emog${index + 1}${selected ? '' : 'x'}.png';
    // عشر تبويبات تتقاسم عرض الشريط (مثل المرجع) بدل عرض ثابت يطلع برا.
    return Expanded(
      child: GestureDetector(
        onTap: () => _selectTab(index),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 46,
          child: Center(
            child: Image.asset(
              asset,
              width: 25,
              height: 25,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabGrid(int tab) {
    final numbers = _numbersOf(tab);
    if (numbers.isEmpty) {
      return const Center(
        child: Text(
          'ماكو وجوه مستخدمة بعد',
          style: TextStyle(fontSize: 13, color: Color(0xFF999999)),
        ),
      );
    }
    final columns = _groupOf(tab)?.columns ?? 8;
    // الكبار (٦ أعمدة) خانات أكبر؛ الباقي نفس شبكة البرنامج.
    final cellExtent = columns < 8 ? 62.0 : 48.0;
    final imageSize = columns < 8 ? 46.0 : 33.0;
    return GridView.builder(
      // مكان التمرير بكل تبويب ينحفظ (يرجع مثل ما تركته).
      key: PageStorageKey<String>('emoji-tab-$tab'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: cellExtent,
      ),
      itemCount: numbers.length,
      addAutomaticKeepAlives: false,
      itemBuilder: (_, i) {
        final number = numbers[i];
        return InkWell(
          onTap: () => _pick(number),
          borderRadius: BorderRadius.circular(6),
          child: Center(
            // صورة ثابتة باللوحة (المتحركة تظهر بالرسالة).
            child: Image.asset(
              roomEmojiPickerAsset(number),
              width: imageSize,
              height: imageSize,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final barColor = activeRoomTheme.contactBarColor;

    return Container(
      height: widget.height,
      color: const Color(0xFFFBFBFB),
      child: SafeArea(
        top: false,
        child: PageStorage(
          bucket: _scrollMemory,
          child: Column(
            children: [
              Container(
                height: 49,
                decoration: BoxDecoration(
                  color: barColor,
                  border: const Border(
                    top: BorderSide(color: Color(0xFFC8C8C8), width: 1),
                    bottom: BorderSide(color: Color(0xFFC8C8C8), width: 2),
                  ),
                ),
                padding: const EdgeInsets.only(left: 1),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      for (var i = 0; i < _tabCount; i++) _categoryButton(i),
                    ],
                  ),
                ),
              ),
              Expanded(
                // نفس اتجاه الشريط: السحب لليسار = التبويب اللي يمينه.
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: _tabCount,
                    onPageChanged: (index) {
                      if (index == _cat) return;
                      setState(() => _cat = index);
                      _rememberTab(index);
                    },
                    itemBuilder: (_, tab) => _tabGrid(tab),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final ValueNotifier<bool> roohMembersOpen = ValueNotifier<bool>(false);

/// الحاسبة «ايقاف النص» (الصورة 50): العام ما ينزل تلقائياً للجديد لحد ما
/// ترجع تشغله (الجديد ينحسب على زر النزول).
final ValueNotifier<bool> desktopChatPaused = ValueNotifier<bool>(false);

/// الخط العريض بالدردشة — إعداد محلي لجهازي (من «اعدادات الواجهة»).
final ValueNotifier<bool> roohChatBold = ValueNotifier<bool>(false);

class _ChatCard extends StatefulWidget {
  const _ChatCard({required this.localTextSize, required this.backgroundColor, required this.onWelcome});
  final ValueChanged<String> onWelcome;
  final double localTextSize;
  final Color backgroundColor;
  @override
  State<_ChatCard> createState() => _ChatCardState();
}

class _ChatCardState extends State<_ChatCard>
    with RouteCoverAwareState<_ChatCard> {
  // آخر رسالة تبقى ثابتة فوك شريط الكتابة وقت طلوع/نزول الكيبورد (بلا رجفة).
  late final BottomPinnedScrollController _scroll =
      BottomPinnedScrollController(
        pinned: () =>
            _atBottom && !_userDragging && !desktopChatPaused.value,
      );
  int _seen = -1;
  int _unreadBelow = 0;
  bool _atBottom = true;
  String _musicStructure = '';

  /* ═══════════ التمرير التلقائي بالعام ═══════════
   * المستخدم: «مرات الرسايل يلي يدزون ما تظهر إلا أدوس زر النزول رغم
   * اني ما صاعد». الأسباب:
   *  • كنّا نعتبره «صاعد» بأي حركة — حتى حركة التمرير التلقائي نفسها لما
   *    توصل رسالة طويلة/صورة، أو لما الكيبورد يصغّر القائمة.
   *  • القائمة توقف عند حد معيّن، فعدد الرسائل يثبت ونفكّر ماكو جديد.
   * هسه «صاعد» بس إذا المستخدم بإصبعه سحب لفوك، والجديد نعرفه من
   * آخر رسالة مو من العدد. */
  bool _userDragging = false;
  String _lastMessageKey = '';

  String _chatTailKey(VoiceClient? client) {
    final chat = client?.chat;
    if (chat == null || chat.isEmpty) return '';
    // مو بالمعرّف: رسالتي المحلية تتبدّل برسالة السيرفر (معرّف جديد) وما
    // نريدها تنحسب رسالة جديدة.
    final last = chat.last;
    return '${chat.length}:${last.from}:${last.text.hashCode}:${last.kind}';
  }

  bool _onChatScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if ((notification is ScrollStartNotification &&
            notification.dragDetails != null) ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null)) {
      _userDragging = true;
      // سحب لفوك = يريد يقرا — نوقف النزول التلقائي فوراً.
      if (notification is ScrollUpdateNotification &&
          (notification.scrollDelta ?? 0) < -2 &&
          _atBottom) {
        setState(() => _atBottom = false);
      }
    } else if (roohDesktop && notification is ScrollUpdateNotification) {
      /* 6.59.81 «بالحاسبة اصعد لفوك اقرا وفوراً يرجع ينزل»: عجلة الماوس
       * وسحب الشريط ما إلهن dragDetails، فجان البرنامج يحسبك بعدك بالآخر
       * وينزّلك ويا كل رسالة. هسه أي صعود (والنزول البرمجي دائماً لتحت)
       * يوقف النزول التلقائي ويبين زر «آخر الرسائل»، ولمن ترجع للآخر
       * بالعجلة يرجع يتابع. */
      final delta = notification.scrollDelta ?? 0;
      if (delta < -1 && _atBottom) {
        setState(() => _atBottom = false);
      } else if (delta > 0 && !_atBottom) {
        _onScroll(userFinished: true);
      }
    } else if (notification is ScrollEndNotification) {
      final wasUser = _userDragging;
      _userDragging = false;
      if (wasUser) _onScroll(userFinished: true);
    }
    return false;
  }

  double _lastViewport = 0;

  bool _onChatMetrics(ScrollMetricsNotification notification) {
    // بس لما الكيبورد يفتح/يسد (يتغيّر ارتفاع القائمة) — مو مع كل تقدير
    // لحجم الرسائل وهو يصعد، حتى ما يرجّعه جوه وهو يقرا («مكاعد يصعد»).
    final viewport = notification.metrics.viewportDimension;
    final changed = (viewport - _lastViewport).abs() > 1;
    _lastViewport = viewport;
    if (changed && _atBottom && !_userDragging) {
      _scrollToBottom(animate: false);
    }
    return false;
  }

  void _onScroll({bool userFinished = false}) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final atBottom = position.maxScrollExtent - position.pixels < 90;
    // حركة برمجية (تمرير تلقائي/كيبورد) ما تخلّيه «صاعد» — بس إصبعه.
    final userDriven = userFinished || _userDragging;
    if (!atBottom && !userDriven) return;
    if (atBottom == _atBottom && !(atBottom && _unreadBelow != 0)) return;
    if (!mounted) return;
    setState(() {
      _atBottom = atBottom;
      if (atBottom) _unreadBelow = 0;
    });
  }

  String get _musicKey =>
      '${RoomMusic.i.currentId}:${RoomMusic.i.playing}:${RoomMusic.i.loading}:${RoomMusic.i.byDevice}';

  void _onMusicChange() {
    final next = _musicKey;
    if (next == _musicStructure) return;
    _musicStructure = next;
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _seen = roohClient?.chat.length ?? 0;
    _lastMessageKey = _chatTailKey(roohClient);
    _scroll.addListener(_onScroll);
    _scrollToBottom(animate: false);
    _chatSignature = _visibleChatSignature(roohClient);
    roohClient?.addListener(_onChange);
    roohClient?.publicChatUpdates.addListener(_onChange);
    ignoredRoomMemberKeys.addListener(_onIgnoredChange);
    chatOldTextDesign.addListener(_onDesignChange);
    roohChatBold.addListener(_onDesignChange);
    _musicStructure = _musicKey;
    RoomMusic.i.addListener(_onMusicChange);
    desktopChatPaused.addListener(_onPausedChange);
  }

  /// رجّع «تشغيل النص»: ينزل لآخر رسالة.
  void _onPausedChange() {
    if (desktopChatPaused.value || !mounted) return;
    _atBottom = true;
    _unreadBelow = 0;
    setState(() {});
    _scrollToBottom(animate: false);
  }

  @override
  void dispose() {
    desktopChatPaused.removeListener(_onPausedChange);
    roohClient?.removeListener(_onChange);
    roohClient?.publicChatUpdates.removeListener(_onChange);
    ignoredRoomMemberKeys.removeListener(_onIgnoredChange);
    roohChatBold.removeListener(_onDesignChange);
    chatOldTextDesign.removeListener(_onDesignChange);
    RoomMusic.i.removeListener(_onMusicChange);
    _bottomSettleTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onDesignChange() {
    if (mounted) setState(() {});
  }

  bool get _hasActiveRoomMusic =>
      RoomMusic.i.currentId != null &&
      (RoomMusic.i.playing || RoomMusic.i.loading);

  /* ═══ «تعليك العام داحسة نفس ديتحدث» ═══
   * قبل: العام ينبني كله (كل الرسائل الظاهرة تنحسب من جديد) ويه أي تحديث
   * من السيرفر — مين ديحجي، المايك، الحاضرين… حتى لو ماكو رسالة جديدة.
   * هسه ينبني بس إذا تغيّر شي يبين بالعام: الرسائل (القائمة تتبدّل ويه أي
   * تغيير)، الترحيب، اسمي، أو شكل الأعضاء (الاسم/اللون/الصورة). */
  String _chatSignature = '';
  Expando<_CachedBubble> _bubbleCache = Expando<_CachedBubble>('roomBubble');
  String _bubbleStyle = '';

  /// شكل صاحب الرسالة (واللي مذكورين بيها) — إذا تغيّر الرسالة تنبني.
  static int _bubbleLook(ChatMessage message, VoiceClient client) {
    if (message.system) return 0;
    final sender = client.memberById(message.from);
    var look = sender == null ? 0 : chatMemberLookHash(sender);
    for (final id in message.mentions) {
      final mentioned = client.memberByDevice(id);
      if (mentioned != null) look = Object.hash(look, mentioned.name);
    }
    return look;
  }

  List<Member>? _lastRoster;
  int _lookHash = 0;

  String _visibleChatSignature(VoiceClient? client) {
    if (client == null) return '';
    if (!identical(_lastRoster, client.members)) {
      _lastRoster = client.members;
      _lookHash = chatMembersLookHash(client.members);
    }
    return [
      client.chatRevision,
      client.welcomeCleared,
      client.roomWelcome,
      client.myName,
      client.selfId,
      client.selfDeviceId,
      _lookHash,
    ].join('§');
  }

  /// تجاهل/الغاء تجاهل: نفس الرسائل بس الظاهر منها يتغيّر.
  void _onIgnoredChange() {
    if (mounted) setState(() {});
  }

  void _onChange() {
    final signature = _visibleChatSignature(roohClient);
    if (signature == _chatSignature) return;
    _chatSignature = signature;
    final count = roohClient?.chat.length ?? 0;
    final tail = _chatTailKey(roohClient);
    final newMessage = tail != _lastMessageKey;
    _lastMessageKey = tail;
    var added = count - _seen;
    if (newMessage && added <= 0 && count > 0) added = 1;
    _seen = count;
    // رسالتي أنا: تنزل فوراً لآخر القائمة بلا حركة ثقيلة.
    final chat = roohClient?.chat;
    final mine = newMessage &&
        chat != null &&
        chat.isNotEmpty &&
        chat.last.from != null &&
        chat.last.from == roohClient?.selfId;
    if (mine) {
      _atBottom = true;
      _unreadBelow = 0;
      if (routeCovered) {
        _bottomOnUncover = true;
        refreshUnlessCovered();
        return;
      }
      if (mounted) setState(() {});
      _scrollToBottom(animate: false);
      return;
    }
    // إذا المستخدم صاعد يقرأ رسائل قديمة ما ننزّله؛ نعدّ الجديد على زر النزول.
    final stayUp =
        newMessage && (!_atBottom || desktopChatPaused.value) && added > 0;
    if (stayUp) _unreadBelow += added;
    if (count == 0) _unreadBelow = 0;
    // العام مخفي تحت الخاص: ما نعيد بناءه مع كل تحديث؛ لمن يرجع يبين
    // ينبني مرة وحدة وينزل لآخر رسالة إذا جان بالآخر.
    if (routeCovered) {
      if (newMessage && !stayUp) _bottomOnUncover = true;
      refreshUnlessCovered();
      return;
    }
    if (mounted) setState(() {});
    if (newMessage && !stayUp) _scrollToBottom(animate: false);
  }

  /// وصلت رسائل والعام مخفي (وانت بآخره): ننزل لآخر رسالة لمن يرجع يبين.
  bool _bottomOnUncover = false;

  @override
  void didUncoverStale() {
    if (!_bottomOnUncover) return;
    _bottomOnUncover = false;
    if (_atBottom && !_userDragging) _scrollToBottom(animate: false);
  }

  Future<void> _welcomeMenu(Rect? rect, Offset? position, String welcome) async {
    // مثل المرجع: الترحيب يصير رمادي لحظة، والقائمة تطلع تحته وبنصّه.
    // اللي عنده صلاحية: نسخ، رسالة عامة، مسح النص، مسح النص للجميع.
    final client = roohClient;
    final canBroadcast = client?.canModerate ?? false;
    final canClearAll = canBroadcast &&
        client!.roomPermission('clear', legacyFallback: true);
    final picked = await showDarkChoiceMenu(
      context,
      [
        ('copy', 'نسخ'),
        if (canBroadcast) ('broadcast', 'رسالة عامة'),
        ('clear', 'مسح النص'),
        if (canClearAll) ('clear_all', 'مسح النص للجميع'),
      ],
      anchor: position,
      anchorRect: rect,
    );
    if (!mounted || picked == null) return;
    switch (picked) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: welcome));
      case 'clear':
        roohClient?.clearRoomChat();
      case 'clear_all':
        roohClient?.clearRoomChatForAll();
      case 'broadcast':
        final composed = await showRefComposeDialog(
          context,
          title: 'رسالة عامة',
          checkboxLabel: 'ارسال للمشرفين فقط',
        );
        if (composed != null) {
          roohClient?.sendBroadcast(composed.$1, moderatorsOnly: composed.$2);
        }
    }
  }

  /// طلب نزول واحد بكل إطار (حركة الكيبورد تطلبه ٢٠ مرة بالثانية) وفحص
  /// أخير واحد بعد ما يهدأ — بدل مؤقت جديد مع كل طلب.
  bool _bottomJumpQueued = false;
  Timer? _bottomSettleTimer;

  void _scrollToBottom({bool animate = true}) {
    if (_bottomJumpQueued) return;
    _bottomJumpQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bottomJumpQueued = false;
      if (!mounted || !_scroll.hasClients) return;
      if (_userDragging || !_atBottom || routeCovered) return;
      final target = _scroll.position.maxScrollExtent;
      final current = _scroll.position.pixels;
      final gap = target - current;
      if (gap.abs() < 1) return;
      if (!animate || gap.abs() > 500) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }
      // الصور/الرسائل الطويلة تكمل قياسها بالإطار اللي بعده — نتأكد مرة
      // ثانية إنه وصل للآخر.
      _bottomSettleTimer?.cancel();
      _bottomSettleTimer = Timer(const Duration(milliseconds: 180), () {
        if (!mounted || !_scroll.hasClients || _userDragging) return;
        if (!_atBottom) return;
        if (_scroll.position.userScrollDirection != ScrollDirection.idle) {
          return;
        }
        final end = _scroll.position.maxScrollExtent;
        if (end - _scroll.position.pixels > 2) _scroll.jumpTo(end);
      });
    });
  }

  /* ═══ العام بالحاسبة — مثل لقانا (v6.59.68) ═══
   * «إذا اكو محادثات ومن أصعد لفوك يطلع شريط هيج، ومن تجي رسائل جديدة
   * يظهر هيج»: شريط رمادي غامق نحيف على حافة العام (جهة الأعضاء) يبين لمن
   * تصعد للرسائل القديمة، وزر أزرق «آخر الرسائل ⌄» تحت يمين يرجّعك لآخر
   * رسالة (ويا عدد الجديدة إذا وصلت). */
  Widget _chatScrollbar(Widget list) {
    if (!roohDesktop) return list;
    return RawScrollbar(
      controller: _scroll,
      thumbVisibility: !_atBottom,
      interactive: true,
      thickness: 7,
      radius: const Radius.circular(3),
      thumbColor: const Color(0xFF8C8C8C),
      scrollbarOrientation: ScrollbarOrientation.left,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: list,
      ),
    );
  }

  Widget _desktopJumpButton() => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: () {
        setState(() {
          _unreadBelow = 0;
          _atBottom = true;
        });
        _scrollToBottom();
      },
      child: Container(
        height: 30,
        padding: const EdgeInsets.only(left: 6, right: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF8FBFE3), Color(0xFF6FA6D2)],
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF5A8FBF)),
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
          ],
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _unreadBelow > 0
                    ? 'آخر الرسائل ($_unreadBelow)'
                    : 'آخر الرسائل',
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final client = roohClient;
    if (client == null) return const SizedBox.shrink();
    final messages = ignoredRoomMemberKeys.value.isEmpty ? client.chat : client.chat
        .where((message) {
          final senderId = message.from;
          if (senderId == null || senderId.isEmpty) return true;
          if (ignoredRoomMemberKeys.value.contains(senderId)) return false;
          final sender = client.memberById(senderId);
          return sender == null || !isRoomMemberIgnored(sender);
        })
        .toList(growable: false);
    // «%NAME%» بالترحيب: كل واحد يشوف اسمه هو بمكانها.
    final welcome = client.welcomeCleared
        ? ''
        : roomWelcomeForViewer(client.roomWelcome, client.myName).trim();
    final hasWelcome = welcome.isNotEmpty;
    final welcomeCount = hasWelcome ? 1 : 0;
    final itemCount = messages.length + welcomeCount;
    final bubbleDesign = !chatOldTextDesign.value;
    /* الرسائل اللي انبنت تبقى محفوظة (مثل الخاص): مع أي إعادة بناء الرسالة
     * القديمة ترجع نفس الويدجت بلا ما تنحسب من جديد — بس الجديدة تنبني.
     * كلها تتصفّر إذا تغيّر الخط/العريض/التصميم/اللون/اللغة، والرسالة
     * لحالها تنبني إذا تغيّر شكل صاحبها (الاسم/اللون/الصورة/الملف) — دخول
     * وطلعة غيره ما يعيد بناء رسائل الباقين. */
    final bubbleStyle = [
      widget.localTextSize,
      bubbleDesign,
      roohChatBold.value,
      identityHashCode(activeRoomTheme),
      roohLanguage.value,
      MediaQuery.textScalerOf(context).scale(17),
      widget.backgroundColor.toARGB32(),
      client.roomSettings['smileysDisabled'] == true,
    ].join('§');
    if (bubbleStyle != _bubbleStyle) {
      _bubbleStyle = bubbleStyle;
      _bubbleCache = Expando<_CachedBubble>('roomBubble');
    }
    final body = Column(
      children: [
        if (_hasActiveRoomMusic && RoomMusic.i.byDevice == client.selfDeviceId)
          _RoomMusicNowPlaying(
            client: client,
            backgroundColor: widget.backgroundColor,
          ),
        Expanded(
          child: itemCount == 0
              ? (bubbleDesign ? const SizedBox.expand() : const _EmptyChat())
              : NotificationListener<ScrollMetricsNotification>(
                  onNotification: _onChatMetrics,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onChatScrollNotification,
                    child: _chatScrollbar(ListView.builder(
                  controller: _scroll,
                  padding: bubbleDesign
                      ? const EdgeInsets.symmetric(vertical: 4)
                      : EdgeInsets.zero,
                  itemCount: itemCount,
                  addAutomaticKeepAlives: false,
                  addRepaintBoundaries: true,
                  itemBuilder: (context, index) {
                    if (hasWelcome && index == 0) {
                      // ضغطة على الترحيب: «نسخ» و«مسح النص» (مثل المرجع).
                      return RefPressableRow(
                        onTap: (rect, position) => unawaited(
                          _welcomeMenu(rect, position, welcome),
                        ),
                        child: _RoomWelcomeMessage(
                          text: welcome,
                          backgroundColor: widget.backgroundColor,
                          bubble: bubbleDesign,
                          textSize: widget.localTextSize,
                        ),
                      );
                    }
                    final message = messages[index - welcomeCount];
                    final look = _bubbleLook(message, client);
                    final cached = _bubbleCache[message];
                    if (cached != null && cached.look == look) {
                      return cached.widget;
                    }
                    final built = _MessageBubble(
                      onWelcome: widget.onWelcome,
                      message: message,
                      localTextSize: widget.localTextSize,
                      backgroundColor: widget.backgroundColor,
                      bubble: bubbleDesign,
                    );
                    _bubbleCache[message] = _CachedBubble(look, built);
                    return built;
                  },
                )),
                  ),
                ),
        ),
      ],
    );
    final content = Stack(
      children: [
        Positioned.fill(child: body),
        if (roohDesktop && !_atBottom && itemCount > 0)
          Positioned(
            right: 10,
            bottom: 8,
            child: _desktopJumpButton(),
          )
        else if (!_atBottom && itemCount > 0)
          Positioned(
            right: 6,
            bottom: 8,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _unreadBelow = 0;
                  _atBottom = true;
                });
                _scrollToBottom();
              },
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF5FD0C0),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF3FA596)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                    if (_unreadBelow > 0) ...[
                      const SizedBox(width: 2),
                      Text(
                        '$_unreadBelow',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
    return roomChatBackground(context, bubbleDesign, widget.backgroundColor, content);
  }
}

Widget roomChatBackground(BuildContext context, bool bubbleDesign, Color backgroundColor, Widget content) {
  if (!bubbleDesign || roohDesktop) {
    return ColoredBox(color: backgroundColor, child: content);
  }
  // التصميم الجديد: خلفية الروم المزخرفة بلون الغرفة والرسائل فقاعات فوقها.
  final fixedBackgroundHeight = MediaQuery.sizeOf(context).height;
  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: activeRoomTheme.pageColor),
      // خلفية الروم ثابتة: حجمها على طول الشاشة الكامل، فلما الكيبورد
      // يفتح/يسد ما تصعد وتنزل — بس ينقص الجزء الظاهر منها من جوه.
      ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: fixedBackgroundHeight,
          maxHeight: fixedBackgroundHeight,
          child: Image.asset(
            roomBackgroundAssetFor(activeRoomTheme.barColor),
            fit: BoxFit.cover,
            width: double.infinity,
            height: fixedBackgroundHeight,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
      content,
    ],
  );
}

class _RoomMusicNowPlaying extends StatefulWidget {
  const _RoomMusicNowPlaying({
    required this.client,
    required this.backgroundColor,
  });

  final VoiceClient client;
  final Color backgroundColor;

  @override
  State<_RoomMusicNowPlaying> createState() => _RoomMusicNowPlayingState();
}

class _RoomMusicNowPlayingState extends State<_RoomMusicNowPlaying> {
  List<Map<String, dynamic>> _tracks = <Map<String, dynamic>>[];

  VoiceClient get client => widget.client;
  Color get backgroundColor => widget.backgroundColor;

  @override
  void initState() {
    super.initState();
    RoomMusic.i.addListener(_onPlaybackProgress);
    unawaited(_loadTracks());
  }

  void _onPlaybackProgress() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    RoomMusic.i.removeListener(_onPlaybackProgress);
    super.dispose();
  }

  Future<void> _loadTracks() async {
    try {
      final tracks = await fetchRoomMusicTracks(client);
      if (mounted) setState(() => _tracks = tracks);
    } catch (_) {}
  }

  void _playAdjacentTrack(int direction) {
    final index = adjacentMusicTrackIndex(
      _tracks,
      currentId: RoomMusic.i.currentId,
      direction: direction,
    );
    if (index < 0) return;
    final id = (_tracks[index]['id'] ?? '').toString();
    if (id.isNotEmpty) client.musicPlay(id);
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final music = RoomMusic.i;
    final canControl =
        music.byDevice.isNotEmpty &&
        music.byDevice == client.selfDeviceId &&
        client.micOn;
    final progress = music.progress.clamp(0.0, 1.0).toDouble();
    final volume = music.volume.clamp(0.0, 1.0).toDouble();
    final cardColor = Color.lerp(
      backgroundColor,
      const Color(0xFFE8F5E9),
      0.72,
    )!;

    return Container(
      margin: const EdgeInsets.fromLTRB(3, 3, 3, 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: cardColor,
        border: Border.all(color: const Color(0xFF9AC7A1), width: 1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.graphic_eq_rounded,
                color: Color(0xFF288443),
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      music.title.isEmpty ? 'أغنية مشغّلة' : music.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF15251A),
                      ),
                    ),
                    Text(
                      music.loading
                          ? 'جاري تجهيزها للروم…'
                          : 'يشغّلها ${music.by} — يسمعها أهل الغرفة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF53695A),
                      ),
                    ),
                  ],
                ),
              ),
              if (canControl)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'الأغنية السابقة',
                        onPressed: _tracks.isEmpty
                            ? null
                            : () => _playAdjacentTrack(-1),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 34,
                        ),
                        icon: const Icon(
                          Icons.skip_previous_rounded,
                          color: Color(0xFF53695A),
                          size: 21,
                        ),
                      ),
                      IconButton(
                        tooltip: 'الأغنية التالية',
                        onPressed: _tracks.isEmpty
                            ? null
                            : () => _playAdjacentTrack(1),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 34,
                        ),
                        icon: const Icon(
                          Icons.skip_next_rounded,
                          color: Color(0xFF53695A),
                          size: 21,
                        ),
                      ),
                      IconButton(
                        tooltip: 'إيقاف الأغنية للجميع',
                        onPressed: client.musicStop,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 34,
                        ),
                        icon: const Icon(
                          Icons.stop_circle_rounded,
                          color: Color(0xFFD32F2F),
                          size: 23,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (music.total > Duration.zero) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: const Color(0xFFBDCFBF),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF288443),
              ),
            ),
            const SizedBox(height: 2),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    RoomMusic.fmt(music.position),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF53695A),
                    ),
                  ),
                  Text(
                    RoomMusic.fmt(music.total),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF53695A),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (canControl)
            Directionality(
              textDirection: roohUiDirection,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'خفض مستوى الصوت للجميع',
                    onPressed: () => client.musicVolume(volume - 0.05),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 30,
                    ),
                    icon: const Icon(
                      Icons.volume_down_rounded,
                      color: Color(0xFF53695A),
                      size: 20,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 13,
                        ),
                      ),
                      child: Slider(
                        value: volume,
                        min: 0,
                        max: 1,
                        activeColor: const Color(0xFF288443),
                        inactiveColor: const Color(0xFFBDCFBF),
                        onChanged: (value) => unawaited(music.setVolume(value)),
                        onChangeEnd: client.musicVolume,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'رفع مستوى الصوت للجميع',
                    onPressed: () => client.musicVolume(volume + 0.05),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 30,
                    ),
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      color: Color(0xFF53695A),
                      size: 20,
                    ),
                  ),
                ],
              ),
            )
          else
            const Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                'مستوى الصوت يتحكم به مشغّل الأغنية',
                style: TextStyle(fontSize: 10, color: Color(0xFF53695A)),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoomWelcomeMessage extends StatelessWidget {
  const _RoomWelcomeMessage({
    required this.text,
    required this.backgroundColor,
    this.bubble = false,
    this.textSize = kDesktopChatBaseTextSize,
  });

  final String text;
  final Color backgroundColor;
  final bool bubble;

  /// حجم خط العام — بالحاسبة الترحيب يكبر وياه.
  final double textSize;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (bubble) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(56, 8, 56, 8),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: roohDesktop ? backgroundColor : Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.topCenter,
          child: Text(
            text,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: roomWelcomeTextFontSize,
              height: 1.6,
              color: activeRoomTheme.chatTextColor ?? const Color(0xFF111111),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      // الترحيب القصير يطلع مربع صغير مثل المرجع (≈80) — قبل كان أقل شي
      // 162 فيطلع فراغ كبير تحته. الحاسبة (الصورة 44): على قد الكلام.
      constraints: BoxConstraints(minHeight: roohDesktop ? 0 : 80),
      padding: roohDesktop
          ? const EdgeInsets.fromLTRB(12, 5, 12, 12)
          : const EdgeInsets.fromLTRB(12, 7, 12, 28),
      decoration: BoxDecoration(
        color: backgroundColor,
        // خط يسار متصل بخطوط الرسائل (بلا زاوية مقطوعة)؛ الفاصل تحت بظل خفيف.
        border: Border(
          left: BorderSide(
            color: roohDesktop ? const Color(0xFF5E5E5E) : const Color(0xFF8A8A8A),
            width: roohDesktop ? 4 : 2.5,
          ),
        ),
        boxShadow: const [
          BoxShadow(color: Color(roomChatDividerArgb), offset: Offset(0, 0.9)),
        ],
      ),
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: roohDesktop
                  ? 13 * desktopChatZoom(textSize)
                  : roomWelcomeTextFontSize,
              height: 1.45,
              color: activeRoomTheme.chatTextColor ?? const Color(0xFF000000),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// ذيل فقاعة الرسالة: مثلث أبيض صغير يطلع من الزاوية العليا اليسرى.
class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter([this.color = Colors.white]);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(-9, 0)
      ..lineTo(8, 0)
      ..lineTo(0, 11)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) => oldDelegate.color != color;
}

/// نافذة «...» فوك شريط الكتابة (العام والخاص نفس الشي): «ارسال صورة»
/// (من المعرض / التقاط صورة) و«كاميرا»، و«مشاركة صوت الهاتف» لمن المايك
/// شغّال، و«لوحة التحكم». [onPick] ياخذ: image / snapshot / camera /
/// phone-audio / console.
Widget roomAttachMenuCard({
  required void Function(String? action) onPick,
  required bool cameraOn,
  required bool showPhoneAudio,
  required bool phoneAudioSharing,
  bool imagesEnabled = true,
  bool showConsole = true,
  bool showEphemeral = false,
}) {
  // المتصفح: صوت التبويب/الشاشة/الكمبيوتر بدل «صوت الهاتف».
  const shareWhat = 'صوت الجهاز';
  return Material(
    color: Colors.white,
    elevation: 6,
    shadowColor: Colors.black,
    surfaceTintColor: Colors.transparent,
    borderRadius: BorderRadius.circular(2),
    // عرضها على قد المربعين (مو بعرض الشاشة).
    child: IntrinsicWidth(
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _attachTile(
                    title: 'ارسال صورة',
                    width: 124,
                    children: [
                      _attachIcon(
                        'photo_gallery',
                        'من المعرض',
                        imagesEnabled ? () => onPick('image') : null,
                      ),
                      _attachIcon(
                        'camera',
                        'التقاط صورة',
                        imagesEnabled ? () => onPick('snapshot') : null,
                      ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  _attachTile(
                    title: 'كاميرا',
                    width: 84,
                    children: [
                      _attachIcon(
                        'camera_video',
                        cameraOn ? 'إغلاق الكاميرا' : 'فتح الكاميرا',
                        () => onPick('camera'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // «صورة مؤقتة» (تدمير ذاتي) — بالعام بس.
            if (showEphemeral)
              _moreExtraRow(
                'صورة مؤقتة (تدمير ذاتي)',
                Icons.local_fire_department_rounded,
                imagesEnabled ? () => onPick('ephemeral') : null,
              ),
            if (showPhoneAudio)
              _moreExtraRow(
                phoneAudioSharing
                    ? 'إيقاف مشاركة $shareWhat'
                    : 'مشاركة $shareWhat',
                phoneAudioSharing
                    ? Icons.volume_off_rounded
                    : Icons.volume_up_rounded,
                () => onPick('phone-audio'),
              ),
            if (showConsole)
              _moreExtraRow(
                'لوحة التحكم',
                Icons.admin_panel_settings_outlined,
                () => onPick('console'),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget _moreExtraRow(String label, IconData icon, VoidCallback? onTap) =>
    Opacity(opacity: onTap == null ? 0.4 : 1, child: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: const Color(0xFFF6F6F6),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 40,
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                const SizedBox(width: 10),
                Icon(icon, size: 19, color: const Color(0xFF333333)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: Color(0xFF111111),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    ));

/// «قوة لون الخلفية: شفافة أو قوية» — 100 = الخلفية بقوتها، وكل ما تنزل
/// تنضاف طبقة بيضاء فوكها (76 = شكلها القديم).
ColorFilter roomCardBackgroundFilter(int strength) => ColorFilter.mode(
  Colors.white.withValues(alpha: (100 - strength.clamp(10, 100)) / 100),
  BlendMode.srcOver,
);

Widget roomMutedIcon(bool muted, Widget child) => muted
    ? ColorFiltered(colorFilter: const ColorFilter.mode(Colors.grey, BlendMode.srcIn), child: child)
    : child;

Widget _attachTile({
  required String title,
  required double width,
  required List<Widget> children,
}) => Container(
  width: width,
  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
  color: const Color(0xFFF6F6F6),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: Color(0xFF111111),
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: children),
    ],
  ),
);

Widget _attachIcon(String icon, String tooltip, VoidCallback? onTap) =>
    Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: roomMutedIcon(onTap == null, _RoomPngIcon(icon, size: roomMediaActionIconSize)),
        ),
      ),
    );

/// صور الدردشة تنفك من base64 مرة وحدة فقط؛ فكّها مع كل إعادة رسم كان
/// يسبب تقطيعاً بالتمرير لما تكثر الصور.
final Map<String, Uint8List> _chatImageCache = <String, Uint8List>{};

/// يحفظ صورة عام وصلت بطلب منفصل (نفس ذاكرة الصور المفكوكة).
Uint8List rememberRoomChatImage(String id, Uint8List bytes) {
  _chatImageCache.remove(id);
  _chatImageCache[id] = bytes;
  while (_chatImageCache.length > 40) {
    _chatImageCache.remove(_chatImageCache.keys.first);
  }
  return bytes;
}

Uint8List roomChatImageBytes(String id, String encoded) {
  final key = id.isEmpty ? '${encoded.length}:${encoded.hashCode}' : id;
  final cached = _chatImageCache.remove(key);
  if (cached != null) {
    _chatImageCache[key] = cached;
    return cached;
  }
  Uint8List bytes;
  try {
    bytes = base64Decode(encoded);
  } catch (_) {
    bytes = Uint8List(0);
  }
  _chatImageCache[key] = bytes;
  while (_chatImageCache.length > 40) {
    _chatImageCache.remove(_chatImageCache.keys.first);
  }
  return bytes;
}

// تأثير الضغط لأيقونات شريط الكتابة صار RoomPressFx (press_fx.dart) —
// نفسه بالعام والخاص.

/// آخر لون معروف لكل مرسل — حتى ما يتغير لون رسائله إذا غادر الغرفة.
final Map<String, Color> _lastSenderColor = <String, Color>{};

/// يضيف «@الاسم» لحقل الكتابة؛ تضبطه شاشة الغرفة حتى يشتغل من قائمة النص العام.
ValueChanged<Member>? roomMentionHandler;

class _MessageBubble extends StatelessWidget {
  final ValueChanged<String> onWelcome;
  const _MessageBubble({
    required this.onWelcome,
    required this.message,
    required this.localTextSize,
    required this.backgroundColor,
    this.bubble = false,
  });
  final ChatMessage message;
  final double localTextSize;
  final Color backgroundColor;
  final bool bubble;

  List<InlineSpan> _mentionAwareSpans(
    String text,
    Iterable<String> rawTokens,
    double emojiSize, {
    bool smileysAsText = false,
  }) {
    final tokens = rawTokens.where((token) => token.isNotEmpty).toSet().toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final spans = <InlineSpan>[];
    var cursor = 0;
    while (cursor < text.length) {
      var nextStart = text.length;
      String? nextToken;
      for (final token in tokens) {
        final index = text.indexOf(token, cursor);
        if (index >= 0 &&
            (index < nextStart ||
                (index == nextStart &&
                    token.length > (nextToken?.length ?? 0)))) {
          nextStart = index;
          nextToken = token;
        }
      }
      if (nextToken == null) {
        spans.addAll(
          roomEmojiInlineSpans(
            text.substring(cursor),
            emojiSize: emojiSize,
            asText: smileysAsText,
          ),
        );
        break;
      }
      if (nextStart > cursor) {
        spans.addAll(
          roomEmojiInlineSpans(
            text.substring(cursor, nextStart),
            emojiSize: emojiSize,
            asText: smileysAsText,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: nextToken,
          style: TextStyle(
            color: activeRoomTheme.barColor,
            backgroundColor: activeRoomTheme.barColor.withValues(alpha: 0.14),
            fontWeight: FontWeight.w900,
          ),
        ),
      );
      cursor = nextStart + nextToken.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (message.system) {
      final text = message.text;
      // «‹الاسم› شاهد ملفك الشخصي.» — يوصل لصاحب الملف فقط، أزرق فاتح.
      final isProfileView = message.tone == 'profileView';
      final isJoin = !isProfileView && text.contains('انضم');
      final isLeave = !isProfileView && text.contains('غادر');
      // مثل المرجع: الدخول أخضر فاتح، المغادرة وردي فاتح، مشاهدة الملف
      // أزرق فاتح، وباقي الأحداث (تحديث وقت التكلم، سحب المايكرفون،
      // اضافة/حذف لون، تغيير الإعدادات، الإيقاف…) سطر أصفر فاتح بالنص.
      // الألوان بالبكسل من صور المرجع: انضم #E1FFE1، غادر #FAE8E8، والخط
      // يسار رمادي #888888.
      final systemBackground = isProfileView
          ? const Color(0xFFDDF0FF)
          : isJoin
          ? const Color(0xFFE1FFE1)
          : isLeave
          ? const Color(0xFFFAE8E8)
          : const Color(0xFFFFFAD2);
      final railColor = isProfileView
          ? const Color(0xFF8FB8DE)
          : isJoin || isLeave
          ? const Color(0xFF888888)
          : const Color(0xFFCCCCCC);
      Future<void> copyNotice(Rect? rect, Offset? position) async {
        final picked = await showDarkChoiceMenu(
          context,
          const [('copy', 'نسخ')],
          anchor: position,
          anchorRect: rect,
        );
        if (picked == 'copy') {
          await Clipboard.setData(ClipboardData(text: text));
        }
      }

      const joinSuffix = ' انضم الى الغرفة';
      final joinedName = text.endsWith(joinSuffix) && !isProfileView
          ? text.substring(0, text.length - joinSuffix.length).trim()
          : '';
      Widget noticeTap(Widget child) => RefPressableRow(
        onTap: (rect, position) {
          if (joinedName.isNotEmpty && joinWelcomeEnabled) {
            onWelcome(joinedName);
          } else {
            unawaited(copyNotice(rect, position));
          }
        },
        onLongPress: joinedName.isEmpty
            ? null
            : (rect, position) => unawaited(copyNotice(rect, position)),
        child: child,
      );
      if (bubble) {
        final notice = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 3),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: railColor.withValues(alpha: 0.55)),
              ),
              child: Text(
                text,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize:
                      roomSystemMessageFontSize * roomChatScale(localTextSize),
                  // مثل المرجع: «انضم الى الغرفة» أخضر بالفقاعات.
                  color: isLeave
                      ? const Color(0xFF858585)
                      : isJoin
                      ? const Color(0xFF4CAF50)
                      : isProfileView
                      ? const Color(0xFF2F6FA8)
                      : const Color(0xFF171717),
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ),
          ),
        );
        return joinedName.isEmpty ? notice : noticeTap(notice);
      }
      if (roohDesktop) {
        // الحاسبة (الصورة 51): شريط 24 بأيقونة يسار (دخول أخضر، خروج أحمر،
        // تنبيه أصفر) والكلام بالنص — ويكبر ويا خط العام.
        final zoom = desktopChatZoom(localTextSize);
        final Widget icon = isJoin
            ? Image.asset('assets/reference_icons/in.png', width: 20 * zoom, height: 20 * zoom)
            : isLeave
            ? Image.asset('assets/reference_icons/out.png', width: 20 * zoom, height: 20 * zoom)
            : isProfileView
            ? Icon(Icons.visibility, size: 18 * zoom, color: const Color(0xFF2F6FA8))
            : Icon(Icons.warning, size: 20 * zoom, color: const Color(0xFFE5B800));
        return noticeTap(
          Container(
            width: double.infinity,
            constraints: BoxConstraints(minHeight: 24 * zoom),
            decoration: BoxDecoration(
              color: isJoin || isLeave || isProfileView
                  ? systemBackground
                  : const Color(0xFFFFFFE1),
              border: const Border(
                bottom: BorderSide(color: Color(0xFFDADADA), width: 1),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  icon,
                  Expanded(
                    child: Text(
                      text,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5 * zoom,
                        color: const Color(0xFF151515),
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                  SizedBox(width: 20 * zoom),
                ],
              ),
            ),
          ),
        );
      }
      return noticeTap(
        // مربع «انضم/غادر» مثل المرجع (1080px ÷ 2.75): صف ≈30 بالنص، خط
        // رمادي 2.8 يسار (نفس خط الرسائل)، كلام بالنص بخط وسط، وفاصل
        // رفيع بلون أغمق شوية من الخلفية.
        Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: systemBackground,
          border: Border(
            left: BorderSide(color: railColor, width: 2.8),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              constraints: BoxConstraints(
                minHeight: 29.5 * roomChatScale(localTextSize),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              alignment: Alignment.center,
              child: Text(
                text,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize:
                      roomSystemMessageFontSize * roomChatScale(localTextSize),
                  color: const Color(0xFF151515),
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
            ColoredBox(
              color: Color.lerp(systemBackground, Colors.black, 0.16)!,
              child: const SizedBox(height: 0.75, width: double.infinity),
            ),
          ],
        ),
      ),
      );
    }

    final client = roohClient;
    final member = client?.memberById(message.from);
    if (message.broadcast) {
      return _BroadcastMessageRow(message: message, localTextSize: localTextSize);
    }
    // لون الخط يبقى مثل ما كان حتى بعد ما صاحب الرسالة يغادر الغرفة.
    final senderKey = message.from ?? message.name ?? '';
    final Color nameColor;
    if (member != null) {
      nameColor = memberNameColor(member);
      if (senderKey.isNotEmpty) _lastSenderColor[senderKey] = nameColor;
    } else {
      nameColor = _lastSenderColor[senderKey] ?? const Color(0xFF000000);
    }
    void openSenderMenu(Offset? anchor, [Rect? anchorRect]) {
      final liveClient = client;
      if (liveClient == null) return;
      // صاحب الرسالة غادر الغرفة: القائمة تطلع هم (نسخ، مسح النص، الاسم،
      // تجاهل) بس بدون الخيارات اللي تحتاجه موجود.
      final departed = member == null;
      final target =
          member ??
          Member(
            // `from` هو رقم جلسة العضو (مو رقم الجهاز) — نفس المفتاح اللي
            // يشتغل عليه «تجاهل» لرسائله الباقية بالعام.
            id: message.from ?? '',
            name: (message.name ?? '').trim().isEmpty
                ? 'عضو'
                : message.name!.trim(),
            muted: true,
            speaking: false,
          );
      final isSelf =
          !departed &&
          (target.id == liveClient.selfId ||
              target.deviceId == liveClient.selfDeviceId);
      unawaited(
        showMemberReferenceMenu(
          context,
          target,
          departed: departed,
          client: liveClient,
          canModerate: !departed &&
              _MemberTile._canActOn(liveClient, target, isSelf),
          anchor: anchor,
          anchorRect: anchorRect,
          onMention: roomMentionHandler,
          isSelf: isSelf,
          fromChat: true,
          // مثل المرجع: النسخ يطلع «(الاسم) الكلام».
          copyText: message.kind == 'image' || message.kind == 'voice' ||
                  message.isEphemeral ||
                  message.text.trim().isEmpty
              ? ''
              : '(${message.name ?? target.name}) ${message.text}',
        ),
      );
    }
    // ضغطة وحدة على أي مكان بمربع الرسالة تفتح خيارات المرسل فوراً
    // (محادثة خاصة…) — مثل الصورة. أزرار داخلية (تشغيل البصمة) تبقى لها.
    // مثل المرجع: الرسالة تصير رمادية لحظة الضغط، والقائمة تطلع تحتها.
    Widget wholeMessageTap(Widget child) => RefPressableRow(
      onTap: (rect, position) => openSenderMenu(position, rect),
      child: child,
    );
    final who = message.name ?? 'زائر';
    final isVerified = message.verified || member?.registered == true;
    // علامة الملف بالعام: الملكي تاج (p.png) والعادي صح أزرق (r.png).
    final senderProfileType =
        (member?.registeredProfileType.isNotEmpty ?? false)
        ? member!.registeredProfileType
        : message.profileType;
    final profileMarkAsset = hasRoyalCard(senderProfileType)
        ? 'assets/reference_icons/p.png'
        : 'assets/reference_icons/r.png';
    // مثل المرجع: صغيرة ومرفوعة شوية بس (أعلاها بمستوى أعلى الحروف).
    final messageAvatar = (message.avatar ?? '').trim();
    final memberAvatar = (member?.avatar ?? '').trim();
    final avatar = messageAvatar.isNotEmpty
        ? messageAvatar
        : memberAvatar.isNotEmpty
        ? memberAvatar
        : 'avatar:0';
    final time = message.clock;

    Widget content;
    if (message.kind == 'image' &&
        message.media.isEmpty &&
        message.mediaRef.isNotEmpty) {
      // السيرفر الجديد: الصورة رابط تنسحب بطلب منفصل (ما تسد سوكت الصوت).
      content = RoomChatRemoteImage(
        client: client,
        messageId: message.id,
        mediaRef: message.mediaRef,
      );
    } else if (message.kind == 'image' && message.media.isNotEmpty) {
      final imageBytes = roomChatImageBytes(message.id, message.media);
      // النقر على صورة العام يفتحها كبيرة، وتنسد من X.
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openChatImageViewer(context, imageBytes),
        child: roomChatImageThumb(imageBytes),
      );
    } else if (message.kind == 'voice' &&
        (message.media.isNotEmpty || message.mediaRef.isNotEmpty)) {
      content = _VoiceNoteBubble(
        encoded: message.media,
        mediaRef: message.mediaRef,
        client: client,
        durationMs: message.durationMs,
        messageId: message.id,
      );
    } else if (message.isEphemeral) {
      // صورة مؤقتة: فقاعة «اضغط للفتح» — تنفتح مرة وحدة وتتدمر.
      content = EphemeralChatBubble(
        client: client,
        message: message,
        mine: client != null &&
            (message.from ?? '').isNotEmpty &&
            message.from == client.selfId,
      );
    } else {
      final mentionedNames = (client?.members ?? const <Member>[])
          .where((candidate) => message.mentions.contains(candidate.deviceId))
          .map((candidate) => '@${candidate.name}');
      // حجم الخط والعريض مال المرسل نفسه: تكبير خطي يكبّر رسائلي بس (عندي
      // وعند الكل) وما يغيّر رسائل الباقين.
      // (تعديل) الحجم والعريض محليين: من أكبّر/أصغّر الخط أو أشغّل العريض
      // يتغيّر كل النص عندي آني بس — ما يتغيّر عند الباقين.
      final messageFontSize =
          localTextSize.clamp(12.0, roomChatMaxTextSize).toDouble();
      // الحجم والعريض من إعدادات جهازي أنا (عريض/غير عريض + تكبير/تصغير)
      // ويطبقن على كلام كل الرسائل عندي. بالحاسبة الاسم والصورة والوقت
      // والسمايلات يكبرون وياه هم.
      content = roomChatText(
        messageFontSize, activeRoomTheme.messageTextColor(message.textColor),
        // «من اكبر الخط السمايلات ما تكبر»: حجمها ثابت. «السمايلات غير
        // مفعلة» بالغرفة: يطلع اختصار السمايل بس (مثل «:10.»).
        _mentionAwareSpans(
          message.text,
          mentionedNames,
          kRoomChatEmojiSize,
          smileysAsText: client?.roomSettings['smileysDisabled'] == true,
        ),
        // «الخط المائل»: اختيار صاحب الرسالة — الكل يشوف كلامه مائل.
        italic: message.textItalic,
      );
    }

    return wholeMessageTap(roomChatMessageLayout(
      context, who: who, avatar: avatar, isVerified: isVerified,
      nameColor: nameColor, profileMarkAsset: member!=null && member.badge.isNotEmpty && client!=null ?
        '${client.httpBase}${member.badge}' : profileMarkAsset, time: time,
      clockWithSeconds: message.clockWithSeconds, bubble: bubble,
      backgroundColor: backgroundColor, content: content,
      textSize: localTextSize,
    ));
  }
}

Widget roomChatText(double size, Color color, List<InlineSpan> spans, {bool italic = false}) {
  final bold = roohChatBold.value;
  return Text.rich(
    TextSpan(
      style: TextStyle(
        fontSize: size,
        color: color,
        height: 1.3,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        shadows: bold && !SystemArabicFont.hasBold ? _fauxBold(color) : null,
      ),
      children: spans,
    ),
    softWrap: true,
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.left,
  );
}

Widget roomChatMessageLayout(BuildContext context, {
  required String who, required String avatar, required bool isVerified,
  required Color nameColor, required String profileMarkAsset, required String time,
  required String clockWithSeconds, required bool bubble,
  required Color backgroundColor, required Widget content,
  /// حجم خط العام عندي — بالحاسبة الاسم والصورة والوقت يكبرون وياه.
  double textSize = kDesktopChatBaseTextSize,
}) {
  Widget profileMark(double size) => Transform.translate(
    offset: Offset(0, -size * 0.1),
    child: Image(
      image: profileMarkAsset.startsWith('http') ? roohSmallNetImage(profileMarkAsset) : AssetImage(profileMarkAsset),
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    ),
  );
  if (bubble) {
    // قياسات المرجع (360dp): خط ملوّن رفيع، صورة 29، فقاعة بيضاء بذيل
    // من الزاوية العليا اليسرى، الاسم أسود والوقت رمادي على يمينه.
    const double bubbleAvatarSize = 30;
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 4, 16, 4),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 2.5, height: bubbleAvatarSize, color: nameColor),
            const SizedBox(width: 3),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  width: bubbleAvatarSize,
                  height: bubbleAvatarSize,
                  alignment: Alignment.center,
                  // بلا مربع رمادي حول الصورة (مثل المرجع).
                  child: avatarVisual(avatar, size: bubbleAvatarSize),
                ),
              ),
            ),
            const SizedBox(width: 11),
            Flexible(
              child: CustomPaint(
                painter: _BubbleTailPainter(roohDesktop ? backgroundColor : Colors.white),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                  decoration: BoxDecoration(
                    color: roohDesktop ? backgroundColor : Colors.white,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(10),
                      bottomLeft: Radius.circular(10),
                      bottomRight: Radius.circular(10),
                    ),
                  ),
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      who,
                                      textDirection: TextDirection.rtl,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: roomChatAuthorNameFontSize,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF000000),
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  if (isVerified) ...[
                                    const SizedBox(width: 2),
                                    profileMark(12),
                                  ],
                                ],
                              ),
                              ),
                            ),
                            if (time.isNotEmpty) ...[
                              const SizedBox(width: 14),
                              Text(
                                time,
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(
                                  fontSize: roomChatTimestampFontSize,
                                  color: Color(0xFF8A8A8A),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Align(alignment: Alignment.centerLeft, child: content),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══ التصميم القديم مثل المرجع بالضبط ═══
  // خط الرتبة متصل من فوك لجوه بين كل الرسائل (بلا فراغ بينها)، شريط
  // الاسم رمادي 21 والصورة دائرية 23 تطلع شوية تحت الشريط، الوقت يمين،
  // والكلام تحت بخط عريض ملوّن، وفاصل رمادي رفيع بعد الخط.
  // قياسات صور المرجع (1080px ÷ 2.75): الشريط الرمادي بارتفاع خط الاسم
  // (20)، والاسم والوقت قاعدتهم على حافة الشريط السفلى (الحروف النازلة
  // تطلع على الأبيض مثل المرجع)، الأيقونة ≈21 تبدي من ربع الشريط وتنزل
  // تحته شوية، والكلام تحت بخط عريض ملوّن.
  const double railWidth = 2.8; // خط لون الرتبة (≈8px بالمرجع)
  // «صغرلي الاسم والايقونة والوقت يلي ب العام؟ جدا جبير؟ صغره شوي»:
  // الاسم 20 ← 17، والأيقونة والوقت والشريط يصغرون وياه.
  // الحاسبة: الاسم أصغر مثل صورها (13.5).
  final double nameFontSize = roohDesktop ? 13.5 : 17;
  final textScaler = MediaQuery.textScalerOf(context);
  final double scaledName = textScaler.scale(nameFontSize);
  /* «العام هيج من اكتب الاسم مالتي مو بين مربع رمادي؟ الاسم دينزل ليجوة؟
   * وايقونة يلي بصف الاسم سوية بنفس حجم الاسم مرتبة والملكي والملف
   * العادي والوقت كله رتبة داخل المربع الرمادي».
   * قبل: الشريط بارتفاع الخط بالضبط والاسم قاعدته على حافته، فالحروف
   * النازلة تطلع على الأبيض والأيقونة تتدلى تحته. هسه الشريط أعلى شوية
   * وكل شي بنصه: الأيقونة (بحجم الاسم) ← الاسم ← علامة الملكي/العادي،
   * والوقت بأقصى اليمين — كلهم داخل الرمادي. */
  final double bandHeight = (scaledName * 1.55).clamp(26.0, 42.0).toDouble();
  final double avatarSize = (scaledName * 1.08).clamp(17.0, 28.0).toDouble();
  if (roohDesktop) {
    // ═══ الحاسبة (الصورة 51 بالضبط) ═══ خط اللون 4 يسار، شريط رمادي 20
    // بيه الاسم عريض والوقت يمين، والصورة 28 دائرية تبدي من فوك الشريط
    // وتنزل تحته، والكلام يبدي بعد الصورة.
    // «من اكبر الخط، العام كله يكبر»: الشريط والاسم والصورة والوقت
    // وعلامة الملف بنسبة حجم الخط (الحجم الأصلي 20 = نفس الصورة 51).
    final zoom = desktopChatZoom(textSize);
    const double deskRail = 4;
    final double deskBand = 20 * zoom;
    // «الايقونة يلي بصف الاسم ما اريدها تكبر من اكبر الخط»: ما تكبر —
    // بس الشريط والاسم والوقت والكلام يكبرون. إذا الشريط صار أعلى منها
    // تنزل لنصه. v6.59.61 «الايقونة دتظهر جدا جبيرة بصف الاسم»: صارت 26
    // (نفس لقانا، كانت 28)، وإذا الخط تصغّر تصغر وياه (ما تبقى أكبر من
    // الشريط والاسم) — بس ما تكبر أبداً.
    final double deskAvatar = 26 * math.min(1.0, zoom);
    final double deskIndent = deskAvatar + 8;
    final double deskAvatarTop =
        deskBand > deskAvatar ? (deskBand - deskAvatar) / 2 : 1;
    return ColoredBox(
      color: backgroundColor,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: deskRail),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Container(
                    height: deskBand,
                    color: const Color(0xFFF3F3F3),
                    padding: EdgeInsets.only(left: deskIndent, right: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  who,
                                  textDirection: TextDirection.rtl,
                                  textAlign: TextAlign.left,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5 * zoom,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF000000),
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              if (isVerified)
                                Padding(
                                  padding: const EdgeInsets.only(left: 3),
                                  child: Image(
                                    image: profileMarkAsset.startsWith('http')
                                        ? roohSmallNetImage(profileMarkAsset)
                                        : AssetImage(profileMarkAsset),
                                    width: 10 * zoom,
                                    height: 10 * zoom,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (time.isNotEmpty)
                          Text(
                            clockWithSeconds,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontSize: 11 * zoom,
                              color: const Color(0xFF7A7A7A),
                              height: 1.0,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(deskIndent, 2, 8, 5),
                  child: Align(alignment: Alignment.centerLeft, child: content),
                ),
                const ColoredBox(
                  color: Color(0xFFE6E6E6),
                  child: SizedBox(height: 1, width: double.infinity),
                ),
              ],
            ),
          ),
          Positioned(
            left: deskRail + 3,
            top: deskAvatarTop,
            width: deskAvatar,
            height: deskAvatar,
            child: avatarVisual(avatar, size: deskAvatar),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: deskRail,
            child: ColoredBox(color: nameColor),
          ),
        ],
      ),
    );
  }
  return ColoredBox(
    color: backgroundColor,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: railWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  height: bandHeight,
                  color: const Color(0xFFF0F0F0),
                  padding: const EdgeInsets.only(left: 4.5, right: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: avatarSize,
                          height: avatarSize,
                          child: avatarVisual(avatar, size: avatarSize),
                        ),
                      ),
                      const SizedBox(width: 5),
                      // الاسم ياخذ الفراغ والوقت يلزق بأقصى اليمين.
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Flexible(
                              // «الاسم شوي رفعه»: الخط العربي يبين نازل
                              // عن نص الشريط، فنرفعه شوية.
                              child: Transform.translate(
                                offset: Offset(0, -scaledName * 0.1),
                                child: Text(
                                  who,
                                  textDirection: TextDirection.rtl,
                                  textAlign: TextAlign.left,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: nameFontSize,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF000000),
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                            if (isVerified)
                              Padding(
                                // علامة الملكي/العادي بنص الشريط.
                                padding: const EdgeInsets.only(left: 3),
                                child: Image(
                                  image: profileMarkAsset.startsWith('http') ? roohSmallNetImage(profileMarkAsset) : AssetImage(profileMarkAsset),
                                  width: 10,
                                  height: 10,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (time.isNotEmpty)
                        Text(
                          clockWithSeconds,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF7A7A7A),
                            fontWeight: FontWeight.w600,
                            height: 1.0,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(38, 4, 6, 7),
                child: Align(alignment: Alignment.centerLeft, child: content),
              ),
              const ColoredBox(
                color: Color(roomChatDividerArgb),
                child: SizedBox(height: 0.9, width: double.infinity),
              ),
            ],
          ),
        ),
        // خط لون الرتبة: بطول الرسالة كاملة بلا تقطيع.
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: railWidth,
          child: ColoredBox(color: nameColor),
        ),
      ],
    ),
  );
}

/// مكان شارة الملكي/الملف بقائمة الأعضاء من فوك (قبل 4، هسه أنزل شوية).
const double kMemberBadgeTop = 10;

/// خانة الشارة يمين صف العضو (6 فراغ + 26 الشارة): الاسم والمايك ما يدخلون
/// بيها، بس الحالة المكتوبة تكمل تحتها لآخر المربع.
const double _kMemberBadgeLane = 32;

/// عريض صناعي ثابت على كل الأجهزة (بعض خطوط الهواتف ما بيها Bold عربي).
List<Shadow> _fauxBold(Color color) => <Shadow>[
  Shadow(color: color, offset: const Offset(0.6, 0)),
  Shadow(color: color, offset: const Offset(-0.6, 0)),
];

/// ═══════════ «رسالة عامة» بالعام — مثل المرجع ═══════════
/// خلفية زرقاء فاتحة بعرض القائمة، أيقونة bb.png يسار، الاسم بالنص فوك
/// والرسالة بخط عريض كبير بالنص تحته.
class _BroadcastMessageRow extends StatelessWidget {
  const _BroadcastMessageRow({
    required this.message,
    required this.localTextSize,
  });
  final ChatMessage message;
  final double localTextSize;

  @override
  Widget build(BuildContext context) {
    // «بالرسالة العامة (من الدعم الفني أو المشرف) الخط جدا جبير — صغّره
    // شوي»: قبل جان بحجم خط العام وأعرض (وأقل شي 16)؛ هسه أصغر منه بشوية.
    final fontSize =
        (localTextSize.clamp(12.0, roomChatMaxTextSize) * 0.84)
            .clamp(10.0, roohDesktop ? 34.0 : 32.0)
            .toDouble();
    // الاسم والأيقونة والسمايلات يكبرون/يصغرون ويا خط العام هم (v6.59.62).
    final scale = roomChatScale(localTextSize);
    final iconSize = (roohDesktop ? 26.0 : 34.0) * scale;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFFDDE5F7),
        border: Border(
          left: BorderSide(color: Color(0xFFB9C6E4), width: 1),
          bottom: BorderSide(color: Color(roomChatDividerArgb), width: 0.8),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 6),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset(
              'assets/reference_icons/bb.png',
              width: iconSize,
              height: iconSize,
              filterQuality: FilterQuality.medium,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    roohDesktop
                        ? 'رسالة عامة من ${message.name ?? ''}${message.moderatorsOnly ? ' (للمشرفين)' : ''}'
                        : message.moderatorsOnly
                        ? '${message.name ?? ''} (للمشرفين)'
                        : (message.name ?? ''),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: (roohDesktop ? 12.5 : 15) * scale,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF111111),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF111111),
                        height: 1.3,
                      ),
                      children: roomEmojiInlineSpans(
                        message.text,
                        emojiSize: kRoomChatEmojiSize * scale,
                      ),
                    ),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                  ),
                ],
              ),
            ),
            SizedBox(width: iconSize),
          ],
        ),
      ),
    );
  }
}

/// صورة بالعام/الخاص تنسحب من السيرفر بطلب لحاله (مو بسوكت الصوت).
/// [messageId] مفتاح الذاكرة: نفس الصورة ما تنسحب مرتين.
class RoomChatRemoteImage extends StatefulWidget {
  const RoomChatRemoteImage({
    super.key,
    required this.client,
    required this.messageId,
    required this.mediaRef,
  });
  final VoiceClient? client;
  final String messageId;
  final String mediaRef;

  @override
  State<RoomChatRemoteImage> createState() => RoomChatRemoteImageState();
}

class RoomChatRemoteImageState extends State<RoomChatRemoteImage> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _bytes = _chatImageCache[widget.messageId];
    if (_bytes == null) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant RoomChatRemoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // نفس المكان بالقائمة صار رسالة ثانية: نجيب صورتها هي.
    if (oldWidget.messageId == widget.messageId &&
        oldWidget.mediaRef == widget.mediaRef) {
      return;
    }
    _failed = false;
    _bytes = _chatImageCache[widget.messageId];
    if (_bytes == null) unawaited(_load());
  }

  Future<void> _load() async {
    final client = widget.client;
    final messageId = widget.messageId;
    final bytes = client == null
        ? null
        : await client.fetchChatMedia(widget.mediaRef);
    if (!mounted || messageId != widget.messageId) return;
    setState(() {
      if (bytes == null || bytes.isEmpty) {
        _failed = true;
      } else {
        _bytes = rememberRoomChatImage(widget.messageId, bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return SizedBox(
        width: 240,
        height: 160,
        child: Center(
          child: _failed
              ? const Text('تعذر عرض الصورة')
              : const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
        ),
      );
    }
    // النقر على صورة العام يفتحها كبيرة، وتنسد من X.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openChatImageViewer(context, bytes),
      child: roomChatImageThumb(bytes),
    );
  }
}

/* ═══ مربع الصورة بالعام والخاص (v6.59.61) ═══
 * قبل جانت كل صورة بمربع ثابت 240×220 (الصورة العريضة يبقى فوكها وجوها
 * فراغ). هسه المربع ياخذ عرض الصورة وطولها نفسهن (أقصى 260×220، والصغيرة
 * تبقى بحجمها)، والأبعاد تنقرى من رأس الملف قبل ما تنفك الصورة — فما
 * يتغير طول السطر بعد ما تحمّل. إذا ما انقرت الأبعاد: المربع القديم. */
Widget roomChatImageThumb(Uint8List bytes) {
  var width = 240.0;
  var height = 220.0;
  final natural = roomChatImageSize(bytes);
  if (natural != null && natural.width > 0 && natural.height > 0) {
    final scale = math.min(
      1.0,
      math.min(260 / natural.width, 220 / natural.height),
    );
    width = math.max(40.0, natural.width * scale);
    height = math.max(40.0, natural.height * scale);
  }
  return ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: Image.memory(
      bytes,
      width: width,
      height: height,
      fit: BoxFit.contain,
      cacheWidth: 640,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const Text('تعذر عرض الصورة'),
    ),
  );
}

/// عرض وطول الصورة من رأس الملف (PNG، JPEG ويا تدوير EXIF، GIF، WebP).
Size? roomChatImageSize(Uint8List b) {
  int be16(int i) => b[i] * 256 + b[i + 1];
  int le16(int i) => b[i] + b[i + 1] * 256;
  int be32(int i) =>
      b[i] * 0x1000000 + b[i + 1] * 0x10000 + b[i + 2] * 0x100 + b[i + 3];
  try {
    final n = b.length;
    if (n >= 24 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E &&
        b[3] == 0x47) {
      return Size(be32(16).toDouble(), be32(20).toDouble());
    }
    if (n >= 10 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) {
      return Size(le16(6).toDouble(), le16(8).toDouble());
    }
    if (n >= 30 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 &&
        b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 &&
        b[11] == 0x50) {
      final chunk = String.fromCharCodes(b.sublist(12, 16));
      if (chunk == 'VP8X') {
        return Size(
          (1 + b[24] + b[25] * 256 + b[26] * 65536).toDouble(),
          (1 + b[27] + b[28] * 256 + b[29] * 65536).toDouble(),
        );
      }
      if (chunk == 'VP8 ') {
        return Size(
          (le16(26) & 0x3FFF).toDouble(),
          (le16(28) & 0x3FFF).toDouble(),
        );
      }
      if (chunk == 'VP8L') {
        final low = b[21] + b[22] * 256;
        final high = b[23] + b[24] * 256;
        final width = (low & 0x3FFF) + 1;
        final height = ((low >> 14) | ((high & 0x0FFF) << 2)) + 1;
        return Size(width.toDouble(), height.toDouble());
      }
      return null;
    }
    if (n >= 4 && b[0] == 0xFF && b[1] == 0xD8) {
      var i = 2;
      var rotated = false;
      while (i + 9 < n) {
        if (b[i] != 0xFF) {
          i++;
          continue;
        }
        final marker = b[i + 1];
        if (marker == 0xFF) {
          i++;
          continue;
        }
        if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
          i += 2;
          continue;
        }
        if (marker == 0xD9 || marker == 0xDA) break;
        final length = be16(i + 2);
        if (marker == 0xE1) {
          final orientation = _jpegExifOrientation(b, i + 4, length - 2);
          if (orientation >= 5 && orientation <= 8) rotated = true;
        }
        final frame = marker >= 0xC0 && marker <= 0xCF &&
            marker != 0xC4 && marker != 0xC8 && marker != 0xCC;
        if (frame) {
          final h = be16(i + 5).toDouble();
          final w = be16(i + 7).toDouble();
          return rotated ? Size(h, w) : Size(w, h);
        }
        i += 2 + length;
      }
    }
  } catch (_) {
    // ملف ناقص أو غريب: نرجع للمربع القديم.
  }
  return null;
}

/// اتجاه الصورة من EXIF (5–8 = مدوّرة 90°، العرض والطول ينقلبون).
int _jpegExifOrientation(Uint8List b, int start, int length) {
  final end = math.min(b.length, start + length);
  if (start + 14 > end) return 0;
  if (b[start] != 0x45 || b[start + 1] != 0x78 || b[start + 2] != 0x69 ||
      b[start + 3] != 0x66) {
    return 0;
  }
  final tiff = start + 6;
  final little = b[tiff] == 0x49;
  int r16(int i) => little ? b[i] + b[i + 1] * 256 : b[i] * 256 + b[i + 1];
  int r32(int i) => little
      ? b[i] + b[i + 1] * 256 + b[i + 2] * 65536 + b[i + 3] * 0x1000000
      : b[i] * 0x1000000 + b[i + 1] * 65536 + b[i + 2] * 256 + b[i + 3];
  final ifd = tiff + r32(tiff + 4);
  if (ifd + 2 > end) return 0;
  final count = r16(ifd);
  for (var k = 0; k < count; k++) {
    final entry = ifd + 2 + k * 12;
    if (entry + 12 > end) break;
    if (r16(entry) == 0x0112) return r16(entry + 8);
  }
  return 0;
}

class _VoiceNoteBubble extends StatefulWidget {
  const _VoiceNoteBubble({
    required this.encoded,
    required this.durationMs,
    required this.messageId,
    this.mediaRef = '',
    this.client,
  });
  final String encoded;

  /// البصمة رابط بالسيرفر (تنسحب لمن تنضغط) إذا [encoded] فاضي.
  final String mediaRef;
  final VoiceClient? client;
  final int durationMs;
  final String messageId;

  @override
  State<_VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends State<_VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer(
    handleAudioSessionActivation: kIsWeb || !Platform.isAndroid,
  );
  StreamSubscription<PlayerState>? _sub;
  bool _playing = false;
  bool _loading = false;
  String? _filePath;

  @override
  void initState() {
    super.initState();
    _sub = _player.playerStateStream.listen((state) {
      if (mounted) setState(() => _playing = state.playing);
    });
  }

  Future<void> _toggle() async {
    if (_loading) return;
    try {
      if (_player.playing) {
        await _player.pause();
        return;
      }
      if (_filePath == null && kIsWeb) {
        // المتصفح ما عنده ملفات: نشغّل البصمة من رابط data (أو رابط السيرفر).
        setState(() => _loading = true);
        final client = widget.client;
        if (widget.encoded.isNotEmpty) {
          _filePath = 'data:audio/mp4;base64,${widget.encoded}';
        } else if (client != null && widget.mediaRef.isNotEmpty) {
          _filePath = '${client.httpBase}${widget.mediaRef}';
        } else {
          if (mounted) setState(() => _loading = false);
          return;
        }
        await _player.setUrl(_filePath!);
        if (mounted) setState(() => _loading = false);
      }
      if (_filePath == null) {
        setState(() => _loading = true);
        Uint8List? bytes;
        if (widget.encoded.isNotEmpty) {
          bytes = base64Decode(widget.encoded);
        } else if (widget.mediaRef.isNotEmpty) {
          bytes = await widget.client?.fetchChatMedia(widget.mediaRef);
        }
        if (bytes == null || bytes.isEmpty) {
          if (mounted) setState(() => _loading = false);
          return;
        }
        final dir = await getTemporaryDirectory();
        final safeId = widget.messageId.replaceAll(
          RegExp(r'[^A-Za-z0-9_-]'),
          '_',
        );
        final path = '${dir.path}/$safeId.m4a';
        await File(path).writeAsBytes(bytes, flush: true);
        _filePath = path;
        await _player.setFilePath(path);
        if (mounted) setState(() => _loading = false);
      }
      await _player.seek(Duration.zero);
      await _player.play();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_player.dispose());
    final path = _filePath;
    if (path != null) {
      unawaited(() async {
        try {
          await File(path).delete();
        } catch (_) {}
      }());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final seconds = (widget.durationMs / 1000).round();
    final duration =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: _toggle,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              _loading
                  ? Icons.hourglass_top_rounded
                  : (_playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded),
              color: kPink,
              size: 34,
            ),
          ),
          Icon(Icons.graphic_eq_rounded, color: kPink, size: 20),
          const SizedBox(width: 8),
          Text(duration, style: const TextStyle(fontSize: 12, color: kTextDim)),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();
  // مثل المرجع: بعد «مسح النص» الغرفة تنظف وتبقى بيضة بلا أي كتابة.
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// صفوف الأعضاء بالحاسبة: نفس صف الهاتف بثلثين حجمه.
/// ارتفاع صف العضو بالحاسبة (الصورة 13: صورة 30 والاسم جنبها).
const double _kDesktopMemberRowHeight = 40;

/// صف العضو اللي عنده خلفية (اسم بخلفية أو ملكي بخلفية): أطول حتى الخلفية
/// تبين كاملة («المربع صغير مال أبو خلفية، سويه جبير»).
const double _kDesktopMemberBannerRowHeight = 60;

/// «صور الملكي كلهن خليهن بنفس ترتيب مال أبو خلفية»: الملكي بصورة هم صف طويل.
bool _desktopMemberHasBackground(Member member) =>
    member.banner.isNotEmpty ||
    (hasRoyalCard(member.registeredProfileType) &&
        (registeredBackgroundAssetPath(member.registeredBackground) != null ||
            member.registeredProfileImage.trim().isNotEmpty));

/* «صورة الخلفية مكاعد تبين كاملة … كبر المربع مال ملكي (مو الصورة)»، وبعدها
 * «المربع صار جدا جبير — شوية اصغر، واهمشي الصورة تظهر كاملة»: الصف اللي
 * بيه صورة خلفية 68 (بين 60 القديم و90 مال الصورة بطولها)، والخلفية كلها
 * تنرسم على المربع (BoxFit.fill) — ما ينقص منها شي. الصورة والاسم بنفس
 * حجمهم. */
const double _kDesktopMemberImageRowHeight = 68;

/// الصف بيه صورة خلفية (خلفية اسم أو خلفية ملكي)؟
bool _desktopMemberHasBackgroundImage(Member member) =>
    member.banner.isNotEmpty ||
    (hasRoyalCard(member.registeredProfileType) &&
        registeredBackgroundAssetPath(member.registeredBackground) != null);

/// صف بلا خلفية بس بيه حالة مكتوبة تحت الاسم: أطول شوية حتى الحالة تنزل
/// عن الاسم (v6.59.61).
const double _kDesktopMemberStatusRowHeight = 46;

/// نفس شرط [subtitle] بصف العضو: حالة الملف الملكي المكتوبة، أو حالة
/// مكتوبة ما إلها أيقونة.
bool _desktopMemberHasSubtitle(Member member) {
  if (hasRoyalCard(member.registeredProfileType) &&
      normalizeRegisteredProfileDisplayText(
        member.registeredProfileStatusText,
      ).isNotEmpty) {
    return true;
  }
  final presence = normalizeRegisteredProfileDisplayText(member.status);
  return presence.isNotEmpty && memberStatusIconAsset(presence) == null;
}

double _desktopMemberRowHeight(Member member) {
  if (!_desktopMemberHasBackground(member)) {
    return _desktopMemberHasSubtitle(member)
        ? _kDesktopMemberStatusRowHeight
        : _kDesktopMemberRowHeight;
  }
  return _desktopMemberHasBackgroundImage(member)
      ? _kDesktopMemberImageRowHeight
      : _kDesktopMemberBannerRowHeight;
}

class _MembersBody extends StatefulWidget {
  const _MembersBody({
    this.onMention,
    this.onEditProfile,
    this.onChangeIcon,
    this.visibility,
    this.isVisible,
  });

  final ValueChanged<Member>? onMention;
  final Future<void> Function()? onEditProfile;
  final VoidCallback? onChangeIcon;

  /// يتغيّر لمن القائمة تنفتح/تتسكر/تنسحب بالإصبع.
  final Listenable? visibility;

  /// القائمة ظاهرة هسه؟ (null = دائماً ظاهرة).
  final bool Function()? isVisible;

  @override
  State<_MembersBody> createState() => _MembersBodyState();
}

class _MembersBodyState extends State<_MembersBody>
    with RouteCoverAwareState<_MembersBody> {
  /// شريط قائمة الأعضاء بالحاسبة (v6.59.68).
  final ScrollController _membersScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    roohClient?.addListener(_onChange);
    widget.visibility?.addListener(_onVisibility);
  }

  @override
  void dispose() {
    _membersScroll.dispose();
    roohClient?.removeListener(_onChange);
    widget.visibility?.removeListener(_onVisibility);
    super.dispose();
  }

  /* قائمة الأعضاء مسكّرة (أو مخفية تحت الخاص): ما تنبني ويه كل تحديث من
   * السيرفر — تتحدث مرة وحدة لمن تنفتح أو تبدي تنسحب بالإصبع. */
  Object? _sortInputs;
  List<Member> _sortedMembers = const [];

  bool _staleWhileHidden = false;

  void _onChange() {
    if (widget.isVisible?.call() == false) {
      _staleWhileHidden = true;
      return;
    }
    refreshUnlessCovered();
  }

  void _onVisibility() {
    if (!_staleWhileHidden || widget.isVisible?.call() == false) return;
    _staleWhileHidden = false;
    runOutsideBuild(() {
      if (mounted) refreshUnlessCovered();
    });
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final client = roohClient;
    final raw = client?.members ?? const <Member>[];

    bool onMic(Member member) =>
        client != null &&
        memberIsCurrentlyOnMic(
          mode: client.micMode,
          deviceId: member.deviceId,
          muted: member.muted,
          stopped: member.stopped,
          speaking: member.speaking,
          holderId: client.micHolder,
          sharedIds: client.micShared,
        );
    final inputs = (raw, client?.micMode, client?.micHolder, client?.micQueue, client?.micShared, client?.speakingChanges.value, Object.hashAll(client?.micLeftAt.entries.map((e) => Object.hash(e.key, e.value)) ?? const []));
    if (_sortInputs != inputs) {
      _sortInputs = inputs;
      final queue = client?.micMode == 'timed' ? client!.micQueue : const <String>[];
      final positions = {for (var i = 0; i < queue.length; i++) queue[i]: i};
      final active = {for (final member in raw) if (onMic(member)) member.id};
      /* 6.59.81 «صعد مايك ونزل ما اريده يرجع لمكانه القديم — يضل تحت آخر
       * مايك، واللي يصعد وينزل بعده يصير هو تحت المايك»: اللي نزلوا يبقون
       * تحت المايك والدور، الأحدث نزولاً أول (الكلاينت يحفظ الترتيب). */
      final leftAt = client?.micLeftAt ?? const <String, int>{};
      final sorted = List<Member>.of(raw);
      sorted.sort((a, b) {
        final aOnMic = active.contains(a.id);
        final bOnMic = active.contains(b.id);
        if (aOnMic != bOnMic) return aOnMic ? -1 : 1;
        final aWaiting = !aOnMic && (a.hand || positions.containsKey(a.deviceId));
        final bWaiting = !bOnMic && (b.hand || positions.containsKey(b.deviceId));
        if (aWaiting != bWaiting) return aWaiting ? -1 : 1;
        if (aWaiting && bWaiting) {
          final aQueue = positions[a.deviceId] ?? -1;
          final bQueue = positions[b.deviceId] ?? -1;
          if (aQueue != bQueue) {
            if (aQueue < 0) return 1;
            if (bQueue < 0) return -1;
            return aQueue.compareTo(bQueue);
          }
        }
        if (!aOnMic && !aWaiting && !bOnMic && !bWaiting) {
          final aLeft = leftAt[a.deviceId];
          final bLeft = leftAt[b.deviceId];
          if ((aLeft != null) != (bLeft != null)) return aLeft != null ? -1 : 1;
          if (aLeft != null && bLeft != null && aLeft != bLeft) {
            return bLeft.compareTo(aLeft);
          }
        }
        if (a.speaking != b.speaking) return a.speaking ? -1 : 1;
        if (a.muted != b.muted) return a.muted ? 1 : -1;
        if (a.role != b.role) return b.role.compareTo(a.role);
        return a.id.compareTo(b.id);
      });
      _sortedMembers = sorted;
    }
    final sorted = _sortedMembers;

    return ColoredBox(
      color: activeRoomTheme.chatColor,
      child: sorted.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: Text(
                  'ماكو أحد هسه',
                  style: TextStyle(fontSize: 16, color: kTextDim),
                ),
              ),
            )
          : _membersScrollbar(
              ListView.builder(
                controller: _membersScroll,
                padding: EdgeInsets.zero,
                itemExtent: roohDesktop ? null : 72,
                itemCount: sorted.length,
                itemBuilder: (context, i) => _MemberTile(
                  key: ValueKey(sorted[i].id),
                  member: sorted[i],
                  onMention: widget.onMention,
                  onEditProfile: widget.onEditProfile,
                  onChangeIcon: widget.onChangeIcon,
                ),
              ),
            ),
    );
  }

  /* ═══ شريط قائمة الأعضاء بالحاسبة — مثل لقانا (v6.59.68) ═══
   * المستخدم: «شريط قائمة الأعضاء إذا اكو أعضاء هواي يطلع هيج»: شريط
   * رمادي نحيف ثابت على حافة القائمة اليمين (جهة العام)، يبين بس إذا
   * الأعضاء أكثر من القائمة، ويتسحب بالماوس. الهاتف مثل ما هو. */
  Widget _membersScrollbar(Widget list) {
    if (!roohDesktop) return list;
    return RawScrollbar(
      controller: _membersScroll,
      thumbVisibility: true,
      interactive: true,
      thickness: 7,
      radius: const Radius.circular(3),
      thumbColor: const Color(0xFFB4B4B4),
      scrollbarOrientation: ScrollbarOrientation.right,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: list,
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    super.key,
    required this.member,
    this.onMention,
    this.onEditProfile,
    this.onChangeIcon,
  });

  final Member member;
  final ValueChanged<Member>? onMention;
  final Future<void> Function()? onEditProfile;
  final VoidCallback? onChangeIcon;

  @override
  Widget build(BuildContext context) {
    if (!roohDesktop) return _tile(context);
    // الحاسبة: نفس صف الهاتف بالضبط (الصورة، الاسم، الحالة، الإيد، الشارة)
    // بس أصغر — مثل صفوف صور الحاسبة (≈48 بدل 72). العضو المختار يتلوّن،
    // ودبل كلك يفتح الخاص وياه.
    // الاختيار والدبل كلك (الخاص) والكلك اليمين (القائمة) بصف العضو نفسه
    // (DesktopClickRow) — بلا GestureDetector دبل كلك هنا لأنه يأخّر الكلك.
    return ValueListenableBuilder<Member?>(
        valueListenable: desktopSelectedMember,
        builder: (context, selected, child) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            color: selected?.deviceId == member.deviceId
                ? const Color(0x3A9A6A7E)
                : Colors.transparent,
          ),
          child: child,
        ),
        child: Builder(
          builder: (context) {
            final height = _desktopMemberRowHeight(member);
            return SizedBox(
              height: height,
              child: _tile(context, desktopHeight: height),
            );
          },
        ),
    );
  }

  Widget _tile(BuildContext context, {double? desktopHeight}) {
    RoomTheme.watch(context);
    final client = roohClient;
    final me =
        client != null &&
        (member.id == client.selfId || member.deviceId == client.selfDeviceId);
    final isDeafened = me ? client.deafened : member.deafened;
    final onMic =
        client != null &&
        memberIsCurrentlyOnMic(
          mode: client.micMode,
          deviceId: member.deviceId,
          muted: me ? !client.micOn : member.muted,
          stopped: member.stopped,
          speaking: member.speaking,
          holderId: client.micHolder,
          sharedIds: client.micShared,
        );
    final canAct = _canActOn(client, member, me);
    // الملف العادي: الأيقونة اللي اختارها تطلع هم (قبل جانت تنخفي، فـ«تغيير
    // الايقونة» ما يبين بقائمة الأعضاء).
    final hideInlineAvatar =
        member.registered &&
        !showRegisteredAvatarInMemberList(member.registeredProfileType) &&
        member.avatar.trim().isEmpty;
    // صورة الملف تطلع بقائمة الأعضاء للملكي بس (مثل المرجع). الملف العادي
    // تطلع أيقونته — قبل جانت صورته تطلع كبيرة مثل الملكي (حتى بالأسماء
    // الوهمية).
    final profileImageUrl =
        client == null ||
            !showRegisteredAvatarInMemberList(member.registeredProfileType)
        ? ''
        : registeredProfileImageUrl(
            member.registeredProfileImage,
            client.httpBase,
          );
    final avatarText = hideInlineAvatar
        ? ''
        : profileImageUrl.isNotEmpty
        ? profileImageUrl
        : member.avatar.trim();
    final hasRegisteredPhoto =
        member.registered && !hideInlineAvatar && profileImageUrl.isNotEmpty;
    final royalBadge = hasRoyalCard(member.registeredProfileType);
    final badgeAsset = member.registered
        ? registeredProfileBadgeAsset(member.registeredProfileType)
        : null;
    final customBanner = member.banner;
    final profileBackground =
        hasRoyalCard(member.registeredProfileType)
        ? registeredBackgroundAssetPath(member.registeredBackground)
        : null;
    final queue = client?.micQueue ?? const <String>[];
    final inQueue =
        client?.micMode == 'timed' && queue.contains(member.deviceId);
    final queuePos = inQueue ? queue.indexOf(member.deviceId) + 1 : 0;
    final waiting = !onMic && (inQueue || member.hand);
    final nameColor = memberNameColor(member);
    final dmClosed = client != null && client.dmClosedFor(member);
    // علامات الإيقاف مثل المرجع: فقاعة الرسائل (إيقاف الرسائل العامة) و«p»
    // (الخاص) بنفس المكان تحت الشارة، والمايك/الكامرة المشطوبة بعمود الحالة.
    final chatStopped = member.chatStopped;
    final presenceStatus = normalizeRegisteredProfileDisplayText(member.status);
    // الحالة المكتوبة تظهر تحت الاسم للملف الملكي فقط؛ الملف العادي بدونها.
    final profileStatus =
        hasRoyalCard(member.registeredProfileType)
        ? normalizeRegisteredProfileDisplayText(
            member.registeredProfileStatusText,
          )
        : '';
    final statusTip = <String>[
      member.name,
      if (presenceStatus.isNotEmpty) presenceStatus,
      if (profileStatus.isNotEmpty) profileStatus,
    ].join(' — ');
    final hasIndicators = onMic || waiting || inQueue || member.cameraOn;
    final subtitle = profileStatus.isNotEmpty
        ? profileStatus
        : (presenceStatus.isNotEmpty &&
                memberStatusIconAsset(presenceStatus) == null)
        ? presenceStatus
        : '';

    void openMenu(Rect? rect, Offset? position) {
      if (client == null) return;
      if (roohDesktop) desktopSelectedMember.value = member;
      unawaited(
        showMemberReferenceMenu(
          context,
          member,
          client: client,
          canModerate: canAct,
          anchor: position,
          anchorRect: rect,
          onMention: onMention,
          isSelf: me,
          onEditProfile: onEditProfile,
          onChangeIcon: onChangeIcon,
        ),
      );
    }

    if (roohDesktop) {
      return _desktopRow(
        context,
        rowHeight: desktopHeight ?? _kDesktopMemberRowHeight,
        client: client,
        me: me,
        isDeafened: isDeafened,
        onMic: onMic,
        inQueue: inQueue,
        waiting: waiting,
        queuePos: queuePos,
        avatarText: avatarText,
        hasRegisteredPhoto: hasRegisteredPhoto,
        badgeAsset: badgeAsset,
        royalBadge: royalBadge,
        customBanner: customBanner,
        profileBackground: profileBackground,
        nameColor: nameColor,
        dmClosed: dmClosed,
        chatStopped: chatStopped,
        statusTip: statusTip,
        subtitle: subtitle,
        openMenu: openMenu,
      );
    }

    // مثل فيديو المرجع: الصف يصير رمادي لحظة الضغط (بلا موجة)، والقائمة
    // تطلع تحته وبنص القائمة بالعرض.
    return ColoredBox(
      color: activeRoomTheme.chatColor,
      child: RefPressableRow(
        onTap: client == null
            ? null
            : roohDesktop
            // الحاسبة: الكلك يختار العضو بس، والقائمة بكلك يمين.
            ? (Rect? _, Offset? _) => desktopSelectedMember.value = member
            : openMenu,
        onLongPress: client == null ? null : openMenu,
        // مربع العضو مثل المرجع: صف 68 ومربع الصورة 56، وأيقونة الحالة على زاوية
        // المربع من دون ما تنزل على الخط الفاصل.
        // القياسات بالبكسل من صور المرجع: الصف 72، المربع 64، أيقونة
        // الحالة 23 والميوت 13 على زاوية المربع (الميوت فوك الحالة)،
        // الإيد/المايك 20، الشارة الملكية 22×29 والعادية 22.
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            color: activeRoomTheme.chatColor,
            border: const Border(
              bottom: BorderSide(color: Color(0xFFD9D9D9), width: 1),
            ),
            image: (customBanner.isEmpty || client == null) && profileBackground == null
                ? null
                : DecorationImage(
                    image: customBanner.isNotEmpty && client != null
                        ? roohSmallNetImage(
                            '${client.httpBase}$customBanner',
                            size: 720,
                            headers: client.privateMediaHeaders,
                          )
                        : AssetImage(profileBackground!),
                    fit: BoxFit.cover,
                    colorFilter: roomCardBackgroundFilter(member.bgStrength),
                  ),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 64,
                    height: 64,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // «تجاهل» مثل المرجع: بدل الصورة/الأيقونة علامة المنع
                        // الحمرة (الملكي بصورته: كبيرة بلا المربع الرمادي).
                        // من تلغي التجاهل يرجع طبيعي.
                        ValueListenableBuilder<Set<String>>(
                          valueListenable: ignoredRoomMemberKeys,
                          builder: (context, _, _) {
                            final ignored = !me && isRoomMemberIgnored(member);
                            final photo = hasRegisteredPhoto ||
                                avatarText.startsWith('http');
                            if (ignored && photo) {
                              return const SizedBox(
                                width: 64,
                                height: 64,
                                child: Center(
                                  child: Image(
                                    image: AssetImage(
                                      'assets/room_icons/member_ignored.png',
                                    ),
                                    width: 58,
                                    height: 58,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                              );
                            }
                            return Container(
                              width: 64,
                              height: 64,
                              alignment: Alignment.center,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCDCDC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: ignored
                                  ? const Image(
                                      image: AssetImage(
                                        'assets/room_icons/member_ignored.png',
                                      ),
                                      width: 31,
                                      height: 31,
                                      filterQuality: FilterQuality.medium,
                                    )
                                  : avatarText.isEmpty
                                  ? const _RoomPngIcon(
                                      'member_default',
                                      size: 31,
                                    )
                                  : avatarVisual(
                                      avatarText,
                                      size: photo ? 64 : 31,
                                      fit: hasRegisteredPhoto
                                          ? BoxFit.cover
                                          : BoxFit.contain,
                                      textStyle: const TextStyle(fontSize: 31),
                                    ),
                            );
                          },
                        ),
                        // الميوت يغطي أيقونة الحالة بنفس الإحداثيات ويختفي عند فك الكتم.
                        Positioned(
                          right: -1,
                          bottom: 0,
                          child: SizedBox(
                            width: roomMemberPresenceBoxSize,
                            height: roomMemberPresenceBoxSize,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                if (memberStatusIconAsset(member.status) !=
                                    null)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    // أيقونة الحالة (كبرت درجة: ١٧ ← ٢٠).
                                    child: Image.asset(
                                      memberStatusIconAsset(member.status)!,
                                      width: roomMemberPresenceIconSize,
                                      height: roomMemberPresenceIconSize,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                // الميوت يطلع فوك أيقونة الحالة بنفس الزاوية
                                // (كبر درجة: ١٣ ← ١٥).
                                if (isDeafened)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Image.asset(
                                      'assets/reference_icons/mute.png',
                                      width: roomMemberMuteBadgeSize,
                                      height: roomMemberMuteBadgeSize,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.mic_off,
                                        color: Colors.red,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (client != null && member.storyIds.isNotEmpty)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => showProfileStories(context, client, member),
                              child: ListenableBuilder(listenable:client,builder:(_, _) =>
                                member.storyIds.any((id)=>!client.seenStories.contains(id))
                                  ? const StoryGlow() : const SizedBox.expand()),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // ═══ أيقونات ثابتة مثل المرجع ═══
                  // المايك/اليد بخانة فوك، الكامرة بخانة جوه، والشارة بخانة
                  // ثابتة يمين — ما تتحرك بين عضو وثاني. والحالة المكتوبة
                  // تكمل وراء الأيقونات بدل ما تنقص «...».
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned.fill(
                          child: Tooltip(
                            message: statusTip,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  // الاسم ما يدخل تحت الشارة (خانتها محجوزة).
                                  padding: EdgeInsets.only(
                                    right:
                                        _kMemberBadgeLane +
                                        (hasIndicators ? 38 : 0),
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: memberListNameText(member, Text(
                                      member.name,
                                      textDirection: TextDirection.rtl,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.left,
                                      style: TextStyle(
                                        fontSize: 19.5,
                                        fontWeight: memberListNameWeight(member),
                                        color: nameColor,
                                        height: 1.05,
                                        shadows: memberGlowShadows(member),
                                      ),
                                    )),
                                  ),
                                ),
                                // الحالة تنزل شوية عن الاسم (مثل المرجع)
                                // بدل ما تلزك بيه. «كاتب حالة طويلة ما واصلة
                                // جوة الملف وتوقف — خليها حتلو ورة ايقونات
                                // الكتم الكلي أو الملكي أو الملف»: الحالة
                                // تمشي لآخر المربع، والأيقونات ترتسم فوكها.
                                if (subtitle.isNotEmpty)
                                  const SizedBox(height: 6),
                                if (subtitle.isNotEmpty)
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.clip,
                                    textDirection: TextDirection.rtl,
                                    textAlign: TextAlign.left,
                                    // «الحالة تحت الاسم شوية صغر خط مالتها»:
                                    // 15.5 ← 14.
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Color(member.statusColor ?? 0xFF7A7A7A),
                                      shadows: member.statusColor == null ? null : [
                                        Shadow(
                                          color: Color(member.statusColor!).computeLuminance() > .45
                                              ? Colors.black87 : Colors.white,
                                          blurRadius: 2,
                                        ),
                                      ],
                                      height: 1.05,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          right: _kMemberBadgeLane,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _MemberStateRail(
                          onMic: onMic,
                          micMuted: me && client.selfVoiceMuted,
                          inQueue: inQueue,
                          waiting: waiting,
                          queuePos: queuePos,
                          cameraOn: member.cameraOn,
                          talkStopped: member.talkStopped,
                          cameraStopped: member.cameraStopped,
                          /* «مجرد اضغط على علامة الكامرة ب قائمة الاعضاء
                           * كاعد تفتح؟ مفروض ادوس على الاسم ← مشاهدة
                           * الكامرة»: العلامة صارت للعرض بس، والضغط عليها
                           * يفتح قائمة العضو مثل الضغط على الاسم. */
                          onWatchCamera: null,
                        ),
                          ),
                        ),
                        // الشارة فوك بالصف (مو بالنص) مثل المرجع، وتحتها حرف
                        // «p» (xpvt.png) بس إذا رتبة موقفة خاصه (إيقاف خاص أو
                        // كلي). بخانة ثابتة يمين وفوك الحالة.
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: 26,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                            if (badgeAsset != null)
                              Positioned(
                                // «الملكي والملف ب قائمة الاعضاء شوية نزلة هواي
                                // صاعد»: نزلت 6 بكسل (قبل 4).
                                top: kMemberBadgeTop,
                                left: 0,
                                right: 0,
                                child: Center(
                                  // حجم الشارة اللي اختاره الدعم (بلا ما يتغير
                                  // ترتيب السطر — تكبر/تصغر حول مكانها).
                                  child: Transform.scale(
                                  scale: member.badgeScale,
                                  child: Image(
                                    image: member.badge.isEmpty || client == null
                                        ? AssetImage(badgeAsset)
                                        : roohSmallNetImage('${client.httpBase}${member.badge}'),
                                    errorBuilder: (_, _, _) => Image.asset(
                                      badgeAsset,
                                      width: 25,
                                      height: royalBadge ? 30 : 25,
                                      fit: BoxFit.contain,
                                    ),
                                    // شارة الملف/الملكي بحجم المرجع (≈25).
                                    width: 25,
                                    height: royalBadge ? 30 : 25,
                                    fit: BoxFit.contain,
                                  ),
                                  ),
                                ),
                              ),
                            if (dmClosed || chatStopped)
                              Positioned(
                                // الصور 40×40: الفقاعة (xtext) تملي الإطار والحرف
                                // «p» (xpvt) بزاويته — بنفس المكان فوك بعض مثل
                                // المرجع، تحت الشارة بالضبط.
                                top: badgeAsset == null
                                    ? 6
                                    : math.min(
                                        62.0 - roomMemberStopIconSize,
                                        kMemberBadgeTop +
                                            (royalBadge ? 29 : 22) +
                                            // الشارة المكبّرة تنزل لتحت بنص الزيادة.
                                            (royalBadge ? 30 : 25) *
                                                math.max(0.0, member.badgeScale - 1) / 2 +
                                            2,
                                      ),
                                left: -1.5,
                                child: Tooltip(
                                  message: [
                                    if (chatStopped) 'موقوف من الرسائل العامة',
                                    if (dmClosed) 'موقوف من الخاص',
                                  ].join(' • '),
                                  child: SizedBox(
                                    width: roomMemberStopIconSize,
                                    height: roomMemberStopIconSize,
                                    child: Stack(
                                      children: [
                                        if (chatStopped)
                                          Image.asset(
                                            'assets/reference_icons/xtext.png',
                                            width: roomMemberStopIconSize,
                                            height: roomMemberStopIconSize,
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.medium,
                                          ),
                                        if (dmClosed)
                                          Image.asset(
                                            'assets/reference_icons/xpvt.png',
                                            width: roomMemberStopIconSize,
                                            height: roomMemberStopIconSize,
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.medium,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /* ═══ صف العضو بالحاسبة (الصورة 13 بالضبط) ═══
   * يسار: الصورة 30 (بلا المربع الرمادي مال الهاتف)، وجنبها الاسم بلونه
   * وتحته الحالة. بعدين عمود الإيد/المايك، وعمود الحالة (ساعة، مشغول…)
   * وفوكها الكتم و«p»، وآخر شي يمين الشارة (التاج). الكلك يختار العضو،
   * الكلك اليمين يفتح القائمة، والدبل كلك يفتح الخاص. */
  Widget _desktopRow(
    BuildContext context, {
    required double rowHeight,
    required VoiceClient? client,
    required bool me,
    required bool isDeafened,
    required bool onMic,
    required bool inQueue,
    required bool waiting,
    required int queuePos,
    required String avatarText,
    required bool hasRegisteredPhoto,
    required String? badgeAsset,
    required bool royalBadge,
    required String customBanner,
    required String? profileBackground,
    required Color nameColor,
    required bool dmClosed,
    required bool chatStopped,
    required String statusTip,
    required String subtitle,
    required void Function(Rect?, Offset?) openMenu,
  }) {
    final photo = hasRegisteredPhoto || avatarText.startsWith('http');
    final statusAsset = memberStatusIconAsset(member.status);
    final withBackground = _desktopMemberHasBackground(member);
    // الصورة: 30 للأيقونة، 40 للصورة، و48/36 بالصف اللي بخلفية (المربع يطول
    // ويه الخلفية، والصورة تبقى بحجمها).
    final avatarSize = photo ? (withBackground ? 48.0 : 40.0) : (withBackground ? 36.0 : 30.0);
    return ColoredBox(
      color: activeRoomTheme.chatColor,
      // الكلك يختار العضو بنفس اللحظة، الدبل كلك يفتح الخاص، والكلك اليمين
      // يطلع القائمة عند الماوس.
      child: DesktopClickRow(
        onSelect: client == null
            ? null
            : () => desktopSelectedMember.value = member,
        onOpen: client == null || me
            ? null
            : () => unawaited(showDmChat(context, member, client)),
        onMenu: client == null ? null : (position) => openMenu(null, position),
        child: Container(
          height: rowHeight,
          decoration: BoxDecoration(
            border: const Border(
              bottom: BorderSide(color: Color(0xFFE3E3E3), width: 1),
            ),
            image: (customBanner.isEmpty || client == null) && profileBackground == null
                ? null
                : DecorationImage(
                    image: customBanner.isNotEmpty && client != null
                        ? roohSmallNetImage(
                            '${client.httpBase}$customBanner',
                            size: 720,
                          )
                        : AssetImage(profileBackground!),
                    // «الصورة داحسة بالطول ماخذ» (v6.59.61) جان BoxFit.fill
                    // يضغطها. بعدين صارت contain على اليمين فتبين نص الصف
                    // بس والصورة الشخصية على أبيض (6.59.83 «الخلفية ما تبين
                    // كلها، نصها»). هسه cover: تعبي الصف كله من الحافة للحافة
                    // بنسبتها الصحيحة (بلا ضغط)، والصورة الشخصية فوكها.
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    colorFilter: roomCardBackgroundFilter(member.bgStrength),
                  ),
          ),
          padding: const EdgeInsets.only(left: 4, right: 2),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                SizedBox(
                  width: avatarSize + 4,
                  height: rowHeight - 2,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: Center(
                          child: ValueListenableBuilder<Set<String>>(
                            valueListenable: ignoredRoomMemberKeys,
                            builder: (context, _, _) {
                              final ignored = !me && isRoomMemberIgnored(member);
                              if (ignored) {
                                return Image(
                                  image: const AssetImage(
                                    'assets/room_icons/member_ignored.png',
                                  ),
                                  width: avatarSize,
                                  height: avatarSize,
                                  filterQuality: FilterQuality.medium,
                                );
                              }
                              if (avatarText.isEmpty) {
                                return _RoomPngIcon('member_default', size: avatarSize);
                              }
                              return SizedBox(
                                width: avatarSize,
                                height: avatarSize,
                                child: ClipRect(
                                  child: avatarVisual(
                                    avatarText,
                                    size: avatarSize,
                                    fit: hasRegisteredPhoto
                                        ? BoxFit.cover
                                        : BoxFit.contain,
                                    textStyle: const TextStyle(fontSize: 25),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      if (client != null && member.storyIds.isNotEmpty)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                showProfileStories(context, client, member),
                            child: ListenableBuilder(
                              listenable: client,
                              builder: (_, _) =>
                                  member.storyIds.any(
                                    (id) => !client.seenStories.contains(id),
                                  )
                                  ? const StoryGlow()
                                  : const SizedBox.expand(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Tooltip(
                    message: statusTip,
                    waitDuration: const Duration(milliseconds: 700),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!kIsWeb && Platform.isWindows &&
                            memberMovingNameColors(member).length >= 2)
                          DesktopMovingNameText(
                            key: ValueKey('desktop-name-${member.id}'),
                            name: member.name,
                            colors: memberMovingNameColors(member),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: memberListNameWeight(member),
                              color: nameColor,
                              height: 1.15,
                              shadows: memberGlowShadows(member),
                            ),
                          )
                        else
                          memberListNameText(member, Text(
                          member.name,
                          textDirection: TextDirection.rtl,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          // «اسماء الاعضاء كبرها درجة وحدة بس» (v6.59.61).
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: memberListNameWeight(member),
                            color: nameColor,
                            height: 1.15,
                            shadows: memberGlowShadows(member),
                          ),
                        )),
                        // «الحالة تحت الاسم ملتصقة ويا الاسم … وشوية كبّر
                        // خطها»: خطها 12. v6.59.61 «نزل الحالة شوية بعد»:
                        // الفراغ 8 (كان 5)، والصف اللي بيه حالة صار 46.
                        if (subtitle.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(member.statusColor ?? 0xFF6F6F6F),
                                height: 1.15,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // عمود الإيد/المايك/الكامرة: بجنب بعض وبحجم الصورة (قبل جان
                // ينضغط ويطلع صغير).
                SizedBox(
                  width: 60,
                  child: Center(
                    child: _MemberStateRail(
                        horizontal: true,
                        onMic: onMic,
                        micMuted: me && client!.selfVoiceMuted,
                        inQueue: inQueue,
                        waiting: waiting,
                        queuePos: queuePos,
                        cameraOn: member.cameraOn,
                        talkStopped: member.talkStopped,
                        cameraStopped: member.cameraStopped,
                        onWatchCamera: null,
                    ),
                  ),
                ),
                // عمود الحالة، وفوكه الكتم و«p»/الفقاعة.
                SizedBox(
                  width: 50,
                  child: Center(
                    child: Tooltip(
                      message: [
                        if (chatStopped) 'موقوف من الرسائل العامة',
                        if (dmClosed) 'موقوف من الخاص',
                      ].join(' • '),
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (statusAsset != null)
                              Positioned.fill(
                                child: Image.asset(
                                  statusAsset,
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                            if (isDeafened && statusAsset == null)
                              Positioned.fill(
                                child: Center(
                                  child: Image.asset(
                                    'assets/reference_icons/mute.png',
                                    width: 22,
                                    height: 22,
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                              ),
                            // وياه حالة: الكتم بنفس حجمه لحاله، فوك زاوية
                            // الحالة اليسرى (مثل الصورة 51) — قبل جان يصغر.
                            // وياه حالة: الكتم فوك أيقونة الحالة نفسها،
                                // بزاويتها اليسرى التحتانية (مثل الصورة 51).
                            if (isDeafened && statusAsset != null)
                              Positioned(
                                left: 0,
                                bottom: 0,
                                child: Image.asset(
                                  'assets/reference_icons/mute.png',
                                  width: 14,
                                  height: 14,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.mic_off,
                                    color: Colors.red,
                                    size: 14,
                                  ),
                                ),
                              ),
                            if (chatStopped)
                              Positioned(
                                right: -12,
                                top: -6,
                                child: Image.asset(
                                  'assets/reference_icons/xtext.png',
                                  width: 15,
                                  height: 15,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            if (dmClosed)
                              Positioned(
                                right: -12,
                                top: -6,
                                child: Image.asset(
                                  'assets/reference_icons/xpvt.png',
                                  width: 15,
                                  height: 15,
                                  fit: BoxFit.contain,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // الشارة (التاج) يمين وفوك مثل الصورة.
                SizedBox(
                  width: 30,
                  height: rowHeight - 2,
                  child: badgeAsset == null
                      ? null
                      : Align(
                          alignment: Alignment.topCenter,
                          child: Transform.scale(
                            scale: member.badgeScale,
                            alignment: Alignment.topCenter,
                            child: Image(
                              image: member.badge.isEmpty || client == null
                                  ? AssetImage(badgeAsset)
                                  : roohSmallNetImage(
                                      '${client.httpBase}${member.badge}',
                                    ),
                              errorBuilder: (_, _, _) => Image.asset(
                                badgeAsset,
                                width: 22,
                                height: royalBadge ? 28 : 22,
                                fit: BoxFit.contain,
                              ),
                              width: 22,
                              height: royalBadge ? 28 : 22,
                              fit: BoxFit.contain,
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

  static bool _canActOn(VoiceClient? client, Member member, bool me) {
    if (client == null || me) return false;
    if (!client.canModerate) return false;
    // الماستر الرئيسي (6) فوك الروت (7) داخل غرفته، والعكس لا.
    if (client.myRank == 6 && member.role == 7) return true;
    if (client.myRank == 7 && member.role == 6) return false;
    return client.myRank > member.role;
  }
}

class _MemberStateRail extends StatelessWidget {
  const _MemberStateRail({
    required this.onMic,
    required this.micMuted,
    required this.inQueue,
    required this.waiting,
    required this.queuePos,
    required this.cameraOn,
    this.talkStopped = false,
    this.cameraStopped = false,
    this.onWatchCamera,
    this.horizontal = false,
  });

  /// الحاسبة: المايك/الإيد والكامرة بجنب بعض (مثل الصور) مو فوك بعض.
  final bool horizontal;

  final bool onMic;
  final bool micMuted;
  final bool inQueue;
  final bool waiting;
  final int queuePos;
  final bool cameraOn;

  /// موقوف من التحدث → مايك مشطوب (xmic) بخانة المايك.
  final bool talkStopped;

  /// موقوف من الكامرة → كامرة مشطوبة (xcam) بخانة الكامرة.
  final bool cameraStopped;
  final VoidCallback? onWatchCamera;

  bool cameraOnlyFirst(List<Widget> indicators) =>
      cameraOn && indicators.length == 1;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final indicators = <Widget>[];
    if (onMic) {
      indicators.add(
        Tooltip(
          message: micMuted ? 'على المايك – صوته مكتوم' : 'على المايك',
          child: roomMutedIcon(micMuted, const _RoomPngIcon(
            'member_mic_active',
            size: roomMemberStateIconSize,
          )),
        ),
      );
    }
    if (!onMic && inQueue) {
      indicators.add(_WaitingMemberIcon(position: queuePos));
    } else if (waiting) {
      indicators.add(
        const Tooltip(
          message: 'طلب المايك',
          child: _RoomPngIcon('member_wait', size: roomMemberStateIconSize),
        ),
      );
    }
    if (cameraOn) {
      const cameraIcon = SizedBox(
        width: roomMemberStateIconSize,
        height: roomMemberStateIconSize,
        child: _RoomPngIcon('member_camera', size: roomMemberStateIconSize),
      );
      indicators.add(
        Tooltip(
          message: onWatchCamera == null ? 'فاتح الكامرة' : 'مشاهدة كامرتي',
          // بلا onWatchCamera العلامة ما تاخذ الضغط — يروح لصف العضو.
          child: onWatchCamera == null
              ? cameraIcon
              : InkWell(
                  onTap: onWatchCamera,
                  borderRadius: BorderRadius.circular(5),
                  child: cameraIcon,
                ),
        ),
      );
    }
    // خانتين ثابتتين: فوك (مايك/انتظار) وجوه (كامرة) — حتى لو وحدة
    // فارغة، الثانية ما تتحرك من مكانها.
    Widget? top = indicators.isNotEmpty && !cameraOnlyFirst(indicators)
        ? indicators.first
        : null;
    Widget? bottom = cameraOn ? indicators.last : null;
    if (top == null && talkStopped) {
      top = const Tooltip(
        message: 'موقوف من التحدث',
        child: Image(
          image: AssetImage('assets/reference_icons/xmic.png'),
          width: roomMemberStateIconSize,
          height: roomMemberStateIconSize,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      );
    }
    if (bottom == null && cameraStopped) {
      bottom = const Tooltip(
        message: 'موقوف من الكامرة',
        child: Image(
          image: AssetImage('assets/reference_icons/xcam.png'),
          width: roomMemberStateIconSize,
          height: roomMemberStateIconSize,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      );
    }
    if (horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          SizedBox(
            width: roomMemberStateIconSize,
            height: roomMemberStateIconSize,
            child: top,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: roomMemberStateIconSize,
            height: roomMemberStateIconSize,
            child: bottom,
          ),
        ],
      );
    }
    if (top == null && bottom == null) {
      return const SizedBox(width: 34, height: 58);
    }
    return SizedBox(
      width: 34,
      height: 58,
      child: Column(
        children: [
          const SizedBox(height: 2),
          SizedBox(
            width: roomMemberStateIconSize,
            height: roomMemberStateIconSize,
            child: top,
          ),
          const Spacer(),
          SizedBox(
            width: roomMemberStateIconSize,
            height: roomMemberStateIconSize,
            child: bottom,
          ),
          const SizedBox(height: 2),
        ],
      ),
    );
  }
}

class _WaitingMemberIcon extends StatelessWidget {
  const _WaitingMemberIcon({required this.position});
  final int position;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'بالانتظار — رقم $position',
      child: const _RoomPngIcon('member_wait', size: roomMemberStateIconSize),
    );
  }
}

class _RegisteredProfileEditResult {
  const _RegisteredProfileEditResult({
    required this.avatar,
    required this.background,
    required this.city,
    required this.work,
    required this.realName,
    required this.gender,
    required this.birthday,
    required this.country,
    required this.bio,
    this.statusColor,
    required this.statusText,
    required this.socialStatus,
    this.social,
    this.profileImageBytes,
    this.removeProfileImage = false,
    this.bgStrength,
    this.bannerBytes,
  });

  final String avatar;
  final int background;
  /// قوة لون الخلفية (null = ما تتغير).
  final int? bgStrength;
  /// خلفية اسم جديدة تنرفع بس من تضغط «حفظ».
  final Uint8List? bannerBytes;
  final String city;
  final String work;
  final String realName;
  final String gender;
  final String birthday;
  final String country;
  final String bio;
  final String? statusColor;
  final String statusText;
  final String socialStatus;
  /// روابط التواصل (null = ما انحمّلت فما نغيّرها).
  final Map<String, String>? social;
  final List<int>? profileImageBytes;
  final bool removeProfileImage;
}

class _RegisteredProfileEditorPage extends StatefulWidget {
  const _RegisteredProfileEditorPage({
    required this.member,
    required this.initialAvatar,
    required this.profileImageUrl,
    this.initialTab = 0,
  });

  final Member member;
  final String initialAvatar;
  final String profileImageUrl;

  /// 0 معلومات، 1 صور، 2 اجتماعي — «صورة الملف» بنافذة «أنا» تفتح «صور».
  final int initialTab;

  @override
  State<_RegisteredProfileEditorPage> createState() =>
      _RegisteredProfileEditorPageState();
}

class _RegisteredProfileEditorPageState
    extends State<_RegisteredProfileEditorPage> {
  late String _avatar;
  late int _background;
  late int _bgStrength;
  Uint8List? _bannerBytes;
  Uint8List? _photoBytes;
  Color? _statusColor;
  bool _removePhoto = false;
  late final TextEditingController _cityController;
  late final TextEditingController _countryController;
  late final TextEditingController _workController;
  late final TextEditingController _realNameController;
  late final TextEditingController _bioController;
  late final TextEditingController _statusTextController;
  late String _gender;
  late String _socialStatus;
  DateTime? _birthday;

  bool get _isRoyal =>
      hasRoyalCard(widget.member.registeredProfileType);

  @override
  void initState() {
    super.initState();
    _avatar = widget.initialAvatar;
    final savedColor = widget.member.statusColor;
    if (savedColor != null) _statusColor = Color(savedColor);
    _background = _isRoyal ? widget.member.registeredBackground : 0;
    _bgStrength = widget.member.bgStrength;
    _cityController = TextEditingController(
      text: widget.member.registeredProfileCity,
    );
    _countryController = TextEditingController(
      text: widget.member.registeredProfileCountry,
    );
    _workController = TextEditingController(
      text: widget.member.registeredProfileWork,
    );
    _realNameController = TextEditingController(
      text: widget.member.registeredProfileRealName,
    );
    _bioController = TextEditingController(
      text: widget.member.registeredProfileBio,
    );
    _statusTextController = TextEditingController(
      text: widget.member.registeredProfileStatusText,
    );
    _gender = normalizeRegisteredProfileGender(
      widget.member.registeredProfileGender,
    );
    _socialStatus = normalizeRegisteredSocialStatus(
      widget.member.registeredProfileSocialStatus,
    );
    final date = normalizeRegisteredBirthday(
      widget.member.registeredProfileBirthday,
    );
    _birthday = date.isEmpty ? null : DateTime.tryParse(date);
    unawaited(_loadSocial());
  }

  /* ═══ تبويب «اجتماعي»: روابط التواصل ═══ */
  static const List<(String, String, String, IconData, Color)> _socialSites = [
    (
      'facebook',
      'Facebook',
      'https://www.facebook.com/username',
      Icons.facebook,
      Color(0xFF1877F2),
    ),
    (
      'instagram',
      'Instagram',
      'https://www.instagram.com/username',
      Icons.camera_alt_outlined,
      Color(0xFFD62976),
    ),
    (
      'youtube',
      'Youtube',
      'https://www.youtube.com/@username',
      Icons.play_arrow_rounded,
      Color(0xFFE62117),
    ),
    ('x', 'X', 'https://twitter.com/username', Icons.close, Color(0xFF000000)),
    (
      'tiktok',
      'Tiktok',
      'https://tiktok.com/@username',
      Icons.music_note_rounded,
      Color(0xFF111111),
    ),
  ];
  final Map<String, TextEditingController> _socialControllers = {
    for (final site in _socialSites) site.$1: TextEditingController(),
  };
  final Map<String, bool> _socialEnabled = {
    for (final site in _socialSites) site.$1: false,
  };
  bool _socialLoaded = false;

  /// تاريخ انتهاء الاسم المسجل (ملّي ثانية) — «تاريخ الانتهاء : N يوم».
  int _expiresAt = 0;

  Future<void> _loadSocial() async {
    final client = roohClient;
    if (client == null) return;
    try {
      final response = await client.fetchRegisteredProfile(widget.member.id);
      final profile = response['profile'];
      if (!mounted) return;
      if (response['ok'] != true || profile is! Map) {
        setState(() => _socialLoaded = true);
        return;
      }
      final social = profile['social'];
      setState(() {
        _expiresAt = (profile['expiresAt'] as num?)?.toInt() ?? 0;
        if (social is Map) {
          for (final site in _socialSites) {
            final link = (social[site.$1] ?? '').toString();
            _socialControllers[site.$1]!.text = link;
            _socialEnabled[site.$1] = link.isNotEmpty;
          }
        }
        _socialLoaded = true;
      });
    } catch (_) {}
  }

  Map<String, String> _socialLinks() => {
    for (final site in _socialSites)
      if (_socialEnabled[site.$1] == true &&
          _socialControllers[site.$1]!.text.trim().isNotEmpty)
        site.$1: _socialControllers[site.$1]!.text.trim(),
  };

  Widget _socialSiteLogo(String key, IconData icon, Color color) {
    final asset = switch (key) {
      'facebook' => 'assets/reference_icons/fb.png',
      'instagram' => 'assets/reference_icons/inst.png',
      'youtube' => 'assets/reference_icons/yt.png',
      'x' => 'assets/reference_icons/twt.png',
      _ => null,
    };
    if (asset != null) {
      return Image.asset(asset, width: 34, height: 34);
    }
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: const Color(0xFF333333), width: 1.2),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 19, color: Colors.white),
    );
  }

  List<Widget> _editorSocialTab() => [
    if (!_socialLoaded)
      const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      )
    else
      for (final site in _socialSites) ...[
        InkWell(
          onTap: () => setState(
            () => _socialEnabled[site.$1] = !(_socialEnabled[site.$1] ?? false),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Icon(
                    _socialEnabled[site.$1] == true
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    size: 26,
                    color: _socialEnabled[site.$1] == true
                        ? activeRoomTheme.interfaceColor
                        : const Color(0xFF333333),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    site.$2,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF222222),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Container(
          height: 52,
          decoration: _editorBoxDecoration.copyWith(
            color: _socialEnabled[site.$1] == true
                ? Colors.white
                : const Color(0xFFCFCFCF),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _socialControllers[site.$1],
                    enabled: _socialEnabled[site.$1] == true,
                    keyboardType: TextInputType.url,
                    maxLength: 160,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      hintText: site.$3,
                      hintStyle: const TextStyle(
                        color: Color(0xFFE4E4E4),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                      counterText: '',
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // شعار الموقع الدائري مثل المرجع.
                _socialSiteLogo(site.$1, site.$4, site.$5),
              ],
            ),
          ),
        ),
      ],
    const SizedBox(height: 18),
  ];

  bool _isGifBytes(List<int> bytes) =>
      bytes.length >= 6 &&
      (String.fromCharCodes(bytes.take(6)) == 'GIF87a' ||
          String.fromCharCodes(bytes.take(6)) == 'GIF89a');

  Future<void> _pickPhoto() async {
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'gif'],
        withData: true,
      );
      if (selection == null) return;
      final original = selection.files.single.bytes;
      if (original == null || original.isEmpty) {
        throw StateError('تعذرت قراءة الصورة');
      }
      if (!mounted) return;
      // لا نقص GIF لأن القص يحوله إلى صورة ثابتة ويفقد الحركة.
      final bytes = _isGifBytes(original)
          ? original
          : await cropProfilePhoto(context, original);
      if (bytes == null || !mounted) return;
      if (bytes.isEmpty || bytes.length > registeredProfileImageMaxBytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الحد الأقصى لصورة الملف 2 ميغابايت')),
        );
        return;
      }
      setState(() {
        _photoBytes = bytes;
        _removePhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر اختيار الصورة')));
    }
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, now.month, now.day),
      helpText: 'اختيار تاريخ الميلاد',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _birthday = DateTime(selected.year, selected.month, selected.day);
    });
  }

  String _birthdayIso() {
    final value = _birthday;
    if (value == null) return '';
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }

  String _birthdayLabel() {
    final value = _birthday;
    if (value == null) return 'غير محدد';
    return '${value.day.toString().padLeft(2, '0')}/'
        '${value.month.toString().padLeft(2, '0')}/'
        '${value.year}';
  }

  @override
  void dispose() {
    _cityController.dispose();
    _countryController.dispose();
    _workController.dispose();
    _realNameController.dispose();
    _bioController.dispose();
    _statusTextController.dispose();
    for (final controller in _socialControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _fallbackAvatar() => Container(
    color: const Color(0xFFE8EDF2),
    alignment: Alignment.center,
    child: avatarVisual(_avatar, size: 88),
  );

  Widget _photoPreview() {
    if (_photoBytes != null) {
      return Image.memory(
        _photoBytes!,
        width: 104,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackAvatar(),
      );
    }
    if (!_removePhoto && widget.profileImageUrl.isNotEmpty) {
      return Image.network(
        widget.profileImageUrl,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        width: 104,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackAvatar(),
      );
    }
    return _fallbackAvatar();
  }

  void _save() {
    Navigator.of(context).pop(
      _RegisteredProfileEditResult(
        avatar: _avatar,
        background: _background,
        city: _cityController.text.trim(),
        work: _workController.text.trim(),
        realName: _realNameController.text.trim(),
        gender: _gender,
        birthday: _birthdayIso(),
        country: _countryController.text.trim(),
        bio: _bioController.text.trim(),
        statusColor: widget.member.registeredProfileType == 'premium'
            ? (_statusColor == null ? '' : GlowColorPicker.hex(_statusColor!)) : null,
        statusText: _statusTextController.text.trim(),
        socialStatus: _socialStatus,
        social: _socialLoaded ? _socialLinks() : null,
        profileImageBytes: _photoBytes,
        removeProfileImage: _removePhoto,
        bgStrength: _isRoyal ? _bgStrength : null,
        bannerBytes: _bannerBytes,
      ),
    );
  }

  Future<void> _pickBanner() async {
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'gif'],
        withData: true,
      );
      if (selection == null) return;
      final original = selection.files.single.bytes;
      if (original == null || original.isEmpty) {
        throw StateError('تعذرت قراءة الخلفية');
      }
      if (!mounted) return;
      // GIF يبقى كما هو حتى يحافظ على الحركة؛ الصور الثابتة تقبل القص.
      final bytes = _isGifBytes(original)
          ? original
          : await cropProfilePhoto(context, original, banner: true);
      if (bytes == null || !mounted) return;
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الحد الأقصى لخلفية الملف 5 ميغابايت')),
        );
        return;
      }
      setState(() => _bannerBytes = bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر اختيار الخلفية')));
    }
  }

  /// النموذج الحي فوك التبويبات: اسمك وخلفيتك وصورتك وحالتك مثل ما تطلع
  /// بقائمة الأعضاء — ولا شي يتغير إلا من تضغط «حفظ».
  Widget _livePreview() => Container(
    color: _editorTint,
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _hasPendingChanges
              ? 'نموذج حي — التعديلات تنحفظ من تضغط «حفظ»'
              : 'نموذج حي — شكل اسمك بقائمة الأعضاء',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF55616C), fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _statusTextController,
          builder: (_, _, _) => _backgroundPreviewRow(_background, preview: true),
        ),
      ],
    ),
  );

  bool get _hasPendingChanges =>
      _bannerBytes != null || _photoBytes != null || _removePhoto ||
      _bgStrength != widget.member.bgStrength ||
      (_isRoyal && _background != widget.member.registeredBackground) ||
      _statusTextController.text.trim() != widget.member.registeredProfileStatusText.trim() ||
      _statusColor?.toARGB32() != widget.member.statusColor;

  /* ═══════════ شاشة «تعديل ملفي» بشكل المرجع ═══════════
   * شريط بسهم رجوع، تبويبات (معلومات / صور)، كل حقل عنوانه فوكه يمين
   * ومربع أبيض بحواف دائرية وأيقونة دائرية، وجوّه شريط «حفظ / الغاء». */
  late int _editorTab = widget.initialTab.clamp(0, 2).toInt();

  Color get _editorTint =>
      Color.lerp(Colors.white, activeRoomTheme.interfaceColor, .14)!;

  Widget _editorIcon(IconData icon) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF93AFCB),
      border: Border.all(color: const Color(0xFF4F5B66), width: 1.4),
    ),
    alignment: Alignment.center,
    child: Icon(icon, size: 17, color: Colors.white),
  );

  Widget _editorLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Text(
      label,
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      style: const TextStyle(fontSize: 16, color: Color(0xFF3F3F3F)),
    ),
  );

  BoxDecoration get _editorBoxDecoration => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: const Color(0xFFC6C6C6), width: 1.6),
  );

  static const TextStyle _editorValueStyle = TextStyle(
    fontSize: 16.5,
    fontWeight: FontWeight.w800,
    color: Color(0xFF222222),
  );

  Widget _editorField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required int maxLength,
    int maxLines = 1,
    String hint = '',
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _editorLabel(label),
      Container(
        constraints: BoxConstraints(minHeight: maxLines == 1 ? 52 : 86),
        decoration: _editorBoxDecoration,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: Directionality(
          textDirection: roohUiDirection,
          child: Row(
            crossAxisAlignment: maxLines == 1
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: maxLines == 1 ? 0 : 10),
                child: _editorIcon(icon),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  maxLength: maxLength,
                  minLines: 1,
                  maxLines: maxLines,
                  style: _editorValueStyle,
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: const TextStyle(
                      color: Color(0xFFBDBDBD),
                      fontWeight: FontWeight.w500,
                    ),
                    counterText: '',
                    isDense: true,
                    // بلا تعبئة الثيم العام (كانت تطلع رقعة ملوّنة جوّه
                    // المربع الأبيض) — المربع أبيض نظيف مثل المرجع.
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  /// حقل اختيار (الجنس / الحالة الاجتماعية / تاريخ الميلاد): نفس شكل
  /// الحقل النصي بس يفتح قائمة.
  Widget _editorPicker({
    required String label,
    required IconData icon,
    required String value,
    required VoidCallback onTap,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _editorLabel(label),
      InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: _editorBoxDecoration,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Directionality(
            textDirection: roohUiDirection,
            child: Row(
              children: [
                _editorIcon(icon),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value.isEmpty ? '..' : value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: _editorValueStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Future<void> _pickFromList(
    String title,
    List<String> values,
    String current,
    ValueChanged<String> onPicked,
  ) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: SimpleDialog(
          title: Text(title),
          children: [
            for (final value in values)
              SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(value),
                child: Row(
                  children: [
                    Icon(
                      value == current
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: activeRoomTheme.barColor,
                    ),
                    const SizedBox(width: 10),
                    Text(value, style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) onPicked(picked);
  }

  Widget _editorTabButton(int index, String label) {
    final selected = _editorTab == index;
    final bar = activeRoomTheme.interfaceColor;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _editorTab = index),
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? null : Colors.white,
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [bar, Color.lerp(bar, Colors.black, .14)!],
                  )
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: selected
                  ? activeRoomTheme.barTextColor
                  : const Color(0xFF222222),
            ),
          ),
        ),
      ),
    );
  }

  Widget _editorBarButton(String label, VoidCallback onTap) => Material(
    color: Color.lerp(activeRoomTheme.interfaceColor, Colors.black, .22),
    borderRadius: BorderRadius.circular(5),
    child: InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: SizedBox(
        width: 96,
        height: 44,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: activeRoomTheme.barTextColor,
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _editorInfoTab() => [
    _editorField(
      label: 'الاسم',
      icon: Icons.badge_rounded,
      controller: _realNameController,
      maxLength: 40,
    ),
    _editorPicker(
      label: 'الجنس',
      icon: Icons.wc_rounded,
      value: _gender,
      onTap: () => _pickFromList(
        'الجنس',
        const ['ذكر', 'أنثى', 'غير محدد'],
        _gender,
        (value) => setState(() => _gender = value),
      ),
    ),
    _editorPicker(
      label: 'تاريخ الميلاد',
      icon: Icons.cake_rounded,
      value: _birthday == null ? '' : _birthdayLabel(),
      onTap: _pickBirthday,
    ),
    if (_birthday != null)
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(() => _birthday = null),
          child: const Text('مسح تاريخ الميلاد'),
        ),
      ),
    _editorField(
      label: 'الجنسية',
      icon: Icons.flag_rounded,
      controller: _countryController,
      maxLength: 48,
    ),
    _editorField(
      label: 'مقيم في',
      icon: Icons.location_on_rounded,
      controller: _cityController,
      maxLength: 48,
    ),
    _editorPicker(
      label: 'الحالة الاجتماعية',
      icon: Icons.favorite_border_rounded,
      value: _socialStatus,
      onTap: () => _pickFromList(
        'الحالة الاجتماعية',
        registeredSocialStatuses.toList(),
        _socialStatus,
        (value) => setState(() => _socialStatus = value),
      ),
    ),
    _editorField(
      label: 'العمل',
      icon: Icons.work_rounded,
      controller: _workController,
      maxLength: 64,
    ),
    _editorField(
      label: 'عني',
      icon: Icons.chat_bubble_rounded,
      controller: _bioController,
      maxLength: 240,
      maxLines: 4,
      hint: 'عني',
    ),
    _editorField(
      label: 'الحالة (تظهر تحت الاسم)',
      icon: Icons.short_text_rounded,
      controller: _statusTextController,
      maxLength: 80,
    ),
    if (widget.member.registeredProfileType == 'premium') ...[
      _editorLabel('لون الحالة تحت الاسم'),
      Wrap(spacing: 4, children: [
        for (final preset in GlowColorPicker.presets)
          IconButton(tooltip: preset.$1.split(' ').first,
            onPressed: () => setState(() => _statusColor = preset.$2),
            icon: Icon(_statusColor == preset.$2 ? Icons.check_circle : Icons.circle,
                color: preset.$2, shadows: const [Shadow(color: Colors.grey, blurRadius: 3)])),
        TextButton(onPressed: () => setState(() => _statusColor = null), child: const Text('الافتراضي')),
        // «ألوان المميز سويها بالهاتف هم» (v6.59.66): نفس عجلة الحاسبة الكاملة.
        TextButton.icon(
          onPressed: () async {
            var picked = _statusColor ?? const Color(0xFF757575);
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('لون الحالة', textAlign: TextAlign.center),
                content: SingleChildScrollView(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: ColorWheelPicker(
                      initial: picked,
                      size: 220,
                      showPalette: true,
                      onChanged: (color) => picked = color,
                    ),
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('الغاء')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('موافق')),
                ],
              ),
            );
            if (ok == true && mounted) setState(() => _statusColor = picked);
          },
          icon: const Icon(Icons.palette_outlined),
          label: const Text('كل الألوان'),
        ),
      ]),
    ],
    const SizedBox(height: 18),
    // زر «تغيير كلمة المرور» مثل المرجع: أبيض بإطار غامق وظل خفيف.
    if (roohClient != null)
      Material(
        color: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: Color(0xFF333333), width: 1.2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => unawaited(
            Navigator.of(context).push(
              roohPageRoute<void>(
                builder: (_) => ChangePasswordScreen(client: roohClient!),
              ),
            ),
          ),
          child: const SizedBox(
            height: 50,
            child: Center(
              child: Text(
                'تغيير كلمة المرور',
                style: TextStyle(fontSize: 16, color: Color(0xFF222222)),
              ),
            ),
          ),
        ),
      ),
    if (_expiresAt > 0)
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'تاريخ الانتهاء : '),
              TextSpan(
                text: '${math.max(0, (DateTime.fromMillisecondsSinceEpoch(_expiresAt).difference(DateTime.now()).inHours / 24).ceil())}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const TextSpan(text: ' يوم'),
            ],
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
        ),
      ),
    const SizedBox(height: 18),
  ];

  Widget _backgroundPreviewRow(int index, {bool preview = false, Uint8List? bannerBytes}) {
    final live = roohClient?.memberByDevice(widget.member.deviceId) ?? widget.member;
    bannerBytes ??= preview ? _bannerBytes : null;
    final banner = preview && index == live.registeredBackground ? live.banner : '';
    final filter = roomCardBackgroundFilter(_isRoyal ? _bgStrength : 76);
    final asset = registeredBackgroundAssetPath(index);
    final selected = _background == index;
    final status = _statusTextController.text.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: preview ? null : () => setState(() {
          _background = index;
          _bannerBytes = null; // خلفية جاهزة بدل الصورة الجديدة
        }),
        child: Container(
          height: 76,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? activeRoomTheme.interfaceColor
                  : const Color(0xFFDADADA),
              width: selected ? 3 : 1.2,
            ),
            image: bannerBytes != null
                ? DecorationImage(image: MemoryImage(bannerBytes), fit: BoxFit.cover, colorFilter: filter)
                : banner.isNotEmpty
                ? DecorationImage(image: roohSmallNetImage('${roohClient!.httpBase}$banner', size: 720, headers: roohClient!.privateMediaHeaders), fit: BoxFit.cover, colorFilter: filter)
                : asset == null
                ? null
                : DecorationImage(image: AssetImage(asset), fit: BoxFit.cover, colorFilter: filter),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFFFD54F),
                      width: 2.4,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: 104,
                      height: 104,
                      child: _photoPreview(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.member.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: memberNameColor(widget.member),
                        ),
                      ),
                      Text(
                        status.isEmpty
                            ? (index == 0 ? 'بدون خلفية' : 'خلفية $index')
                            : status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _statusColor ?? const Color(0xFF757575),
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected && !preview)
                  Icon(
                    Icons.check_circle,
                    color: activeRoomTheme.interfaceColor,
                    size: 24,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photosList() {
    final header = _editorPhotosTab();
    return ListView.builder(
      key: const PageStorageKey('profilePhotos'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      itemCount: header.length + (_isRoyal ? registeredBackgroundCount + 1 : 0),
      itemBuilder: (_, index) => index < header.length
          ? header[index] : _backgroundPreviewRow(index - header.length),
    );
  }

  List<Widget> _editorPhotosTab() => [
    if (widget.member.registeredProfileType == 'premium') ...[
      _editorLabel('صورة خلفية الاسم'),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          FilledButton.icon(
            onPressed: _pickBanner,
            icon: const Icon(Icons.panorama_outlined),
            label: Text(_bannerBytes == null ? 'اختيار صورة خلفية' : 'تغيير الصورة'),
          ),
          if (_bannerBytes != null)
            OutlinedButton(
              onPressed: () => setState(() => _bannerBytes = null),
              child: const Text('إلغاء الصورة الجديدة'),
            ),
        ],
      ),
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text(
          'بعد الاختيار تكدر تقرّبها وتبعّدها وتسحبها يمين ويسار',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF66727D), fontSize: 13),
        ),
      ),
    ],
    if (_isRoyal) ...[
      _editorLabel('قوة لون الخلفية'),
      Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          children: [
            const Text('شفافة', style: TextStyle(fontSize: 13)),
            Expanded(
              child: Slider(
                value: _bgStrength.toDouble(),
                min: 10,
                max: 100,
                divisions: 18,
                label: '$_bgStrength%',
                onChanged: (v) => setState(() => _bgStrength = v.round()),
              ),
            ),
            const Text('قوية', style: TextStyle(fontSize: 13)),
          ],
        ),
      ),
    ],
    if (widget.member.registeredProfileType == 'premium' && roohClient != null)
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: OutlinedButton.icon(
          onPressed: () async {
            await showProfileStories(context, roohClient!, widget.member, edit: true);
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.video_call_outlined),
          label: const Text('نشر ستوري'),
        ),
      ),
    const SizedBox(height: 18),
    Center(
      child: Container(
        width: 190,
        height: 190,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFC6C6C6), width: 1.6),
        ),
        clipBehavior: Clip.antiAlias,
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(width: 104, height: 104, child: _photoPreview()),
        ),
      ),
    ),
    const SizedBox(height: 14),
    Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FilledButton.icon(onPressed: _pickPhoto, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('اختيار صورة الملف')),
        if (widget.profileImageUrl.isNotEmpty || _photoBytes != null) ...[
          const SizedBox(width: 10),
          _editorBarButton(
            'حذف',
            () => setState(() {
              _photoBytes = null;
              _removePhoto = true;
            }),
          ),
        ],
      ],
    ),
    const SizedBox(height: 8),
    Text(
      _isRoyal
          ? 'تظهر صورتك في قائمة الأعضاء داخل المربع.'
          : 'تظهر صورتك عند فتح ملفك الشخصي فقط.',
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Color(0xFF66727D), fontSize: 13),
    ),
    if (_isRoyal) ...[
      _editorLabel('خلفية البطاقة'),
    ],
    const SizedBox(height: 18),
  ];

  /* ═══ «صورة الملف» بالحاسبة — ترتيب خاص مو مثل الهاتف (v6.59.64) ═══
   * المستخدم: «اريد مرتبة مال PC مختلفة: رفع صورة خلفية ويظهر نموذج،
   * ومال مقص وقرب وبعد … ونموذج خلفية الاسم يظهر الصورة او الايقونة اذا
   * ماعنده صورة، والحالة واسم الشخص بلونه — نفس مال الروم نموذج العضو».
   * نافذة بيضة بمجاميع (مثل نوافذ ويندوز): النموذج فوك (نفس صف العضو
   * بقائمة الغرفة بالضبط)، صورة الملف، صورة خلفية الاسم، الخلفيات الجاهزة.
   * القص والتقريب والتحريك من نافذة القص نفسها. وتنحفظ بـ«حفظ». */
  static const Color _dpLine = Color(0xFFBDBDBD);
  static const Color _dpInk = Color(0xFF1E1E1E);

  Widget _dpGroup(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
          decoration: BoxDecoration(
            border: Border.all(color: _dpLine),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
        Positioned(
          right: 10,
          top: 0,
          child: ColoredBox(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                title,
                textDirection: TextDirection.rtl,
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF2E5C9A)),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _dpButton(String label, VoidCallback? onTap, {bool primary = false}) =>
      MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 26,
            constraints: const BoxConstraints(minWidth: 86),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: onTap == null
                    ? const [Color(0xFFF2F2F2), Color(0xFFE2E2E2)]
                    : primary
                    ? const [Color(0xFFFFFFFF), Color(0xFFDCE9F7)]
                    : const [Color(0xFFFFFFFF), Color(0xFFE6E6E6)],
              ),
              border: Border.all(color: const Color(0xFF9C9C9C)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: onTap == null ? const Color(0xFF9A9A9A) : const Color(0xFF111111),
              ),
            ),
          ),
        ),
      );

  /// النموذج: نفس صف العضو بقائمة الغرفة (الحاسبة) — الصورة أو الأيقونة،
  /// الاسم بلونه وتوهجه، الحالة بلونها، أيقونة الحالة، والشارة (الرتبة)،
  /// فوك خلفية الاسم المختارة (صورة جديدة / المرفوعة / الجاهزة).
  Widget _dpMemberPreview() {
    final member = roohClient?.memberByDevice(widget.member.deviceId) ?? widget.member;
    final asset = _isRoyal ? registeredBackgroundAssetPath(_background) : null;
    final banner = _background == member.registeredBackground ? member.banner : '';
    final filter = roomCardBackgroundFilter(_isRoyal ? _bgStrength : 76);
    final ImageProvider? bg = _bannerBytes != null
        ? MemoryImage(_bannerBytes!)
        : banner.isNotEmpty && roohClient != null
        ? roohSmallNetImage('${roohClient!.httpBase}$banner', size: 720, headers: roohClient!.privateMediaHeaders)
        : asset == null
        ? null
        : AssetImage(asset);
    final hasPhoto = _photoBytes != null ||
        (!_removePhoto && widget.profileImageUrl.isNotEmpty);
    final withBg = bg != null;
    final status = normalizeRegisteredProfileDisplayText(_statusTextController.text);
    final rowHeight = withBg
        ? _kDesktopMemberImageRowHeight
        : status.isNotEmpty
        ? _kDesktopMemberStatusRowHeight
        : _kDesktopMemberRowHeight;
    final avatarSize = hasPhoto ? (withBg ? 48.0 : 40.0) : (withBg ? 36.0 : 30.0);
    final statusAsset = memberStatusIconAsset(member.status);
    final badgeAsset = member.registered
        ? registeredProfileBadgeAsset(member.registeredProfileType)
        : null;
    final royalBadge = hasRoyalCard(member.registeredProfileType);
    final avatarText = _avatar.trim();
    Widget avatar;
    if (hasPhoto) {
      avatar = FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: 104, height: 104, child: _photoPreview()),
      );
    } else if (avatarText.isEmpty) {
      avatar = _RoomPngIcon('member_default', size: avatarSize);
    } else {
      avatar = avatarVisual(avatarText, size: avatarSize, fit: BoxFit.contain,
          textStyle: const TextStyle(fontSize: 25));
    }
    return Container(
      height: rowHeight,
      decoration: BoxDecoration(
        color: activeRoomTheme.chatColor,
        border: Border.all(color: const Color(0xFFE3E3E3)),
        image: bg == null
            ? null
            : DecorationImage(
                image: bg,
                fit: BoxFit.contain,
                alignment: Alignment.centerRight,
                colorFilter: filter,
              ),
      ),
      padding: const EdgeInsets.only(left: 4, right: 2),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            SizedBox(
              width: avatarSize + 4,
              child: Center(
                child: SizedBox(
                  width: avatarSize,
                  height: avatarSize,
                  child: ClipRect(child: avatar),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name,
                    textDirection: TextDirection.rtl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: memberListNameWeight(member),
                      color: memberNameColor(member),
                      height: 1.15,
                      shadows: memberGlowShadows(member),
                    ),
                  ),
                  if (status.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 12,
                          color: _statusColor ?? Color(member.statusColor ?? 0xFF6F6F6F),
                          height: 1.15,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 50,
              child: Center(
                child: statusAsset == null
                    ? null
                    : Image.asset(statusAsset, width: 26, height: 26, fit: BoxFit.contain),
              ),
            ),
            SizedBox(
              width: 30,
              height: rowHeight - 2,
              child: badgeAsset == null
                  ? null
                  : Align(
                      alignment: Alignment.topCenter,
                      child: Transform.scale(
                        scale: member.badgeScale,
                        alignment: Alignment.topCenter,
                        child: Image(
                          image: member.badge.isEmpty || roohClient == null
                              ? AssetImage(badgeAsset)
                              : roohSmallNetImage('${roohClient!.httpBase}${member.badge}'),
                          errorBuilder: (_, _, _) => Image.asset(badgeAsset,
                              width: 22, height: royalBadge ? 28 : 22, fit: BoxFit.contain),
                          width: 22,
                          height: royalBadge ? 28 : 22,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _desktopPhotosWindow() {
    final premium = widget.member.registeredProfileType == 'premium';
    final hasPhoto = _photoBytes != null ||
        (!_removePhoto && widget.profileImageUrl.isNotEmpty);
    final live = roohClient?.memberByDevice(widget.member.deviceId) ?? widget.member;
    final hasBanner = _bannerBytes != null ||
        (live.banner.isNotEmpty && _background == live.registeredBackground);
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        textDirection: TextDirection.rtl,
        style: const TextStyle(fontSize: 11.5, color: Color(0xFF6A6A6A)),
      ),
    );
    return Material(
      color: Colors.white,
      child: Column(
        children: [
          DesktopWindowTitleBar(
            title: 'صورة الملف وخلفية الاسم',
            onClose: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _statusTextController,
              builder: (_, _, _) => ListView(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                children: [
                  _dpGroup('النموذج — شكلك بقائمة الغرفة', [_dpMemberPreview()]),
                  _dpGroup('صورة الملف', [
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 96,
                            height: 96,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F4F4),
                              border: Border.all(color: _dpLine),
                            ),
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(width: 104, height: 104, child: _photoPreview()),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _dpButton(hasPhoto ? 'تغيير الصورة' : 'رفع صورة', _pickPhoto, primary: true),
                                    if (hasPhoto)
                                      _dpButton('حذف الصورة', () => setState(() {
                                        _photoBytes = null;
                                        _removePhoto = true;
                                      })),
                                  ],
                                ),
                                hint('بعد ما تختار الصورة تنفتح نافذة القص: قرّب وبعّد '
                                    '(الشريط أو عجلة الماوس) وحرّكها بالأسهم أو بالسحب.'),
                                hint(hasPhoto
                                    ? 'بالنموذج فوك تطلع صورتك بمكان الأيقونة.'
                                    : 'ماكو صورة — بالنموذج تطلع أيقونتك.'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                  if (premium)
                    _dpGroup('صورة خلفية الاسم', [
                      Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F4F4),
                          border: Border.all(color: _dpLine),
                          image: _bannerBytes != null
                              ? DecorationImage(image: MemoryImage(_bannerBytes!), fit: BoxFit.cover)
                              : hasBanner && roohClient != null
                              ? DecorationImage(
                                  image: roohSmallNetImage('${roohClient!.httpBase}${live.banner}', size: 720, headers: roohClient!.privateMediaHeaders),
                                  fit: BoxFit.cover)
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: hasBanner
                            ? null
                            : const Text('ماكو صورة خلفية',
                                style: TextStyle(fontSize: 12, color: Color(0xFF8A8A8A))),
                      ),
                      const SizedBox(height: 8),
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _dpButton(hasBanner ? 'تغيير صورة الخلفية' : 'رفع صورة للخلفية', _pickBanner,
                                primary: true),
                            if (_bannerBytes != null)
                              _dpButton('الغاء الصورة الجديدة', () => setState(() => _bannerBytes = null)),
                          ],
                        ),
                      ),
                      hint('القص والتقريب والتبعيد والتحريك يمين ويسار من نافذة القص.'),
                    ]),
                  // «خيار رفع الستوري ماكو؟» (v6.59.65): نشر ستوري (صورة أو
                  // فيديو) ومشاهدة/حذف ستورياتي — للمميز.
                  _dpGroup('الستوري', [
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _dpButton(
                            'اضافة ستوري',
                            premium && roohClient != null
                                ? () async {
                                    await showProfileStories(context, roohClient!, widget.member, edit: true);
                                    if (mounted) setState(() {});
                                  }
                                : null,
                            primary: true,
                          ),
                          if (live.storyIds.isNotEmpty && roohClient != null)
                            _dpButton('ستورياتي (${live.storyIds.length})', () async {
                              await showProfileStories(context, roohClient!, live);
                              if (mounted) setState(() {});
                            }),
                        ],
                      ),
                    ),
                    hint(premium
                        ? 'صورة أو فيديو — تطلع حلقة ملونة على صورتك بقائمة الأعضاء.'
                        : 'الستوري للاسم المميز فقط.'),
                  ]),
                  if (_isRoyal) ...[
                    _dpGroup('قوة لون الخلفية', [
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Row(
                          children: [
                            const Text('شفافة', style: TextStyle(fontSize: 12, color: _dpInk)),
                            Expanded(
                              child: Slider(
                                value: _bgStrength.toDouble().clamp(10.0, 100.0),
                                min: 10,
                                max: 100,
                                divisions: 18,
                                label: '$_bgStrength%',
                                onChanged: (v) => setState(() => _bgStrength = v.round()),
                              ),
                            ),
                            const Text('قوية', style: TextStyle(fontSize: 12, color: _dpInk)),
                          ],
                        ),
                      ),
                    ]),
                    _dpGroup('خلفيات جاهزة', [
                      SizedBox(
                        height: 220,
                        child: GridView.builder(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 5,
                            crossAxisSpacing: 5,
                            childAspectRatio: 3.6,
                          ),
                          itemCount: registeredBackgroundCount + 1,
                          itemBuilder: (_, index) {
                            final asset = registeredBackgroundAssetPath(index);
                            final selected = _bannerBytes == null && _background == index;
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _background = index;
                                  _bannerBytes = null;
                                }),
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(
                                      color: selected ? const Color(0xFF2E73C6) : const Color(0xFFC8C8C8),
                                      width: selected ? 2.4 : 1,
                                    ),
                                    image: asset == null
                                        ? null
                                        : DecorationImage(image: AssetImage(asset), fit: BoxFit.cover),
                                  ),
                                  child: asset == null
                                      ? const Text('بدون خلفية',
                                          style: TextStyle(fontSize: 11, color: Color(0xFF555555)))
                                      : null,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ]),
                  ],
                ],
              ),
            ),
          ),
          Container(
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFFF0F0F0),
              border: Border(top: BorderSide(color: Color(0xFFD5D5D5))),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _hasPendingChanges ? 'التغييرات تنحفظ من تضغط «حفظ»' : '',
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF6A6A6A)),
                    ),
                  ),
                  _dpButton('الغاء', () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 8),
                  _dpButton('حفظ', _save, primary: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (roohDesktop && widget.initialTab == 1) return _desktopPhotosWindow();
    final theme = activeRoomTheme;
    final bar = theme.interfaceColor;
    final barText = theme.barTextColor;
    return Scaffold(
      backgroundColor: _editorTint,
      body: Column(
        children: [
          Material(
            color: bar,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 50,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.of(context).maybePop(),
                        child: SizedBox(
                          width: 54,
                          height: 46,
                          child: Center(
                            child: Image.asset(
                              'assets/reference_icons/back.png',
                              width: 32,
                              height: 32,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 30,
                        color: barText.withValues(alpha: .35),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            'تعديل ملفي',
                            style: TextStyle(
                              color: barText,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 55),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Color.lerp(bar, Colors.black, .14)!,
                  width: 3,
                ),
              ),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  _editorTabButton(0, 'معلومات'),
                  _editorTabButton(2, 'اجتماعي'),
                  _editorTabButton(1, 'صور'),
                ],
              ),
            ),
          ),
          // «النموذج الحي يظهر فقط بحقل الصور» — بتبويب «صور» بس، بالحاسبة
          // والهاتف (6.59.81: قبل بالهاتف جان يطلع حتى بمعلومات واجتماعي).
          if (_editorTab == 1) _livePreview(),
          Expanded(
            child: _editorTab == 1 ? _photosList() : ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              children: _editorTab == 0 ? _editorInfoTab() : _editorSocialTab(),
            ),
          ),
          Material(
            color: bar,
            child: SafeArea(
              top: false,
              child: Container(
                height: 58,
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Color.lerp(bar, Colors.black, .14)!,
                      width: 2,
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Directionality(
                  textDirection: roohUiDirection,
                  child: Row(
                    children: [
                      _editorBarButton('حفظ', _save),
                      const SizedBox(width: 8),
                      _editorBarButton(
                        'الغاء',
                        () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({required this.selected, required this.onPick});
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: kAvatarChoices.map((avatar) {
        final on = avatar == selected;
        return GestureDetector(
          onTap: () => onPick(avatar),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? kPink : kCardSoft,
              border: Border.all(
                color: on ? kPink : kBorder,
                width: on ? 2 : 1,
              ),
            ),
            child: avatarVisual(avatar, size: 34),
          ),
        );
      }).toList(),
    );
  }
}


class _RoyalEntryBanner extends StatelessWidget {
  const _RoyalEntryBanner({super.key, required this.name});
  final String name;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0.0, end: 1.0),
    duration: const Duration(milliseconds: 650),
    curve: Curves.easeOutCubic,
    builder: (context, value, child) => Opacity(
      opacity: value, child: Transform.scale(scale: 0.87 + value * 0.13, child: child),
    ),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [
          Color(0xFF392407), Color(0xFFB78423), Color(0xFFFFE6A0),
          Color(0xFFB78423), Color(0xFF392407),
        ]),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFF1B9), width: 2),
        boxShadow: const [BoxShadow(color: Color(0xCCDAAB43), blurRadius: 22, spreadRadius: 1)],
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: const Color(0xFF211604), borderRadius: BorderRadius.circular(10)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('✦  👑  ✦', style: TextStyle(fontSize: 30, color: Color(0xFFFFDA71))),
          const Text('دخـــول مــــلــكــي', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFFFFE6A0))),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
        ]),
      ),
    ),
  );
}

class _DesktopAudioMeters extends StatefulWidget {
  const _DesktopAudioMeters({required this.client});
  final VoiceClient client;
  @override
  State<_DesktopAudioMeters> createState() => _DesktopAudioMetersState();
}
class _DesktopAudioMetersState extends State<_DesktopAudioMeters> {
  Timer? _timer;
  bool _sampling = false;
  double _mic = 0.0, _speaker = 0.0;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => unawaited(_sample()));
  }
  Future<void> _sample() async {
    if (_sampling || !mounted) return;
    _sampling = true;
    try {
      final levels = await widget.client.sampleDesktopAudioLevels();
      if (!mounted) return;
      setState(() { _mic = levels.$1; _speaker = levels.$2; });
    } finally { _sampling = false; }
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  Widget meter(String label, double value) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(mainAxisSize: MainAxisSize.min, children: List.generate(6, (i) => Container(
        width: 4, height: 7.0 + i * 3, margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: math.sqrt(value) * 6 > i ? const Color(0xFFD1D4D6) : const Color(0xFF526267),
          borderRadius: BorderRadius.circular(1),
        ),
      ))),
      Text(label, style: const TextStyle(fontSize: 9, color: Color(0xFFD1D4D6))),
    ],
  );
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Tooltip(message: 'مستوى المايك', child: meter('مايك', _mic)),
      const SizedBox(width: 5),
      Tooltip(
        message: widget.client.usesWindowsDirectAudio && widget.client.micOn
            ? 'مستوى صوت الجهاز المرسل' : 'مستوى الصوت المستقبَل',
        child: meter(widget.client.usesWindowsDirectAudio && widget.client.micOn ? 'أغاني' : 'صوت', _speaker),
      ),
    ]),
  );
}
