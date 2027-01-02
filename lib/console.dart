import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'glow_color_picker.dart';
import 'moving_name_editor.dart';
import 'voice_client.dart' show parseSupportNameColor;
import 'dart:convert';

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';
import 'room_schedule_policy.dart';
import 'room_panel_moderation_policy.dart';
import 'explore_ui_metrics.dart';
import 'panel_room_selection.dart';
import 'panel_register_screen.dart';
import 'registered_profile.dart';
import 'desktop_flag.dart';
import 'desktop_royal_entry.dart';
import 'support_tools.dart';
import 'rooh_text.dart';
import 'i18n.dart';
import 'program_log_filter.dart';
import 'support_permissions.dart';

/* ═══════════════════════════════════════════════════════════════
 * لوحة التحكم — داخل البرنامج
 *
 * المستخدم: «حذفلي لوحة ماريدها، سوي تحكم كلة بداخل برنامج، ضيفلي
 * بمزيد خيار تسجيل الدخول، هناك اكدر اطب انزل غرف للعالم، ولمن انزل
 * غرفة ينطيني اسم مستخدم وباسورد اكدر انسخة وانطيها، واكدر ابدل
 * معلومات الاسم ورمز او احذف غرفة او انقلة».
 *
 * يعني بدل صفحة `/panel.html` الخارجية، صار كل شي **داخل التطبيق**:
 *   • تسجيل دخول (اسم + رمز)
 *   • الغرف: إنشاء · تعديل الاسم · نقل لدولة · حذف
 *   • الحسابات: إنشاء · تغيير الرتبة · تغيير الاسم · تغيير الرمز · حذف
 * ═══════════════════════════════════════════════════════════════ */

/* ألوان اللوحة — «سويلي لوحة الدعم الفني جدا فخمة»: أسود فاحم + ذهبي،
 * وبطاقات عاجية دافئة. ثابتة وما تتغيّر بلون الغرفة. */
const _kInk = Color(0xFF15130E);
const _kMute = Color(0xFF6E6656);
const _kLine = Color(0xFFE9E1CD);
const _kPaper = Color(0xFFFFFDF8);
const _kSoft2 = Color(0xFFF5F1E6);
// ذهبي غامق للنصوص والإطارات على الخلفية الفاتحة (تباين واضح).
const _kAccent = Color(0xFF8A6A12);
const _kNavy1 = Color(0xFF07080B);
const _kNavy2 = Color(0xFF1B1D25);
const LinearGradient _kHeaderGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [_kNavy1, Color(0xFF14151B), _kNavy2],
  stops: [0, 0.55, 1],
);
/// المختار والأزرار: أسود فاحم بإطار ذهبي ونص ذهبي.
const LinearGradient _kAccentGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFF2E2717), Color(0xFF0B0B0E)],
);
const _kGoldText = kLuxeGoldLight;
const List<BoxShadow> _kCardShadow = [
  BoxShadow(color: Color(0x1A3B2A05), blurRadius: 18, offset: Offset(0, 6)),
];

/// ثيم اللوحة: حقول، أزرار، ونوافذ بنفس الطابع.
ThemeData _consoleTheme(ThemeData base) => base.copyWith(
  colorScheme: ColorScheme.fromSeed(
    seedColor: _kAccent,
    brightness: Brightness.light,
  ).copyWith(primary: _kAccent, surface: _kPaper),
  scaffoldBackgroundColor: _kSoft2,
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: _kPaper,
    isDense: true,
    labelStyle: const TextStyle(color: _kMute, fontWeight: FontWeight.w600),
    hintStyle: const TextStyle(color: Color(0xFFA39A85)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kLine),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kLine),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kAccent, width: 1.6),
    ),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: _kNavy1,
      foregroundColor: _kGoldText,
      elevation: 0,
      textStyle: const TextStyle(fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: _kAccent,
      textStyle: const TextStyle(fontWeight: FontWeight.w800),
    ),
  ),
  checkboxTheme: CheckboxThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
  ),
  snackBarTheme: const SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: _kInk,
  ),
);
const _kOrange = Color(0xFFFF8C00);
const _kRed = Color(0xFFEF4444);
const _kGreen = Color(0xFF10B981);
const _kBlue = Color(0xFF3B82F6);
const _kPinkC = Color(0xFFEC4899);
const _kPurple = Color(0xFF8B5CF6);

/// لون الرتبة حسب اسمها.
Color rankToneFor(String rank) {
  switch (rank) {
    case 'app':
    case 'owner':
      return const Color(0xFFFF7A00);
    case 'panel':
      return _kPurple;
    case 'support':
    case 'root':
      return _kOrange;
    case 'master':
      return _kRed;
    case 'gmaster':
    case 'gm':
      return _kPinkC;
    case 'super':
      return _kGreen;
    case 'admin':
    case 'mod':
      return _kBlue;
    case 'member':
      return const Color(0xFF92499E);
    default:
      return _kMute;
  }
}

/// اسم الرتبة بالعربي.
String rankLabelFor(String rank) {
  switch (rank) {
    case 'app':
      return 'صاحب البرنامج';
    case 'panel':
      return 'صاحب لوحة الروم';
    case 'support':
      return 'دعم فني';
    case 'root':
    case 'vmaster':
      return 'ROOT';
    case 'owner':
      return 'ماستر رئيسي';
    case 'gmaster':
    case 'gm':
      return 'ماستر بنت';
    case 'master':
      return 'ماستر';
    case 'super':
      return 'سوبر أدمن';
    case 'admin':
    case 'mod':
      return 'أدمن';
    case 'member':
      return 'ممبر';
    default:
      return 'عضو';
  }
}

/// الرتب اللي **صاحب الروم** يعطيها بغرفته.
const kRoomGrantable = <String>[
  'member',
  'admin',
  'super',
  'master',
  'gmaster',
];

/// الرتب البرتقالية — **صاحب البرنامج بس**.
const kOrangeGrantable = <String>['support'];

const _roomPermissionOptions = <(String, String)>[
  ('ban', 'حظر عضو'),
  ('kick', 'طرد عضو'),
  ('stop', 'إيقاف عضو'),
  ('mic', 'إدارة المايك'),
  ('clear', 'مسح العام'),
  ('public', 'إرسال رسالة عامة'),
  ('unban', 'فك الحظر'),
  ('logs', 'عرض السجل'),
  ('accounts', 'إدارة الحسابات'),
  ('member', 'إضافة ممبر'),
  ('admin', 'إضافة أدمن'),
  ('super', 'إضافة سوبر أدمن'),
  ('master', 'إضافة ماستر'),
  ('settings', 'إعدادات الغرفة'),
  ('reports', 'تقارير المشرفين'),
];

bool _rankAllowsPanelPermission(String rank, String key) {
  if (rank == 'master' || rank == 'gmaster' || rank == 'root') return true;
  if (rank == 'super') {
    return const {
      'ban',
      'kick',
      'stop',
      'mic',
      'clear',
      'public',
      'unban',
      'logs',
      'accounts',
      'member',
      'admin',
      'reports',
    }.contains(key);
  }
  if (rank == 'admin') {
    return const {
      'ban',
      'kick',
      'stop',
      'mic',
      'clear',
      'public',
    }.contains(key);
  }
  return false;
}

Map<String, bool> _panelPermissionMap(String rank, [Object? saved]) {
  final raw = saved is Map ? saved : const <String, dynamic>{};
  return {
    for (final (key, _) in _roomPermissionOptions)
      key: _rankAllowsPanelPermission(rank, key)
          ? (raw.containsKey(key) ? raw[key] == true : true)
          : false,
  };
}

/* ─────────────── العميل ─────────────── */

class ConsoleApi {
  ConsoleApi(this.token, {this.roomId});

  final String token;
  String? roomId;

  /* عميل HTTP واحد يبقى مفتوح (keep-alive) لكل طلبات اللوحة. قبل جان كل
   * طلب يفتح اتصال جديد (TCP + TLS) — على نت الموبايل هذا وحده يثكّل
   * اللوحة. */
  static final http.Client _client = http.Client();

  Uri _u(String path, [Map<String, dynamic>? q]) {
    final parsed = Uri.parse('$kHttpBase/api/panel$path');
    return parsed.replace(queryParameters: {...parsed.queryParameters, ...?q});
  }

  Map<String, String> get _authHeaders => {
    'Authorization': 'Bearer $token',
    if (roomId != null && roomId!.isNotEmpty) 'X-Rooh-Room-Id': roomId!,
  };

  Future<Map<String, dynamic>> get(
    String path, [
    Map<String, dynamic>? query,
  ]) async {
    final r = await _client
        .get(_u(path, query), headers: _authHeaders)
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final r = await _client
        .post(
          _u(path),
          headers: {..._authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  Future<Map<String, dynamic>> delete(
    String path,
    Map<String, dynamic> body,
  ) async {
    final r = await _client
        .delete(
          _u(path),
          headers: {..._authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  Map<String, dynamic> _decode(http.Response r) {
    try {
      final m = jsonDecode(utf8.decode(r.bodyBytes));
      if (m is Map<String, dynamic>) {
        if (r.statusCode < 200 || r.statusCode >= 300) {
          return {
            ...m,
            'error':
                (m['message'] ?? m['error'] ?? 'فشل الطلب (${r.statusCode})')
                    .toString(),
            'statusCode': r.statusCode,
          };
        }
        return m;
      }
      return {'error': 'رد غير متوقع'};
    } catch (_) {
      return {'error': 'رد غير متوقع من سيرفر (${r.statusCode})'};
    }
  }
}

/* ─────────────── الشاشة ─────────────── */

class ControlConsoleScreen extends StatefulWidget {
  const ControlConsoleScreen({super.key});

  @override
  State<ControlConsoleScreen> createState() => _ControlConsoleScreenState();
}

class _ControlConsoleScreenState extends State<ControlConsoleScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _announcementController = TextEditingController();
  final _search = TextEditingController();
  String _query = '';
  ConsoleApi? _api;
  String? _err;
  bool _busy = false;
  bool _masterResetBusy = false;
  int _tab = 0;

  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _ownedRooms = [];
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, dynamic>> _countries = [];
  bool _roomOwner = false;
  bool _isSupport = false;
  bool _isAppOwner = false;
  Map<String, bool> _supportPermissions = const {};
  String _supportType = 'support';
  List<Map<String, dynamic>> _roomLog = [];
  List<Map<String, dynamic>> _programLog = [];
  String _programLogQuery = '';
  bool _programLogAdmin = false;
  List<Map<String, dynamic>> _serverBans = [];
  List<Map<String, dynamic>> _roomBans = [];
  List<Map<String, dynamic>> _roomMembers = [];
  List<Map<String, dynamic>> _slots = [];
  List<Map<String, dynamic>> _registeredNames = [];
  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _roots = [];

  /// رقم بناء السيرفر كما رجع من تسجيل الدخول؛ 0 = سيرفر قديم ما يرسله.
  int _serverBuild = 0;
  static const int _requiredServerBuild = 65973;
  // التحذير يطلع بس إذا السيرفر ردّ برقم بناء فعلي وأقل من المطلوب. إذا
  // الرقم ما وصل (0) ما نكول «قديم» — كان يطلع التحذير غلط.
  bool get _serverOutdated =>
      _api != null && _serverBuild > 0 && _serverBuild < _requiredServerBuild;
  String? _announcementTargetRoomId;
  String _announcementText = '';
  String? _logTargetRoomId;
  int? _myPanelId;
  String _panelLoginAlias = '';
  String _panelDisplayName = '';
  String? _panelLoadError;

  bool _canSupport(String permission) =>
      !_isSupport || _isAppOwner || _supportPermissions[permission] == true;

  int _firstAvailableSupportTab() {
    if (!_isSupport || _isAppOwner) return 0;
    const candidates = <(String, int)>[
      ('viewRooms', 0),
      ('manageAccounts', 1),
      ('viewServerBans', 2),
      ('viewLogs', 3),
      ('manageProfiles', 4),
      ('announcements', 5),
      ('clearLogs', 6),
      ('viewReports', 7),
      ('manageRoots', 8),
      ('moderation', 9),
      ('manageSupportTeam', 10),
      ('addSupport', 10),
      ('globalStops', 11),
      ('siteSettings', 12),
      ('manageSlots', 13),
    ];
    for (final candidate in candidates) {
      if (_supportPermissions[candidate.$1] == true) return candidate.$2;
    }
    return 99;
  }

  Future<void> _probeServerBuild() async {
    try {
      final r = await http
          .get(Uri.parse('$kHttpBase/health'))
          .timeout(const Duration(seconds: 10));
      final m = jsonDecode(r.body);
      final build = m is Map ? (m['build'] as num?)?.toInt() ?? 0 : 0;
      final udp = m is Map ? m['udp'] : null;
      if (!mounted) return;
      setState(() {
        if (build > _serverBuild) _serverBuild = build;
        // خط الصوت المباشر (UDP): مفتوح بالسيرفر؟ وكم واحد صوته ماشي بيه.
        if (udp is Map) {
          _udpKnown = true;
          _udpReady = udp['ready'] == true;
          _udpPort = (udp['port'] as num?)?.toInt() ?? 0;
          _udpMembers = (udp['members'] as num?)?.toInt() ?? 0;
          _onlineCount = (m['online'] as num?)?.toInt() ?? 0;
        }
      });
    } catch (_) {}
  }

  bool _udpKnown = false;
  bool _udpReady = false;
  int _udpPort = 0;
  int _udpMembers = 0;
  int _onlineCount = 0;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    _announcementController.dispose();
    _search.dispose();
    super.dispose();
  }

  /* ═══════════ «سويلي حفظ باللوحة» ═══════════
   * كل ما يطلع ويرجع للوحة كان يطلب الاسم والرمز من جديد. هسه نحفظ
   * بيانات الدخول بالهاتف (إذا «حفظ بيانات الدخول» مفعّلة) وندخل لحالنا
   * لما تنفتح اللوحة. «خروج» من اللوحة يوقف الدخول التلقائي لهذي المرة. */
  bool _rememberLogin = true;

  static String _obscure(String value) =>
      base64Encode(utf8.encode(value).reversed.toList());

  static String _reveal(String value) {
    try {
      return utf8.decode(base64Decode(value).reversed.toList());
    } catch (_) {
      return '';
    }
  }

  Future<void> _loadSaved() async {
    try {
      final p = await SharedPreferences.getInstance();
      final u = p.getString('rooh.console.user') ?? '';
      final remember = p.getBool('rooh.console.remember') ?? true;
      final savedPass = remember
          ? _reveal(p.getString('rooh.console.savedPass') ?? '')
          : '';
      await p.remove('rooh.console.pass');
      if (!mounted) return;
      setState(() {
        _rememberLogin = remember;
        _user.text = u;
        _pass.text = savedPass;
      });
      if (remember && u.isNotEmpty && savedPass.isNotEmpty) {
        await _login();
      }
    } catch (_) {}
  }

  Future<void> _login() async {
    final u = _user.text.trim();
    final p = _pass.text;
    if (u.isEmpty || p.isEmpty) {
      setState(() => _err = 'اكتب الاسم والرمز');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await http
          .post(
            Uri.parse('$kHttpBase/api/panel/login'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'user': u, 'pass': p}),
          )
          .timeout(const Duration(seconds: 20));
      final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (m['token'] == null) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _err = (m['message'] ?? m['error'] ?? 'بيانات غلط').toString();
        });
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('rooh.console.user', u);
      await prefs.remove('rooh.console.pass');
      await prefs.setBool('rooh.console.remember', _rememberLogin);
      if (_rememberLogin) {
        await prefs.setString('rooh.console.savedPass', _obscure(p));
      } else {
        await prefs.remove('rooh.console.savedPass');
      }
      final scopeRoomId = (m['scopeRoomId'] ?? '').toString();
      final ownedRooms = List<Map<String, dynamic>>.from(
        ((m['ownedRooms'] ?? const []) as List).map(
          (entry) => Map<String, dynamic>.from(entry as Map),
        ),
      );
      if (!mounted) return;
      setState(() {
        _api = ConsoleApi(
          m['token'].toString(),
          roomId: scopeRoomId.isEmpty ? null : scopeRoomId,
        );
        _busy = false;
        _roomOwner = m['scopeRoomId'] != null;
        _isSupport = m['isSupport'] == true;
        _isAppOwner = m['isAppOwner'] == true;
        _supportType = m['supportType'] == 'owner' ? 'owner' : 'support';
        _supportPermissions = normalizeSupportPermissions(
          m['supportPermissions'],
          defaultValue: false,
        );
        _myPanelId = (m['panelId'] as num?)?.toInt();
        _serverBuild = (m['serverBuild'] as num?)?.toInt() ?? 0;
        _panelLoginAlias = (m['loginAlias'] ?? u).toString();
        _panelDisplayName = (m['displayName'] ?? m['user'] ?? u).toString();
        _panelLoadError = null;
        _ownedRooms = ownedRooms;
        _tab = _firstAvailableSupportTab();
      });
      // سيرفر جديد بس الرد ما بي رقم البناء (دخول الدعم/صاحب البرنامج
      // بالنسخ السابقة): ناخذه من /health بدل ما نطلع «السيرفر قديم» غلط.
      // وبنفس الطلب حالة خط الصوت المباشر (UDP).
      unawaited(_probeServerBuild());
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = 'ما اتصلنا بالسيرفر — تأكد من الإنترنت';
      });
    }
  }

  /// قائمة الدول ثابتة — نجيبها مرة وحدة بكل تشغيل للتطبيق.
  static List<Map<String, dynamic>> _countriesCache = const [];

  int _refreshSeq = 0;

  /// انضافت/تغيّرت دولة من لوحة الدعم: قائمة الدول (إنشاء ونقل الغرف)
  /// تنقرا من جديد.
  void _countriesChanged() {
    _countriesCache = const [];
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final api = _api;
    if (api == null) return;
    final seq = ++_refreshSeq;
    setState(() => _busy = true);
    try {
      /* ═══ «لوحة داحسة ثكيلة … سوية سريعة جدا» ═══
       * قبل جانت الطلبات وحدة ورا الثانية (٨ طلبات = ٨ أضعاف وقت الشبكة).
       * هسه كلها تنطلق سوة وننتظر أبطأ وحدة بس. */
      Future<Map<String, dynamic>> soft(String path) async {
        try {
          return await api.get(path);
        } catch (_) {
          return const <String, dynamic>{};
        }
      }

      Future<List<Map<String, dynamic>>> loadCountries() async {
        if (_countriesCache.isNotEmpty) return _countriesCache;
        try {
          final c = await http
              .get(Uri.parse('$kHttpBase/api/countries'))
              .timeout(const Duration(seconds: 20));
          final cm =
              jsonDecode(utf8.decode(c.bodyBytes)) as Map<String, dynamic>;
          final list = List<Map<String, dynamic>>.from(
            (cm['countries'] as List).map((e) => Map<String, dynamic>.from(e)),
          );
          if (list.isNotEmpty) _countriesCache = list;
          return list;
        } catch (_) {
          return const <Map<String, dynamic>>[];
        }
      }

      final empty = Future<Map<String, dynamic>>.value(
        const <String, dynamic>{},
      );
      final owner = _roomOwner;
      final support = _isSupport && !_roomOwner;
      Future<Map<String, dynamic>> hard(String path) async {
        try {
          return await api.get(path);
        } catch (_) {
          return const <String, dynamic>{
            'error': 'ما اتصلنا بالسيرفر — تأكد من الإنترنت',
          };
        }
      }

      final roomsF = _canSupport('viewRooms') ? hard('/rooms') : empty;
      final accsF = _canSupport('manageAccounts') ? hard('/accounts') : empty;
      final roomLogsF = owner ? soft('/room-log') : empty;
      final roomBansF = owner ? soft('/room-bans') : empty;
      final roomMembersF = owner ? soft('/room-members') : empty;
      final registeredF = (owner && _myPanelId != null) ||
              (support && _canSupport('manageProfiles'))
          ? soft('/registered-names')
          : empty;
      final programLogsF = support && _canSupport('viewLogs')
          ? soft('/program-log')
          : empty;
      final serverBansF = support && _canSupport('viewServerBans')
          ? soft('/server-bans')
          : empty;
      final reportsF = support && _canSupport('viewReports')
          ? soft('/reports')
          : empty;
      final rootsF = support && _canSupport('manageRoots')
          ? soft('/roots')
          : empty;
      final countriesF = loadCountries();

      final rooms = await roomsF;
      if (rooms['error'] != null) {
        throw StateError(rooms['error'].toString());
      }
      final accs = await accsF;
      if (accs['error'] != null) {
        throw StateError(accs['error'].toString());
      }
      final roomLogs = await roomLogsF;
      final roomBans = await roomBansF;
      final roomMembers = await roomMembersF;
      final registeredNames = await registeredF;
      final programLogs = await programLogsF;
      final serverBans = await serverBansF;
      final reports = await reportsF;
      final roots = await rootsF;
      final countries = await countriesF;
      // تحديث أحدث انطلق بعدنا — نخلي نتيجته هي اللي تنعرض.
      if (seq != _refreshSeq) return;
      if (!mounted) return;
      setState(() {
        _rooms = List<Map<String, dynamic>>.from(
          ((rooms['rooms'] ?? rooms['list'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _accounts = List<Map<String, dynamic>>.from(
          ((accs['accounts'] ?? accs['list'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        if (countries.isNotEmpty) _countries = countries;
        _roomLog = List<Map<String, dynamic>>.from(
          ((roomLogs['entries'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _programLog = List<Map<String, dynamic>>.from(
          ((programLogs['entries'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _serverBans = List<Map<String, dynamic>>.from(
          ((serverBans['bans'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _roomBans = List<Map<String, dynamic>>.from(
          ((roomBans['bans'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _roomMembers = List<Map<String, dynamic>>.from(
          ((roomMembers['members'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _slots = List<Map<String,dynamic>>.from(registeredNames['slots'] ?? []);
        _registeredNames = List<Map<String, dynamic>>.from(
          ((registeredNames['registeredNames'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _reports = List<Map<String, dynamic>>.from(
          ((reports['reports'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _roots = List<Map<String, dynamic>>.from(
          ((roots['roots'] ?? []) as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _panelLoadError = null;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _panelLoadError = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _selectOwnedRoom(String roomId) async {
    final api = _api;
    if (api == null || roomId == api.roomId) return;
    setState(() => api.roomId = roomId);
    await _refresh();
  }

  /* 6.59.80 «ضيفلي تغيير كلمة المرور للوحة الدعم ولوحة المستخدمين»:
   * كل واحد يغيّر رمز لوحته هو — يكتب الحالي والجديد مرتين. */
  Future<void> _changeOwnPassword() async {
    final api = _api;
    if (api == null) return;
    final current = TextEditingController();
    final next = TextEditingController();
    final again = TextEditingController();
    String? problem;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text(
              'تغيير رمز اللوحة',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: current,
                    obscureText: true,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'الرمز الحالي',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: next,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'الرمز الجديد (٨ أحرف أو أكثر)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: again,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'أعد كتابة الرمز الجديد',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (problem != null) ...[
                    const SizedBox(height: 8),
                    Text(problem!, style: const TextStyle(color: _kRed, fontSize: 13)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (current.text.isEmpty) {
                    setLocal(() => problem = 'اكتب الرمز الحالي');
                  } else if (next.text.length < 8) {
                    setLocal(() => problem = 'الرمز الجديد لازم ٨ أحرف أو أكثر');
                  } else if (next.text != again.text) {
                    setLocal(() => problem = 'الرمزين الجديدين مو نفس الشي');
                  } else {
                    Navigator.pop(ctx, true);
                  }
                },
                child: const Text('غيّر'),
              ),
            ],
          ),
        ),
      ),
    );
    final currentText = current.text;
    final nextText = next.text;
    current.dispose();
    next.dispose();
    again.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    Map<String, dynamic> res;
    try {
      res = await api.post('/self/password', {'current': currentText, 'next': nextText});
    } catch (_) {
      res = {'error': 'ما وصل للسيرفر — جرّب مرة ثانية'};
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (res['statusCode'] == 404) {
      _toast('حدّث السيرفر أول (الخيار 2) حتى يشتغل تغيير الرمز');
      return;
    }
    if (res['error'] != null) {
      _toast(res['error'].toString());
      return;
    }
    _pass.text = nextText;
    _toast((res['message'] ?? 'تغيّر الرمز ✔').toString());
  }

  Future<void> _logout() async {
    final api = _api;
    if (api != null) {
      try {
        await api.post('/logout', const {});
      } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('rooh.console.pass');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _api = null;
      _pass.clear();
      _rooms = [];
      _ownedRooms = [];
      _accounts = [];
      _roomOwner = false;
      _isSupport = false;
      _isAppOwner = false;
      _supportPermissions = const {};
      _supportType = 'support';
      _roomLog = [];
      _programLog = [];
      _programLogQuery = '';
      _programLogAdmin = false;
      _serverBans = [];
      _roomBans = [];
      _roomMembers = [];
      _registeredNames = [];
      _reports = [];
      _roots = [];
      _serverBuild = 0;
      _myPanelId = null;
      _panelLoginAlias = '';
      _panelDisplayName = '';
      _panelLoadError = null;
      _tab = 0;
    });
  }

  void _toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(t),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  void _copy(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    _toast('انسخ $label: $value');
  }

  void _copyQuietly(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    _toast('تم نسخ $label');
  }

  Future<void> _resetRoomMasterPassword(Map<String, dynamic> room) async {
    final api = _api;
    final roomId = (room['id'] ?? '').toString().trim();
    final roomName = (room['name'] ?? '').toString();
    final masterUser = (room['masterUser'] ?? '').toString().trim();
    if (api == null ||
        !_isSupport ||
        _roomOwner ||
        roomId.isEmpty ||
        masterUser.isEmpty) {
      return;
    }
    if (_masterResetBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPaper,
          title: const Text('تغيير رمز الماستر الرئيسي؟'),
          content: Text(
            'راح يتغير رمز دخول «$masterUser» في غرفة «$roomName»، '
            'وتنتهي جلسة الماستر الحالية. الرمز القديم ما ينكشف؛ '
            'بعد التأكيد يظهر الرمز الجديد مرة واحدة حتى تنسخه.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تغيير الرمز'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _masterResetBusy = true);
    try {
      final result = await api.post('/room/master/reset', {'roomId': roomId});
      if (result['error'] != null) {
        _toast(result['error'].toString());
        return;
      }
      final newUser = (result['user'] ?? '').toString();
      final newPass = (result['pass'] ?? '').toString();
      if (result['oneTime'] != true || newUser.isEmpty || newPass.isEmpty) {
        _toast('ما وصل رمز جديد صالح؛ حدّث القائمة وحاول مرة ثانية');
        return;
      }
      if (!mounted) return;
      await _showMasterResetCredentials(
        roomName: roomName,
        user: newUser,
        pass: newPass,
      );
      await _refresh();
    } catch (_) {
      _toast('تعذر تغيير الرمز؛ تحقق من اتصال السيرفر');
    } finally {
      if (mounted) setState(() => _masterResetBusy = false);
    }
  }

  Future<void> _showMasterResetCredentials({
    required String roomName,
    required String user,
    required String pass,
  }) => showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: roohUiDirection,
      child: AlertDialog(
        backgroundColor: _kPaper,
        title: const Text('تم تغيير رمز الماستر'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الغرفة: $roomName'),
              const SizedBox(height: 10),
              _credRow('اسم الماستر', user, quietCopy: true),
              const SizedBox(height: 8),
              _credRow('الرمز الجديد', pass, quietCopy: true),
              const SizedBox(height: 10),
              const Text(
                'انسخ الرمز واحفظه لصاحب الغرفة الآن. لن يظهر مرة ثانية من لوحة الدعم.',
                style: TextStyle(fontSize: 13, color: _kMute, height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _copyQuietly('بيانات الماستر', '$user / $pass'),
            child: const Text('نسخ بيانات الدخول'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('تم'),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _consoleTheme(Theme.of(context)),
      child: Directionality(
      textDirection: roohUiDirection,
      child: Scaffold(
        backgroundColor: _kSoft2,
        appBar: AppBar(
          backgroundColor: _kNavy1,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          iconTheme: const IconThemeData(color: _kGoldText),
          actionsIconTheme: const IconThemeData(color: _kGoldText),
          flexibleSpace: const DecoratedBox(
            decoration: BoxDecoration(gradient: _kHeaderGradient),
          ),
          titleSpacing: 4,
          title: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: kLuxeGoldGradient,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: kLuxeGold.withValues(alpha: 0.35),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: _kNavy1,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ShaderMask(
                    shaderCallback: (rect) =>
                        kLuxeGoldGradient.createShader(rect),
                    child: const Text(
                      'لوحة التحكم',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Text(
                    'Gm3aTna · الإدارة',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kLuxeMute,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            if (_api != null)
              IconButton(
                onPressed: _busy ? null : _refresh,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _kGoldText,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded),
                tooltip: 'تحديث',
              ),
            if (_api != null && !_isAppOwner)
              IconButton(
                onPressed: _busy ? null : _changeOwnPassword,
                icon: const Icon(Icons.password_rounded),
                tooltip: 'تغيير رمز اللوحة',
              ),
            if (_api != null)
              IconButton(
                onPressed: _logout,
                icon: const Icon(Icons.logout_rounded),
                tooltip: 'خروج',
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: _api == null ? _loginView() : _panelView(),
      ),
      ),
    );
  }

  /* ── شاشة الدخول ── */
  Widget _loginView() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kNavy1, Color(0xFF231C0C), _kSoft2],
          stops: [0, 0.34, 0.34],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 26, 18, 24),
        children: [
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                gradient: kLuxeGoldGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: kLuxeGold.withValues(alpha: 0.45),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.admin_panel_settings_rounded,
                color: _kNavy1,
                size: 38,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: ShaderMask(
              shaderCallback: (rect) => kLuxeGoldGradient.createShader(rect),
              child: const Text(
                'دخول الإدارة',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'إنشاء الغرف وإدارتها من مكان واحد',
              style: TextStyle(fontSize: 13.5, color: kLuxeMute),
            ),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            decoration: BoxDecoration(
              color: _kPaper,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x220F172A),
                  blurRadius: 30,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(
                  _user,
                  'اسم المستخدم (support أو owner للدعم)',
                  Icons.person_rounded,
                ),
                const SizedBox(height: 12),
                _field(_pass, 'الرمز', Icons.lock_rounded, obscure: true),
                const SizedBox(height: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _rememberLogin = !_rememberLogin),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _rememberLogin,
                        activeColor: _kAccent,
                        onChanged: (v) =>
                            setState(() => _rememberLogin = v ?? false),
                      ),
                      const Expanded(
                        child: Text(
                          'حفظ بيانات الدخول (دخول تلقائي)',
                          style: TextStyle(fontSize: 13.5, color: _kInk),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_err != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _kRed.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kRed.withValues(alpha: 0.22)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: _kRed,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _err!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _kRed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _gradientButton(
                  label: 'دخول',
                  icon: Icons.login_rounded,
                  busy: _busy,
                  onTap: _busy ? null : _login,
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: _busy ? null : _registerPanel,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('إنشاء حساب لوحة'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _kPaper,
              borderRadius: BorderRadius.circular(14),
              boxShadow: _kCardShadow,
              border: Border.all(color: _kLine),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: _kAccent),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'سجّل حساب لوحة، وبعدها أرسل رقمه للدعم لربطه بغرفة.',
                    style: TextStyle(fontSize: 14, height: 1.5, color: _kMute),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// زر أساسي بتدرّج بنفسجي وظل.
  Widget _gradientButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    bool busy = false,
  }) {
    return Opacity(
      opacity: onTap == null && !busy ? 0.6 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: kLuxeGoldGradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: kLuxeGold.withValues(alpha: 0.38),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(
              height: 50,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _kNavy1,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: _kNavy1, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            style: const TextStyle(
                              color: _kNavy1,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /* إنشاء حساب لوحة: شاشة كاملة فخمة (panel_register_screen.dart). ترجع
   * اسم المستخدم إذا انشأ الحساب، فنكتبه بشاشة الدخول. */
  Future<void> _registerPanel() async {
    final created = await Navigator.of(context).push<String>(
      PageRouteBuilder<String>(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) =>
            PanelRegisterScreen(initialUser: _user.text.trim()),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
    if (!mounted || created == null || created.isEmpty) return;
    setState(() {
      _user.text = created;
      _pass.clear();
      _err = null;
    });
  }

  Widget _field(
    TextEditingController c,
    String hint,
    IconData icon, {
    bool obscure = false,
  }) {
    return TextField(
      controller: c,
      obscureText: obscure,
      style: const TextStyle(fontSize: 14.5, color: _kInk),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 20, color: _kMute),
        filled: true,
        fillColor: const Color(0xFFFBF8F0),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
      ),
    );
  }

  /* ── اللوحة ── */
  Widget _panelView() {
    final displayName = _panelDisplayName.trim();
    final loginAlias = _panelLoginAlias.trim();
    final child = _tab == 99
        ? _empty('لا توجد صلاحيات مفعّلة لهذا الحساب')
        : _tab == 0
        ? _roomsView()
        : _tab == 1
        ? _accountsView()
        : _roomOwner
        ? (_tab == 2
              ? _roomMembersView()
              : _tab == 3
              ? _roomLogView()
              : _tab == 4
              ? _roomBansView()
              : _registeredNamesView())
        : _tab == 2
        ? _serverBansView()
        : _tab == 3
        ? _programLogView()
        : _tab == 4
        ? _registeredNamesView()
        : _tab == 5
        ? _announcementView()
        : _tab == 6
        ? _logsManagementView()
        : _tab == 7
        ? _reportsView()
        : _tab == 13 && _isSupport
        ? _panelRequestsView()
        : _tab == 9 && _api != null
        ? SupportFakesView(api: _api!, rooms: _rooms)
        : _tab == 10 && _api != null
        ? SupportTeamView(
            api: _api!,
            isAppOwner: _isAppOwner,
            canAddSupport: _isAppOwner || _supportPermissions['addSupport'] == true,
            actorPermissions: _supportPermissions,
          )
        : _tab == 11 && _api != null
        ? SupportGlobalStopsView(api: _api!)
        : _tab == 12 && _api != null
        ? SupportCountriesView(api: _api!, onChanged: _countriesChanged)
        : _rootsView();
    final roleLabel = _roomOwner
        ? 'صاحب الغرفة'
        : (_isAppOwner
            ? 'صاحب البرنامج'
            : (_supportType == 'owner' ? 'Owner مفوّض' : 'الدعم الفني'));
    final panelNumber = _myPanelId?.toString() ??
        (_isAppOwner ? '0' : (_isSupport ? '1' : '—'));
    final shownName = displayName.isNotEmpty
        ? displayName
        : (loginAlias.isNotEmpty ? loginAlias : roleLabel);
    return Column(
      children: [
        // بطاقة الحساب على خلفية كحلية (تكمل شريط العنوان).
        Container(
          decoration: BoxDecoration(
            gradient: _kHeaderGradient,
            border: Border(
              bottom: BorderSide(
                color: kLuxeGold.withValues(alpha: 0.55),
                width: 1.2,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: kLuxeGoldGradient,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: kLuxeGoldLight.withValues(alpha: 0.6),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: kLuxeGold.withValues(alpha: 0.4),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Text(
                  shownName.characters.first.toUpperCase(),
                  style: const TextStyle(
                    color: _kNavy1,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shownName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _headerChip(Icons.verified_user_rounded, roleLabel),
                        _headerChip(Icons.tag_rounded, 'لوحة $panelNumber'),
                        if (loginAlias.isNotEmpty)
                          _headerChip(Icons.login_rounded, loginAlias),
                      ],
                    ),
                  ],
                ),
              ),
              if (loginAlias.isNotEmpty || _myPanelId != null)
                IconButton(
                  tooltip: 'نسخ اسم الدخول ورقم اللوحة',
                  onPressed: () => _copyQuietly(
                    'بيانات اللوحة',
                    'اسم الدخول: ${loginAlias.isEmpty ? _panelDisplayName : loginAlias}\nرقم اللوحة: $panelNumber',
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: kLuxeGold.withValues(alpha: 0.12),
                    foregroundColor: _kGoldText,
                    side: BorderSide(color: kLuxeGold.withValues(alpha: 0.35)),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
            ],
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: _kPaper,
            border: Border(bottom: BorderSide(color: _kLine)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_roomOwner && _ownedRooms.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DropdownButtonFormField<String>(
                    initialValue: _api?.roomId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الغرفة الحالية',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: _ownedRooms.map((room) {
                      final id = (room['id'] ?? '').toString();
                      return DropdownMenuItem<String>(
                        value: id,
                        child: Text(
                          (room['name'] ?? id).toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) _selectOwnedRoom(value);
                    },
                  ),
                ),
              // الأقسام شبكة ثابتة (٣ بالصف، ٢ على الشاشة الضيقة) — بلا سحب
              // لليسار: كل الأقسام ظاهرة مرة وحدة.
              LayoutBuilder(
                builder: (context, box) {
                  final tabs = <Widget>[
                    if (_roomOwner || _canSupport('viewRooms'))
                      _tabBtn(0, _roomOwner ? 'غرفتي' : 'الغرف', _rooms.length),
                    if (!_roomOwner && _isSupport && _canSupport('viewReports'))
                      _tabBtn(7, 'التبليغات', _reports.length),
                    if (_roomOwner || _canSupport('manageAccounts'))
                      _tabBtn(
                        1,
                        _roomOwner ? 'حسابات رومي' : 'لوحات الروم',
                        _accounts.length,
                      ),
                    if (!_roomOwner && _isSupport && _canSupport('manageRoots'))
                      _tabBtn(8, 'الروتات', _roots.length),
                    if (!_roomOwner && _isSupport) ...[
                      if (_canSupport('manageSlots'))
                        _tabBtn(13, 'طلبات اللوحات', _slots.where((s) => s['state'] == 'pending').length),
                      if (_canSupport('moderation'))
                        _tabBtn(9, 'الأسماء الوهمية', -1),
                      if (_canSupport('manageSupportTeam') || _canSupport('addSupport'))
                        _tabBtn(10, 'فريق الدعم', -1),
                      if (_canSupport('globalStops'))
                        _tabBtn(11, 'ايقافات البرنامج', -1),
                      if (_canSupport('siteSettings'))
                        _tabBtn(12, 'الدول', -1),
                    ],
                    if (_roomOwner && _myPanelId != null)
                      _tabBtn(5, 'ملفات لوحتي', _registeredNames.length),
                    if (_roomOwner) _tabBtn(2, 'المتصلون', _roomMembers.length),
                    if (_roomOwner) _tabBtn(3, 'سجل الغرفة', _roomLog.length),
                    if (_roomOwner)
                      _tabBtn(4, 'محظورو الغرفة', _roomBans.length)
                    else if (_isSupport) ...[
                      if (_canSupport('viewServerBans'))
                        _tabBtn(2, 'حظر السيرفر', _serverBans.length),
                      if (_canSupport('viewLogs'))
                        _tabBtn(3, 'سجل البرنامج', _programLog.length),
                      if (_canSupport('manageProfiles'))
                        _tabBtn(4, 'الأسماء المسجلة', _registeredNames.length),
                      if (_canSupport('announcements'))
                        _tabBtn(5, 'رسائل السيرفر', 0),
                      if (_canSupport('clearLogs'))
                        _tabBtn(6, 'إدارة السجلات', 0),
                    ],
                  ];
                  const gap = 8.0;
                  final cols = box.maxWidth >= 720
                      ? 6
                      : box.maxWidth >= 520
                      ? 4
                      : box.maxWidth >= 330
                      ? 3
                      : 2;
                  final tile = ((box.maxWidth - gap * (cols - 1)) / cols)
                      .floorToDouble();
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final tab in tabs) SizedBox(width: tile, child: tab),
                    ],
                  );
                },
              ),
              if (_searchableTab) _searchBox(),
            ],
          ),
        ),
        if (_serverOutdated)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _kOrange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kOrange.withValues(alpha: 0.5)),
            ),
            child: Text(
              'السيرفر اللي متصل بيه التطبيق ($kHttpBase) شغّال ببناء $_serverBuild والمطلوب $_requiredServerBuild. '
              'إذا رفعت الملفات الجديدة: السيرفر بعده شغّال بالنسخة القديمة بالذاكرة — لازم إعادة تشغيل (pm2 restart all أو شغّل update-server.sh). '
              'للتأكد افتح $kHttpBase/health وشوف رقم build.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF8A4B00),
              ),
            ),
          ),
        if (_udpKnown && !_serverOutdated)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (_udpReady ? _kGreen : _kOrange).withValues(
                alpha: 0.12,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (_udpReady ? _kGreen : _kOrange).withValues(
                  alpha: 0.5,
                ),
              ),
            ),
            child: Text(
              _udpReady
                  ? 'خط الصوت المباشر (UDP): $_udpMembers من $_onlineCount متصل صوتهم ماشي بيه هسه. '
                        'إذا الأجهزة محدّثة والرقم يبقى صفر: افتح المنفذ بجدار السيرفر — '
                        'sudo ufw allow $_udpPort/udp'
                  : 'خط الصوت المباشر (UDP) مطفي بالسيرفر (المنفذ $_udpPort محجوز أو مقفول) — '
                        'الصوت يمشي بالسوكت. تأكد ما أكو برنامج ثاني على المنفذ وسوّي pm2 restart all.',
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF374151),
              ),
            ),
          ),
        if (_panelLoadError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _kRed.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kRed.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: _kRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _panelLoadError!,
                      style: const TextStyle(fontSize: 13, color: _kRed),
                    ),
                  ),
                  TextButton(onPressed: _refresh, child: const Text('إعادة')),
                ],
              ),
            ),
          ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: RefreshIndicator(onRefresh: _refresh, child: child),
        ),
      ],
    );
  }

  Widget _headerChip(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: kLuxeGold.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: kLuxeGold.withValues(alpha: 0.32)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: kLuxeGold),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Color(0xFFF1E9D2),
          ),
        ),
      ],
    ),
  );

  static IconData _tabIcon(String label) {
    if (label.contains('غرف')) return Icons.meeting_room_rounded;
    if (label.contains('تبليغ')) return Icons.flag_rounded;
    if (label.contains('حسابات') || label.contains('لوحات')) {
      return Icons.manage_accounts_rounded;
    }
    if (label.contains('روت')) return Icons.shield_rounded;
    if (label.contains('وهمية')) return Icons.theater_comedy_rounded;
    if (label.contains('فريق')) return Icons.support_agent_rounded;
    if (label.contains('ايقاف')) return Icons.block_rounded;
    if (label.contains('ملفات')) return Icons.badge_rounded;
    if (label.contains('المتصلون')) return Icons.people_alt_rounded;
    if (label.contains('سجل')) return Icons.receipt_long_rounded;
    if (label.contains('حظر') || label.contains('محظور')) {
      return Icons.gpp_bad_rounded;
    }
    if (label.contains('المسجلة')) return Icons.verified_rounded;
    if (label.contains('رسائل')) return Icons.campaign_rounded;
    if (label.contains('إدارة')) return Icons.tune_rounded;
    return Icons.circle_outlined;
  }

  /// تبويب على شكل حبة: المختار بتدرّج بنفسجي، والعدد بفقاعة صغيرة.
  Widget _tabBtn(int i, String label, int count) {
    final on = _tab == i;
    return Padding(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _tab = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              gradient: on ? _kAccentGradient : null,
              color: on ? null : _kSoft2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: on ? kLuxeGold.withValues(alpha: 0.85) : _kLine,
                width: on ? 1.2 : 1,
              ),
              boxShadow: on
                  ? [
                      BoxShadow(
                        color: kLuxeGold.withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _tabIcon(label),
                  size: 16,
                  color: on ? kLuxeGold : _kMute,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: on ? _kGoldText : const Color(0xFF3A3427),
                      ),
                    ),
                  ),
                ),
                if (count >= 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: on
                          ? kLuxeGold.withValues(alpha: 0.22)
                          : const Color(0xFFEDE5D2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: on ? _kGoldText : _kMute,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /* ── الغرف ── */
  Widget _roomsView() {
    final matchedRooms = _rooms
        .where(_roomMatchesQuery)
        .toList(growable: false);
    final unassignedRooms = matchedRooms
        .where((room) {
          final panelId = (room['panelId'] ?? '').toString().trim();
          return panelId.isEmpty || panelId == '0';
        })
        .toList(growable: false);
    final linkedRooms = matchedRooms
        .where((room) {
          final panelId = (room['panelId'] ?? '').toString().trim();
          return panelId.isNotEmpty && panelId != '0';
        })
        .toList(growable: false);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (!_roomOwner) ...[
          _primaryBtn('فتح غرفة جديدة', Icons.add_rounded, _createRoom),
          const SizedBox(height: 12),
          // «غرفة المبيعات» بالمزيد: الدعم يحدد من هنا أي غرفة تنفتح.
          if (_api != null && _isSupport)
            SupportSalesRoomCard(api: _api!, rooms: _rooms),
        ],
        if (_rooms.isEmpty)
          _empty('ماكو غرف بعد')
        else if (matchedRooms.isEmpty)
          _empty('ماكو نتيجة لهذا البحث')
        else if (_roomOwner)
          ...matchedRooms.map(_roomCard),
        if (!_roomOwner && unassignedRooms.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: Text(
              'غرف بدون لوحة مالك (${unassignedRooms.length})',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: _kOrange,
              ),
            ),
          ),
          ...unassignedRooms.map(_roomCard),
        ],
        if (!_roomOwner && linkedRooms.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Text(
              'غرف مرتبطة بلوحة مالك (${linkedRooms.length})',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: _kInk,
              ),
            ),
          ),
          ...linkedRooms.map(_roomCard),
        ],
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _roomCard(Map<String, dynamic> r) {
    final id = (r['id'] ?? '').toString();
    final name = (r['name'] ?? '').toString();
    final flag = (r['flag'] ?? '🌍').toString();
    final cName = (r['countryName'] ?? '').toString();
    final owner = (r['ownerDisplayName'] ?? '').toString();
    final people = (r['count'] ?? r['people'] ?? 0);
    final capacity = (r['capacity'] ?? 12).toString();
    final panelId = (r['panelId'] ?? '').toString();
    final hasPanel = panelId.isNotEmpty && panelId != '0';
    final masterUser = (r['masterUser'] ?? '').toString().trim();
    final limitsValue = r['accountLimits'];
    final limits = limitsValue is Map
        ? Map<String, dynamic>.from(limitsValue)
        : <String, dynamic>{};
    final countsValue = r['accountCounts'];
    final counts = countsValue is Map
        ? Map<String, dynamic>.from(countsValue)
        : <String, dynamic>{};
    int countValue(dynamic value) => value is num
        ? value.toInt()
        : int.tryParse(value?.toString() ?? '') ?? 0;
    final masterUsed = counts['masterQuotaUsed'] != null
        ? countValue(counts['masterQuotaUsed'])
        : countValue(counts['master']) +
              countValue(counts['gmaster']) +
              (countValue(counts['owner']) - 1).clamp(0, 500);
    final quotaText = limits.isEmpty
        ? ''
        : 'الحدود — أعضاء ${countValue(counts['member'])}/${countValue(limits['member'])} · '
              'أدمن ${countValue(counts['admin'])}/${countValue(limits['admin'])} · '
              'سوبر ${countValue(counts['super'])}/${countValue(limits['super'])} · '
              'ماستر إضافي $masterUsed/${countValue(limits['master'])}';
    final hasRoot = r['hasRoot'] == true;
    final rootCount = (r['rootCount'] as num?)?.toInt() ?? (hasRoot ? 1 : 0);
    final reportCount = (r['reportCount'] as num?)?.toInt() ?? 0;
    final rootUsersValue = r['rootUsers'];
    final rootNames = rootUsersValue is List
        ? rootUsersValue.map((e) => e.toString()).join('، ')
        : '';
    final startsAt = (r['startsAt'] as num?)?.toInt() ?? 0;
    final expiresAt = (r['expiresAt'] as num?)?.toInt() ?? 0;
    final featured = r['featured'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: featured ? const Color(0xFFE5F2FF) : _kPaper,
        borderRadius: BorderRadius.circular(16),
        boxShadow: _kCardShadow,
        border: Border.all(color: _kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(flag, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _kSoft2,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$people',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _kMute,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                featured ? Icons.star_rounded : Icons.groups_rounded,
                size: 14,
                color: featured ? const Color(0xFFD99B00) : _kMute,
              ),
              const SizedBox(width: 4),
              Text(
                featured ? 'غرفة مميزة' : 'غرفة عادية',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: featured ? const Color(0xFF315D83) : _kMute,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _roomOwner
                ? '$cName · السعة $capacity'
                : '$cName · $id · السعة $capacity · ${hasPanel ? 'لوحة $panelId' : 'بدون لوحة مالك'}',
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          if (!_roomOwner && reportCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: GestureDetector(
                onTap: () => setState(() {
                  _tab = 7;
                  _search.text = id;
                  _query = id;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _kRed.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kRed.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    'مبلّغ عليها: $reportCount — اضغط للعرض',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: _kRed,
                    ),
                  ),
                ),
              ),
            ),
          if (!_roomOwner) ...[
            const SizedBox(height: 3),
            Text(
              'البداية: ${_dateText(startsAt)} · النهاية: ${_roomEndDateText(expiresAt)}',
              style: const TextStyle(fontSize: 13, color: _kMute),
            ),
            if (r['expired'] == true || r['notStarted'] == true)
              Text(
                r['expired'] == true ? 'منتهية' : 'لم تبدأ بعد',
                style: const TextStyle(
                  fontSize: 13,
                  color: _kRed,
                  fontWeight: FontWeight.w800,
                ),
              ),
            if (rootCount > 0)
              Text(
                rootNames.isEmpty
                    ? 'ROOT مرتبط بلوحة $panelId: $rootCount'
                    : 'ROOT مرتبط بلوحة $panelId: $rootCount ($rootNames)',
                style: const TextStyle(fontSize: 13, color: _kOrange),
              ),
          ],
          if (owner.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'صاحبها: $owner',
              style: const TextStyle(
                fontSize: 13,
                color: _kOrange,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (!_roomOwner && masterUser.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'حساب دخول الماستر: $masterUser · لوحة $panelId',
              style: const TextStyle(
                fontSize: 13,
                color: _kMute,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (!_roomOwner && quotaText.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              quotaText,
              style: const TextStyle(
                fontSize: 13,
                color: _kMute,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _roomOwner
                ? [
                    _mini(
                      'نقل لدولة',
                      Icons.swap_horiz_rounded,
                      () => _moveRoom(r),
                    ),
                  ]
                : [
                    // تعديل كامل: الاسم، النوع، السعة، حدود الرتب، الصلاحية.
                    if (_isSupport)
                      _mini(
                        'تعديل الغرفة',
                        Icons.tune_rounded,
                        () => _editRoom(r),
                      ),
                    if (_isSupport && expiresAt > 0)
                      _mini(
                        r['expired'] == true ? 'تجديد الغرفة' : 'تمديد المدة',
                        Icons.event_repeat_rounded,
                        () => _renewRoom(r),
                      ),
                    if (_isSupport && masterUser.isNotEmpty) ...[
                      _mini(
                        'نسخ اسم الماستر',
                        Icons.copy_rounded,
                        () => _copyQuietly('اسم الماستر', masterUser),
                      ),
                      _mini(
                        'تغيير ونسخ رمز الماستر',
                        Icons.password_rounded,
                        () => _resetRoomMasterPassword(r),
                      ),
                      _mini(
                        'نسخ رمز الماستر الحالي',
                        Icons.copy_rounded,
                        () => _copyAccountPass(
                          {
                            if ((r['masterAccountId'] ?? '').toString().isNotEmpty)
                              'accountId': r['masterAccountId'],
                            'user': masterUser,
                            'roomId': id,
                          },
                          onMissing: () => _resetRoomMasterPassword(r),
                        ),
                      ),
                    ],
                    _mini(
                      featured ? 'جعلها عادية' : 'جعلها مميزة',
                      featured ? Icons.groups_rounded : Icons.star_rounded,
                      () => _setRoomFeatured(r, !featured),
                    ),
                    _mini(
                      'إضافة ROOT',
                      Icons.workspace_premium_rounded,
                      () => _grantRoot(r),
                    ),
                    _mini(
                      'تعديل الاسم',
                      Icons.edit_rounded,
                      () => _renameRoom(r),
                    ),
                    _mini(
                      'نقل لدولة',
                      Icons.swap_horiz_rounded,
                      () => _moveRoom(r),
                    ),
                    _mini(
                      'حذف',
                      Icons.delete_outline_rounded,
                      () => _deleteRoom(r),
                      danger: true,
                    ),
                  ],
          ),
        ],
      ),
    );
  }

  /* ── الأسماء المسجلة ──
   * الدعم الفني: يضيف، يعدّل (الاسم/المدة/اللوحة/النوع/الرمز)، ينسخ الرمز، يحذف.
   * صاحب اللوحة: يشوف ملفات لوحته فقط ويگدر يغيّر رمزها فقط. */
  bool _matchesQuery(Iterable<Object?> values) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    for (final value in values) {
      if (value == null) continue;
      if (value.toString().toLowerCase().contains(query)) return true;
    }
    return false;
  }

  Widget _searchBox() {
    final hint = _tab == 0
        ? (_roomOwner ? 'بحث بالغرف' : 'بحث بالغرف أو الروتات أو رقم اللوحة')
        : _tab == 1
        ? 'بحث بالحسابات أو رقم اللوحة'
        : (!_roomOwner && _tab == 7)
        ? 'بحث بالتبليغات: غرفة أو اسم أو رقم لوحة'
        : (!_roomOwner && _tab == 8)
        ? 'بحث بالروتات: اسم أو غرفة أو رقم لوحة'
        : 'بحث بالأسماء المسجلة أو رقم اللوحة';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 40,
        child: TextField(
          controller: _search,
          onChanged: (value) => setState(() => _query = value),
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 13, color: _kMute),
            prefixIcon: const Icon(Icons.search_rounded, size: 19),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح البحث',
                    icon: const Icon(Icons.close_rounded, size: 17),
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  bool get _searchableTab =>
      _tab == 0 ||
      _tab == 1 ||
      _tab == (_roomOwner ? 5 : 4) ||
      (!_roomOwner && (_tab == 7 || _tab == 8));

  bool _roomMatchesQuery(Map<String, dynamic> room) {
    final roots = room['rootUsers'];
    return _matchesQuery(<Object?>[
      room['name'],
      room['id'],
      room['countryName'],
      room['ownerDisplayName'],
      room['masterUser'],
      room['panelId'],
      if (roots is List) ...roots,
    ]);
  }

  bool _accountMatchesQuery(Map<String, dynamic> account) =>
      _matchesQuery(<Object?>[
        account['user'],
        account['displayName'],
        account['email'],
        account['phone'],
        account['panelId'],
        account['roomName'],
        account['rankName'],
      ]);

  bool _registeredMatchesQuery(Map<String, dynamic> entry) =>
      _matchesQuery(<Object?>[
        entry['user'],
        entry['realName'],
        entry['panelId'],
        entry['byName'],
      ]);

  /* ── التبليغات — للدعم الفني ── */
  Widget _reportsView() {
    final visible = _reports
        .where(
          (report) => _matchesQuery(<Object?>[
            report['roomName'],
            report['roomId'],
            report['byName'],
            report['targetName'],
            report['reason'],
            report['panelId'],
          ]),
        )
        .toList(growable: false);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        if (_reports.isNotEmpty) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _mini(
              'حذف كل التبليغات',
              Icons.delete_sweep_rounded,
              () => _deleteReports(all: true),
              danger: true,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_reports.isEmpty)
          _empty('ماكو تبليغات')
        else if (visible.isEmpty)
          _empty('ماكو نتيجة لهذا البحث')
        else
          ...visible.map(_reportCard),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _reportCard(Map<String, dynamic> report) {
    final id = (report['id'] ?? '').toString();
    final isRoom = (report['kind'] ?? 'room').toString() == 'room';
    final roomName = (report['roomName'] ?? '').toString();
    final roomId = (report['roomId'] ?? '').toString();
    final byName = (report['byName'] ?? '').toString();
    final targetName = (report['targetName'] ?? '').toString();
    final reason = (report['reason'] ?? '').toString().trim();
    final panelId = (report['panelId'] as num?)?.toInt() ?? 0;
    final date = DateTime.fromMillisecondsSinceEpoch(
      (report['at'] as num?)?.toInt() ?? 0,
    ).toLocal();
    final time =
        '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPaper,
        borderRadius: BorderRadius.circular(14),
        boxShadow: _kCardShadow,
        border: Border.all(color: _kRed.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isRoom ? Icons.meeting_room_rounded : Icons.person_rounded,
                size: 18,
                color: _kRed,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isRoom
                      ? 'تبليغ على غرفة: $roomName'
                      : 'تبليغ على عضو: $targetName',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: _kInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'الغرفة: $roomName · $roomId · ${panelId > 0 ? 'لوحة $panelId' : 'بدون لوحة'}',
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          Text(
            'المبلّغ: $byName · $time',
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          if (reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'السبب: $reason',
                style: const TextStyle(fontSize: 13, color: _kInk),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _mini(
                'حذف التبليغ',
                Icons.delete_outline_rounded,
                () => _deleteReports(id: id),
                danger: true,
              ),
              _mini(
                'حذف تبليغات هذه الغرفة',
                Icons.cleaning_services_rounded,
                () => _deleteReports(roomId: roomId),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _deleteReports({
    String id = '',
    String roomId = '',
    bool all = false,
  }) async {
    final api = _api;
    if (api == null) return;
    if (all || roomId.isNotEmpty) {
      final sure = await _confirm(
        'حذف التبليغات',
        all ? 'تريد تحذف كل التبليغات؟' : 'تريد تحذف كل تبليغات هذه الغرفة؟',
      );
      if (sure != true) return;
    }
    final result = await api.delete('/reports/delete', {
      if (id.isNotEmpty) 'id': id,
      if (roomId.isNotEmpty) 'roomId': roomId,
      if (all) 'all': true,
    });
    _after(result, 'تم حذف التبليغ');
  }

  Future<String?> _slotInput(String label, [String initial = '']) =>
      _prompt(label, TextEditingController(text: initial));

  Future<void> _grantSlots(int? panel) async {
    if (panel == null) return;
    var kind = 'royal';
    var count = '10';
    var days = '30';
    var error = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (_, update) => AlertDialog(
        title: Text('منح خانات للوحة $panel'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            initialValue: kind,
            decoration: const InputDecoration(labelText: 'نوع الخانة'),
            items: [
              for (final type in const {'protected':'ملف عادي', 'royal':'ملكي', 'premium':'مميز', 'root':'ROOT'}.entries)
                DropdownMenuItem(value: type.key, child: Text(type.value)),
            ],
            onChanged: (value) { if (value != null) update(() => kind = value); },
          ),
          TextFormField(initialValue: count, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'عدد الخانات'),
            onChanged: (value) => count = value),
          TextFormField(initialValue: days, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'أيام الصلاحية من التفعيل'),
            onChanged: (value) => days = value),
          if (error.isNotEmpty) Text(error, style: const TextStyle(color: _kRed)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            final n = int.tryParse(count.trim()) ?? 0;
            final d = int.tryParse(days.trim()) ?? 0;
            if (n < 1 || n > 100 || d < 1 || d > 3650) {
              update(() => error = 'اختار من 1 إلى 100 خانة ومدة من 1 إلى 3650 يوم');
              return;
            }
            Navigator.pop(ctx, true);
          }, child: const Text('منح الخانات')),
        ],
      )),
    );
    if (!mounted || confirmed != true) return;
    _after(await _api!.post('/slots', {'panelId': panel, 'kind': kind, 'count': int.parse(count.trim()),
      'days': int.parse(days.trim()), 'action': 'grant'}), 'تمت إضافة الخانات إلى لوحة $panel');
  }

  Widget _slotCard(Map<String,dynamic> slot, bool manage) {
    final kind=slot['kind'];
    final label={'protected':'ملف عادي','premium':'مميز','royal':'ملكي','root':'ROOT'}[kind];
    final state=slot['state'];
    final status={'empty':'فارغة','pending':'بانتظار الموافقة','rejected':'مرفوض','active':'مفعّلة'}[state];
    final data={'panelId':slot['panelId'],'id':slot['id']};
    return Card(child:ListTile(title:Text('$label · $status · ${slot['days']} يوم'),
      subtitle:Text('لوحة ${slot['panelId']}  ${slot['user'] ?? ''}  ${slot['reason'] ?? ''}'),
      trailing:manage && state=='pending' ? Wrap(children:[
        IconButton(tooltip:'موافقة',icon:const Icon(Icons.check),onPressed:() async {
          _after(await _api!.post('/registered-name/create',{...data,'slotId':slot['id']}),'تم تفعيل الاسم');
        }),
        IconButton(tooltip:'رفض',icon:const Icon(Icons.close),onPressed:() async {
          final reason=await _slotInput('سبب رفض الاسم','تم رفض الاسم');
          if(reason!=null) _after(await _api!.post('/slots',{...data,'action':'reject','reason':reason}),'تم الرفض');
        }),
      ]) : null,
      onTap:manage || !['empty','rejected'].contains(state) ? null : () async {
        final user=await _slotInput('اسم المستخدم');
        if(!mounted || user==null) return;
        if(kind=='root'){
          final pass=await _askPassword('رمز الروت', minLength: 1);
          if(pass!=null) _after(await _api!.post('/root/grant',{'slotId':slot['id'],'user':user,'pass':pass}),'تم تفعيل الروت');
        } else {
          final pass = await _askPassword('رمز الملف', minLength: 1);
          if (!mounted || pass == null) return;
          _after(await _api!.post('/slots',{...data,'action':'submit','user':user,'pass':pass}),'تم إرسال الاسم للدعم');
        }
      }));
  }

  Widget _panelRequestsView() {
    final pending = _slots.where((slot) => slot['state'] == 'pending').toList();
    if (pending.isEmpty) return _empty('ماكو طلبات بانتظار الموافقة');
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: pending.length,
      itemBuilder: (_, index) => _slotCard(pending[index], true),
    );
  }

  Widget _registeredNamesView() {
    final canManage = _isSupport && !_roomOwner;
    final visible = _registeredNames
        .where(_registeredMatchesQuery)
        .toList(growable: false);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (canManage) ...[
          _primaryBtn(
            'إضافة اسم مسجل',
            Icons.verified_rounded,
            _createRegisteredName,
          ),
          const SizedBox(height: 12),
        ] else
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              'اضغط على خانة فارغة لتفعيل روت أو تقديم اسم مسجل للموافقة.',
              style: TextStyle(fontSize: 13, color: _kMute),
            ),
          ),
        if (!canManage)
          for (final slot in _slots.where((slot) => slot['state'] != 'active'))
            _slotCard(slot, false),
        if (_registeredNames.isEmpty && (canManage || _slots.isEmpty))
          _empty(canManage ? 'ماكو أسماء مسجلة بعد' : 'ماكو ملفات مسجلة على لوحتك')
        else if (_registeredNames.isNotEmpty && visible.isEmpty)
          _empty('ماكو نتيجة لهذا البحث')
        else
          for (final kind in const {'royal': 'الملكي', 'premium': 'المميز', 'protected': 'الملفات العادية'}.entries)
            if (visible.any((entry) => normalizeRegisteredProfileType(entry['profileType']) == kind.key)) ...[
              Padding(padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(kind.value, style: Theme.of(context).textTheme.titleMedium)),
              for (final entry in visible)
                if (normalizeRegisteredProfileType(entry['profileType']) == kind.key)
                  _registeredNameCard(entry, canManage),
            ],
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _registeredNameCard(Map<String, dynamic> entry, bool canManage) {
    final user = (entry['user'] ?? '').toString();
    final realName = (entry['realName'] ?? '').toString().trim();
    final active = entry['active'] == true;
    final profileType = normalizeRegisteredProfileType(entry['profileType']);
    final panelId = (entry['panelId'] as num?)?.toInt() ?? 0;
    final views = (entry['viewCount'] as num?)?.toInt() ?? 0;
    final talk = (entry['talkCount'] as num?)?.toInt() ?? 0;
    final bans = (entry['banCount'] as num?)?.toInt() ?? 0;
    final presence = (entry['presencePercent'] as num?)?.toDouble() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPaper,
        borderRadius: BorderRadius.circular(14),
        boxShadow: _kCardShadow,
        border: Border.all(
          color: active ? _kGreen.withValues(alpha: 0.4) : _kLine,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image(
                image: (entry['badge'] ?? '').toString().isEmpty ? AssetImage(registeredProfileBadgeAsset(profileType)!) :
                  NetworkImage('$kHttpBase${entry['badge']}'),
                width: 24,
                height: 24,
                fit: BoxFit.contain,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  user,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: _kInk,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _kSoft2,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  panelId > 0 ? 'لوحة $panelId' : 'بدون لوحة',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: panelId > 0 ? _kInk : _kOrange,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${profileType == 'premium' ? 'مميز' : profileType == registeredProfileRoyal ? 'ملكي' : 'ملف محمي عادي'}${realName.isEmpty ? '' : ' · الاسم: $realName'}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${_dateText((entry['startsAt'] as num?)?.toInt() ?? 0)} — ${_dateText((entry['expiresAt'] as num?)?.toInt() ?? 0)}',
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          Text(
            'مشاهدات $views · التواجد ${presence.toStringAsFixed(1)}% · التحدث $talk · الحظر $bans',
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          Text(
            active ? 'فعال' : 'غير فعال / خارج الصلاحية',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: active ? _kGreen : _kMute,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canManage)
                _mini(
                  'نسخ الرمز',
                  Icons.copy_rounded,
                  () => _copyRegisteredNamePass(user),
                ),
              _mini(
                'تغيير الرمز',
                Icons.password_rounded,
                () => _changeRegisteredNamePass(user),
              ),
              if (canManage) ...[
                _mini(
                  'تعديل',
                  Icons.edit_rounded,
                  () => _editRegisteredName(entry),
                ),
                _mini(
                  'حذف',
                  Icons.delete_outline_rounded,
                  () => _deleteRegisteredName(user),
                  danger: true,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _registeredApiError(Map<String, dynamic> result) {
    final error = result['error'];
    if (error == null) return '';
    final message = (result['message'] ?? '').toString().trim();
    return message.isNotEmpty ? message : error.toString();
  }

  Future<void> _copyRegisteredNamePass(String user) async {
    final api = _api;
    if (api == null) return;
    final result = await api.post('/registered-name/pass/view', {'user': user});
    if (!mounted) return;
    final error = _registeredApiError(result);
    if (error.isNotEmpty) {
      _toast(
        error == 'ما لقينا الحساب'
            ? 'السيرفر قديم وما يدعم نسخ رمز الاسم المسجل — حدّث السيرفر'
            : error,
      );
      return;
    }
    final pass = (result['pass'] ?? '').toString();
    if (pass.isEmpty) {
      _toast('ماكو رمز محفوظ لهذا الاسم');
      return;
    }
    _copyQuietly('رمز «$user»', pass);
  }

  Future<void> _changeRegisteredNamePass(String user) async {
    final api = _api;
    if (api == null) return;
    final chosen = await _askPassword('رمز جديد لـ«$user»', minLength: 1);
    if (chosen == null) return;
    final result = await api.post('/registered-name/pass', {
      'user': user,
      if (chosen.isNotEmpty) 'pass': chosen,
    });
    if (!mounted) return;
    final error = _registeredApiError(result);
    if (error.isNotEmpty) {
      _toast(
        error == 'ما لقينا الحساب'
            ? 'السيرفر قديم وما يدعم تغيير رمز الاسم المسجل — حدّث السيرفر'
            : error,
      );
      return;
    }
    await _refresh();
    if (!mounted) return;
    await _showRegisteredCredentials(
      title: 'تم تغيير رمز الاسم',
      user: (result['user'] ?? user).toString(),
      pass: (result['pass'] ?? chosen).toString(),
    );
  }

  Future<void> _showRegisteredCredentials({
    required String title,
    required String user,
    required String pass,
    List<String> lines = const <String>[],
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kPaper,
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(line, style: const TextStyle(fontSize: 13)),
                ),
              const SizedBox(height: 6),
              _credRow('الاسم المسجل', user, quietCopy: true),
              const SizedBox(height: 8),
              _credRow('رمز الاسم', pass, quietCopy: true),
              const SizedBox(height: 8),
              const Text(
                'أرسل هذين إلى صاحبه. بدون رمز صلاحية الغرفة يدخل كعضو عادي.',
                style: TextStyle(fontSize: 13, color: _kMute),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: '$user / $pass')),
            child: const Text('نسخ البيانات'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('تم'),
          ),
        ],
      ),
    );
  }

  DropdownButtonFormField<String> _registeredTypeField(
    String value,
    ValueChanged<String> onChanged,
  ) {
    DropdownMenuItem<String> item(String type, String label) =>
        DropdownMenuItem<String>(
          value: type,
          child: Row(
            children: [
              Image.asset(
                registeredProfileBadgeAsset(type)!,
                width: 20,
                height: 20,
              ),
              const SizedBox(width: 8),
              Text(label),
            ],
          ),
        );
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'نوع الملف',
        border: OutlineInputBorder(),
      ),
      items: [
        item('premium','مميز'),
        item(registeredProfileRoyal, 'ملكي'),
        item(registeredProfileProtected, 'ملف محمي عادي'),
      ],
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
    );
  }

  /// يتحقق أن رقم اللوحة المكتوب موجود فعلاً. «خلي اكدر اضيف للوحة الماعدها
  /// غرفة اسم مسجل طبيعي»: اللوحة بلا غرفة مقبولة (الاسم المسجل يدخل كل
  /// الغرف أصلاً، واللوحة بس للترتيب).
  String _registeredPanelProblem(int? panelId) {
    if (panelId == null || panelId < 2) return 'اكتب رقم لوحة صحيح';
    for (final account in _accounts) {
      if (panelIdOf(account) == panelId) return '';
    }
    return 'ماكو لوحة بالرقم $panelId';
  }

  Future<void> _createRegisteredName() async {
    final user = TextEditingController();
    final panel = TextEditingController();
    final pass = TextEditingController();
    var autoPass = true;
    Color? tint, glow;
    int strength=5;
    String? badgeData;
    var badgeScale = 1.0;
    var selectedProfileType = registeredProfileProtected;
    var royalEntry = false;
    final today = DateTime.now();
    var startDate = DateTime(today.year, today.month, today.day);
    var endDate = startDate.add(const Duration(days: 30));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: _kPaper,
          title: const Text('إضافة اسم مسجل'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: user,
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: panel,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'رقم اللوحة',
                    helperText: 'الملف ينزل بلوحة صاحب هذا الرقم',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                _registeredTypeField(
                  selectedProfileType,
                  (value) => setS(() => selectedProfileType = value),
                ),
                if (hasRoyalCard(selectedProfileType))
                  SwitchListTile(
                    title: const Text('دخول ملكي داخل الغرفة'),
                    value: royalEntry,
                    onChanged: (value) => setS(() => royalEntry = value),
                  ),
                if (roohDesktop && hasRoyalCard(selectedProfileType))
                  TextButton.icon(
                    icon: const Icon(Icons.visibility),
                    label: const Text('معاينة الدخول الملكي'),
                    onPressed: () => _previewWindowsRoyalEntry(
                      ctx, user.text.trim().isEmpty ? 'Gm3tna.Chat' : user.text.trim(),
                    ),
                  ),
                const SizedBox(height: 12),
                if (selectedProfileType=='premium') GlowColorPicker(value:tint,defaultColor:const Color(0xff8855cc),
                  previewName:user.text,onChanged:(c)=>tint=c,glowValue:glow,onGlowChanged:(c)=>glow=c,
                  glowStrength:strength,onGlowStrengthChanged:(n)=>strength=n),
                TextButton.icon(icon:const Icon(Icons.image), label:Text(badgeData==null?'تغيير شارة الاسم':'تم اختيار الشارة'),onPressed:() async {
                  final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['png','jpg','jpeg','gif','webp'],withData:true);
                  final bytes=picked?.files.single.bytes;
                  if(bytes==null || !ctx.mounted) return;
                  if(bytes.length>320*1024){_toast('الحد 320 كيلوبايت');return;}
                  setS(()=>badgeData=base64Encode(bytes));
                }),
                RegisteredBadgeSizeEditor(
                  name: user.text,
                  profileType: selectedProfileType,
                  scale: badgeScale,
                  badgeBase64: badgeData,
                  onScale: (v) => setS(() => badgeScale = v),
                  onDefault: () => setS(() { badgeData = null; badgeScale = 1.0; }),
                ),
                _dateButton('تاريخ البداية', startDate, () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: startDate,
                    firstDate: DateTime(today.year, today.month, today.day),
                    lastDate: DateTime(today.year + 10),
                  );
                  if (picked != null) setS(() => startDate = picked);
                }),
                const SizedBox(height: 8),
                _dateButton('تاريخ النهاية', endDate, () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: endDate.isBefore(startDate)
                        ? startDate
                        : endDate,
                    firstDate: startDate,
                    lastDate: DateTime(today.year + 10),
                  );
                  if (picked != null) setS(() => endDate = picked);
                }),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _passwordModeChips(
                    autoPass,
                    (value) => setS(() => autoPass = value),
                  ),
                ),
                if (!autoPass) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: pass,
                    decoration: const InputDecoration(
                      labelText: 'رمز الاسم',
                      helperText: 'بدون فراغات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (user.text.trim().length < 3) {
      _toast('الاسم لازم يكون 3 أحرف على الأقل');
      return;
    }
    final panelId = int.tryParse(panel.text.trim());
    final panelProblem = _registeredPanelProblem(panelId);
    if (panelProblem.isNotEmpty) {
      _toast(panelProblem);
      return;
    }
    final wantedPass = autoPass ? '' : pass.text.trim();
    if (!autoPass && (wantedPass.isEmpty || wantedPass.contains(' '))) {
      _toast('الرمز لازم يكون بدون فراغات');
      return;
    }
    final startsAt = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    ).millisecondsSinceEpoch;
    final expiresAt = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
      23,
      59,
      59,
    ).millisecondsSinceEpoch;
    final result = await _api!.post('/registered-name/create', {
      'user': user.text.trim(),
      'startsAt': startsAt,
      'expiresAt': expiresAt,
      'panelId': panelId,
      'badgeData': ?badgeData,
      'badgeScale': badgeScale,
      'nameColor':tint==null?'':GlowColorPicker.hex(tint!),
      'nameGlow':glow==null?'':GlowColorPicker.hex(glow!),
      'nameGlowStrength':strength,
      'profileType': selectedProfileType,
      'royalEntry': hasRoyalCard(selectedProfileType) && royalEntry,
      if (wantedPass.isNotEmpty) 'pass': wantedPass,
    });
    if (!mounted) return;
    final error = _registeredApiError(result);
    if (error.isNotEmpty) {
      _toast(error);
      return;
    }
    await _refresh();
    if (!mounted) return;
    bool? royalConfirmed;
    if (roohDesktop && hasRoyalCard(selectedProfileType)) {
      royalConfirmed = await _confirmWindowsRoyalEntry(user.text.trim(), royalEntry);
      if (!mounted) return;
      if (!royalConfirmed) {
        _toast('تم إنشاء الملف، لكن السيرفر لم يؤكد إعداد الدخول الملكي');
      }
    } else if (hasRoyalCard(selectedProfileType) && royalEntry && !_registeredRoyalEntrySaved(user.text.trim(), true)) {
      _toast('تم إنشاء الملف، لكن السيرفر لم يؤكد تفعيل الدخول الملكي');
    }
    final returnedPass = (result['pass'] ?? '').toString();
    if (wantedPass.isNotEmpty && returnedPass != wantedPass) {
      _toast('السيرفر قديم وتجاهل الرمز المكتوب — الرمز الظاهر هو الفعّال');
    }
    await _showRegisteredCredentials(
      title: 'تم إنشاء الاسم المسجل',
      user: (result['user'] ?? user.text.trim()).toString(),
      pass: (result['pass'] ?? wantedPass).toString(),
      lines: <String>[
        'الصلاحية: ${_dateText(startsAt)} — ${_dateText(expiresAt)}',
        'نوع الملف: ${selectedProfileType == 'premium' ? 'مميز' : selectedProfileType == registeredProfileRoyal ? 'ملكي' : 'ملف محمي عادي'}',
        'اللوحة: $panelId',
        if (royalConfirmed != null)
          royalConfirmed
              ? (royalEntry ? 'الدخول الملكي: مفعّل' : 'الدخول الملكي: متوقف')
              : 'الدخول الملكي: لم يؤكد الخادم الحفظ',
      ],
    );
  }

  Future<void> _previewWindowsRoyalEntry(BuildContext parent, String name) async {
    await showDialog<void>(
      context: parent,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kPaper,
        title: const Text('معاينة الدخول الملكي (ويندوز)'),
        content: SizedBox(
          width: 590,
          height: 320,
          child: DesktopRoyalEntry(name: name),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  // Verify against a fresh authenticated response rather than an older panel
  // snapshot. An old server or a failed request must never appear as "saved".
  Future<bool> _confirmWindowsRoyalEntry(String user, bool expected) async {
    final api = _api;
    if (api == null) return false;
    try {
      final result = await api.get('/registered-names');
      final raw = result['registeredNames'];
      if (!mounted || result['error'] != null || raw is! List) return false;
      final rows = raw.whereType<Map>().map((entry) =>
          Map<String, dynamic>.from(entry)).toList();
      setState(() => _registeredNames = rows);
      return rows.any((entry) =>
          (entry['user'] ?? '').toString().toLowerCase() == user.toLowerCase() &&
          entry['royalEntry'] is bool && entry['royalEntry'] == expected);
    } catch (_) {
      return false;
    }
  }

  bool _registeredRoyalEntrySaved(String user, bool expected) =>
      _registeredNames.any((entry) =>
          (entry['user'] ?? '').toString().toLowerCase() == user.toLowerCase() &&
          entry['royalEntry'] == expected);

  Future<void> _editRegisteredName(Map<String, dynamic> entry) async {
    final api = _api;
    if (api == null) return;
    final currentUser = (entry['user'] ?? '').toString();
    final currentPanelId = (entry['panelId'] as num?)?.toInt() ?? 0;
    final user = TextEditingController(text: currentUser);
    final panel = TextEditingController(
      text: currentPanelId > 0 ? '$currentPanelId' : '',
    );
    final pass = TextEditingController();
    // عدادات الملف (مشاهدات، تحدث، حظر، تواجد) يعدلها الدعم.
    String numText(Object? v) => v is num ? (v % 1 == 0 ? '${v.toInt()}' : '$v') : '';
    final views = TextEditingController(text: numText(entry['viewCount']));
    final talks = TextEditingController(text: numText(entry['talkCount']));
    final bans = TextEditingController(text: numText(entry['banCount']));
    final presence = TextEditingController(
      text: numText(entry['presenceOverride']),
    );
    Color? initialColor(String key) {
      final argb=parseSupportNameColor(entry[key]);
      return argb==null ? null : Color(argb);
    }
    Color? tint=initialColor('nameColor'), glow=initialColor('nameGlow');
    int strength=(entry['nameGlowStrength'] as num?)?.toInt() ?? 5;
    var movingColors = <Color>[
      if (entry['nameColors'] is List)
        for (final value in entry['nameColors'] as List)
          if (parseSupportNameColor(value) case final int argb) Color(argb),
    ];
    String? badgeData;
    bool resetBadge = false;
    var badgeScale = ((entry['badgeScale'] as num?)?.toDouble() ?? 1.0)
        .clamp(kBadgeScaleMin, kBadgeScaleMax).toDouble();
    var selectedProfileType = normalizeRegisteredProfileType(
      entry['profileType'],
    );
    var royalEntry = entry['royalEntry'] == true;
    final today = DateTime.now();
    final startMs = (entry['startsAt'] as num?)?.toInt() ?? 0;
    final endMs = (entry['expiresAt'] as num?)?.toInt() ?? 0;
    var startDate = startMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(startMs)
        : DateTime(today.year, today.month, today.day);
    var endDate = endMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(endMs)
        : startDate.add(const Duration(days: 30));
    startDate = DateTime(startDate.year, startDate.month, startDate.day);
    endDate = DateTime(endDate.year, endDate.month, endDate.day);
    if (endDate.isBefore(startDate)) endDate = startDate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: _kPaper,
          title: Text('تعديل «$currentUser»'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: user,
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: panel,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'رقم اللوحة',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                _registeredTypeField(
                  selectedProfileType,
                  (value) => setS(() => selectedProfileType = value),
                ),
                if (hasRoyalCard(selectedProfileType))
                  SwitchListTile(
                    title: const Text('دخول ملكي داخل الغرفة'),
                    value: royalEntry,
                    onChanged: (value) => setS(() => royalEntry = value),
                  ),
                if (roohDesktop && hasRoyalCard(selectedProfileType))
                  TextButton.icon(
                    icon: const Icon(Icons.visibility),
                    label: const Text('معاينة الدخول الملكي'),
                    onPressed: () => _previewWindowsRoyalEntry(
                      ctx, user.text.trim().isEmpty ? 'Gm3tna.Chat' : user.text.trim(),
                    ),
                  ),
                const SizedBox(height: 12),
                if (selectedProfileType=='premium') GlowColorPicker(value:tint,defaultColor:const Color(0xff8855cc),
                  previewName:user.text,onChanged:(c)=>tint=c,glowValue:glow,onGlowChanged:(c)=>glow=c,
                  glowStrength:strength,onGlowStrengthChanged:(n)=>strength=n),
                if (selectedProfileType=='premium')
                  MovingNameColorsEditor(
                    name: user.text,
                    colors: movingColors,
                    onChanged: (next) => setS(() => movingColors = next),
                  ),
                TextButton.icon(icon:const Icon(Icons.image), label:Text(badgeData==null?'تغيير شارة الاسم':'تم اختيار الشارة'),onPressed:() async {
                  final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['png','jpg','jpeg','gif','webp'],withData:true);
                  final bytes=picked?.files.single.bytes;
                  if(bytes==null || !ctx.mounted) return;
                  if(bytes.length>320*1024){_toast('الحد 320 كيلوبايت');return;}
                  setS(() { badgeData=base64Encode(bytes); resetBadge=false; });
                }),
                RegisteredBadgeSizeEditor(
                  name: user.text,
                  profileType: selectedProfileType,
                  scale: badgeScale,
                  badgeBase64: badgeData,
                  badgeUrl: resetBadge ? '' : (entry['badge'] ?? '').toString(),
                  onScale: (v) => setS(() => badgeScale = v),
                  // «من ادوس افتراضي يرجعني على الاصلية»: الشارة الأصلية وحجمها.
                  onDefault: () => setS(() { badgeData = null; resetBadge = true; badgeScale = 1.0; }),
                ),
                _dateButton('تاريخ البداية', startDate, () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: startDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(today.year + 10),
                  );
                  if (picked != null) {
                    setS(() {
                      startDate = picked;
                      if (endDate.isBefore(startDate)) endDate = startDate;
                    });
                  }
                }),
                const SizedBox(height: 8),
                _dateButton('تاريخ النهاية', endDate, () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: endDate,
                    firstDate: startDate,
                    lastDate: DateTime(today.year + 10),
                  );
                  if (picked != null) setS(() => endDate = picked);
                }),
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  decoration: const InputDecoration(
                    labelText: 'رمز جديد (اختياري)',
                    helperText: 'اتركه فارغ حتى يبقى الرمز الحالي',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'عدادات الملف',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 8),
                for (final (controller, label, helper) in [
                  (views, 'المشاهدات', ''),
                  (talks, 'التحدث', ''),
                  (presence, 'التواجد %', 'فارغ = يحسبه السيرفر تلقائياً'),
                  (bans, 'الحظر', ''),
                ]) ...[
                  TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: label,
                      helperText: helper.isEmpty ? null : helper,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final nextUser = user.text.trim();
    if (nextUser.length < 3) {
      _toast('الاسم لازم يكون 3 أحرف على الأقل');
      return;
    }
    final panelId = int.tryParse(panel.text.trim());
    final panelProblem = _registeredPanelProblem(panelId);
    if (panelProblem.isNotEmpty) {
      _toast(panelProblem);
      return;
    }
    final wantedPass = pass.text.trim();
    if (wantedPass.contains(' ')) {
      _toast('الرمز لازم يكون بدون فراغات');
      return;
    }
    final result = await api.post('/registered-name/update', {
      'user': currentUser,
      if (nextUser != currentUser) 'newUser': nextUser,
      'panelId': panelId,
      'badgeData': ?badgeData,
      if(resetBadge) 'resetBadge':true,
      'badgeScale': badgeScale,
      'nameColor':tint==null?'':GlowColorPicker.hex(tint!),
      'nameGlow':glow==null?'':GlowColorPicker.hex(glow!),
      'nameGlowStrength':strength,
      'nameColors': selectedProfileType == 'premium' && movingColors.length >= 2
          ? [for (final color in movingColors) MovingNameColorsEditor.hex(color)]
          : const <String>[],
      'profileType': selectedProfileType,
      'royalEntry': hasRoyalCard(selectedProfileType) && royalEntry,
      'startsAt': startDate.millisecondsSinceEpoch,
      'expiresAt': DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        23,
        59,
        59,
      ).millisecondsSinceEpoch,
      if (wantedPass.isNotEmpty) 'pass': wantedPass,
      if (int.tryParse(views.text.trim()) != null)
        'viewCount': int.parse(views.text.trim()),
      if (int.tryParse(talks.text.trim()) != null)
        'talkCount': int.parse(talks.text.trim()),
      if (int.tryParse(bans.text.trim()) != null)
        'banCount': int.parse(bans.text.trim()),
      'presencePercent': double.tryParse(presence.text.trim()) ?? '',
    });
    if (!mounted) return;
    final error = _registeredApiError(result);
    if (error.isNotEmpty) {
      _toast(error);
      return;
    }
    await _refresh();
    if (!mounted) return;
    bool? royalConfirmed;
    if (roohDesktop && hasRoyalCard(selectedProfileType)) {
      royalConfirmed = await _confirmWindowsRoyalEntry(nextUser, royalEntry);
      if (!mounted) return;
      if (!royalConfirmed) {
        _toast('السيرفر لم يؤكد حفظ إعداد الدخول الملكي');
      }
    } else if (hasRoyalCard(selectedProfileType) && !_registeredRoyalEntrySaved(nextUser, royalEntry)) {
      _toast('السيرفر لم يؤكد حفظ إعداد الدخول الملكي');
    }
    if (wantedPass.isNotEmpty) {
      await _showRegisteredCredentials(
        title: 'تم تعديل الاسم المسجل',
        user: nextUser,
        pass: wantedPass,
        lines: [
          if (royalConfirmed != null)
            royalConfirmed
                ? (royalEntry ? 'الدخول الملكي: مفعّل' : 'الدخول الملكي: متوقف')
                : 'الدخول الملكي: لم يؤكد الخادم الحفظ',
        ],
      );
    } else {
      if (royalConfirmed == false) {
        _toast('تم تعديل الملف، لكن الدخول الملكي غير مؤكد');
      } else {
        _toast(royalConfirmed == true
            ? (royalEntry ? 'تم الحفظ وتفعيل الدخول الملكي' : 'تم الحفظ وإيقاف الدخول الملكي')
            : 'تم تعديل الاسم المسجل');
      }
    }
  }

  Future<void> _deleteRegisteredName(String user) async {
    final sure = await _confirm('حذف الاسم المسجل', 'تريد تحذف تسجيل «$user»؟');
    if (sure != true) return;
    final result = await _api!.post('/registered-name/delete', {
      'user': user,
    });
    _after(result, 'انحذف الاسم المسجل');
  }

  Widget _announcementView() {
    final selected =
        _rooms.any(
          (room) => (room['id'] ?? '').toString() == _announcementTargetRoomId,
        )
        ? _announcementTargetRoomId!
        : '';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'اكتب رسالة نظام تظهر في العام داخل كل الغرف أو الغرفة المحددة.',
          style: TextStyle(fontSize: 13, color: _kMute),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'جهة الإرسال',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('جميع الغرف')),
            ..._rooms.map((room) {
              final id = (room['id'] ?? '').toString();
              return DropdownMenuItem<String>(
                value: id,
                child: Text(
                  (room['name'] ?? id).toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }),
          ],
          onChanged: (value) => setState(
            () => _announcementTargetRoomId = value == null || value.isEmpty
                ? null
                : value,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _announcementController,
          maxLength: 500,
          minLines: 3,
          maxLines: 6,
          onChanged: (value) => _announcementText = value,
          decoration: const InputDecoration(
            labelText: 'نص الرسالة',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        _primaryBtn(
          'إرسال رسالة النظام',
          Icons.send_rounded,
          _sendAnnouncement,
        ),
      ],
    );
  }

  Future<void> _sendAnnouncement() async {
    final text = _announcementText.trim();
    if (text.isEmpty) {
      _toast('اكتب نص الرسالة أولاً');
      return;
    }
    final roomName = _announcementTargetRoomId == null
        ? 'جميع الغرف'
        : (_rooms.firstWhere(
                    (room) =>
                        (room['id'] ?? '').toString() ==
                        _announcementTargetRoomId,
                    orElse: () => {'name': 'غرفة محددة'},
                  )['name'] ??
                  'غرفة محددة')
              .toString();
    final sure = await _confirm(
      'تأكيد إرسال رسالة',
      'ستظهر الرسالة التالية في $roomName باسم «الدعم الفني»:\n\n$text',
      okLabel: 'إرسال',
      danger: false,
    );
    if (sure != true || _api == null) return;
    final result = await _api!.post('/announcement', {
      'text': text,
      'roomId': _announcementTargetRoomId ?? '',
    });
    if (result['error'] != null) {
      _toast(result['error'].toString());
      return;
    }
    _announcementText = '';
    _announcementController.clear();
    final count = (result['rooms'] as num?)?.toInt() ?? 0;
    _toast('وصلت رسالة النظام إلى $count غرفة');
    await _refresh();
  }

  Widget _logsManagementView() {
    final selected =
        _rooms.any((room) => (room['id'] ?? '').toString() == _logTargetRoomId)
        ? _logTargetRoomId!
        : '';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'اختر نطاق الحذف. حذف سجل الدخول والخروج لا يمس تقارير المشرفين أو تغييرات الحسابات.',
          style: TextStyle(fontSize: 13, color: _kMute),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'نطاق السجلات',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('كل الغرف')),
            ..._rooms.map((room) {
              final id = (room['id'] ?? '').toString();
              return DropdownMenuItem<String>(
                value: id,
                child: Text(
                  (room['name'] ?? id).toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }),
          ],
          onChanged: (value) => setState(
            () => _logTargetRoomId = value == null || value.isEmpty
                ? null
                : value,
          ),
        ),
        const SizedBox(height: 14),
        _mini(
          'حذف سجل الرسائل الخاصة بالسيرفر',
          Icons.delete_sweep_rounded,
          () => _clearSupportLogs('dm'),
          danger: true,
        ),
        const SizedBox(height: 8),
        _mini(
          'حذف سجل الدخول والخروج',
          Icons.history_toggle_off_rounded,
          () => _clearSupportLogs('presence'),
          danger: true,
        ),
      ],
    );
  }

  Future<void> _clearSupportLogs(String kind) async {
    final isDm = kind == 'dm';
    final scope = _logTargetRoomId == null
        ? 'كل الغرف'
        : (_rooms.firstWhere(
                    (room) => (room['id'] ?? '').toString() == _logTargetRoomId,
                    orElse: () => {'name': 'الغرفة المحددة'},
                  )['name'] ??
                  'الغرفة المحددة')
              .toString();
    final sure = await _confirm(
      isDm ? 'حذف رسائل الخاص' : 'حذف سجل الدخول والخروج',
      'سيُحذف ${isDm ? 'سجل الخاص المخزن بالسيرفر' : 'سجل الدخول والخروج'} من $scope. هذا الإجراء لا يمكن التراجع عنه.',
    );
    if (sure != true || _api == null) return;
    final result = await _api!.delete('/logs/clear', {
      'kind': kind,
      'roomId': _logTargetRoomId ?? '',
    });
    if (result['error'] != null) {
      _toast(result['error'].toString());
      return;
    }
    await _refresh();
    final deleted = (result['deletedEntries'] as num?)?.toInt() ?? 0;
    _toast('انحذفت $deleted سجلات');
  }

  /* ── الحسابات ── */
  Widget _accountsView() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_roomOwner) ...[
          _primaryBtn(
            'إضافة حساب للروم',
            Icons.person_add_rounded,
            _createAccount,
          ),
          const SizedBox(height: 12),
        ],
        if (_accounts.isEmpty)
          _empty('ماكو حسابات بعد')
        else if (!_accounts.any(_accountMatchesQuery))
          _empty('ماكو نتيجة لهذا البحث')
        else
          ..._accounts.where(_accountMatchesQuery).map(_accountCard),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _accountCard(Map<String, dynamic> a) {
    final user = (a['user'] ?? '').toString();
    final rank = (a['rank'] ?? 'mod').toString();
    final email = (a['email'] ?? '').toString();
    final phone = (a['phone'] ?? '').toString();
    final tone = rankToneFor(rank);
    final roomId = (a['roomId'] ?? '').toString();
    final on = a['enabled'] != false;
    final active = a['active'] == true;
    final deviceLockEnabled = a['deviceLockEnabled'] == true;
    final lockBound = a['lockBound'] == true;
    final primaryMaster = a['primaryMaster'] == true || rank == 'owner';
    final pendingAssignment = a['pendingAssignment'] == true;
    final linkedRoomCount = (a['roomCount'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPaper,
        borderRadius: BorderRadius.circular(16),
        boxShadow: _kCardShadow,
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.person_rounded, color: tone, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    Text(
                      '${rankLabelFor(rank)}'
                      '${!_roomOwner && rank == 'root' && a['panelId'] != null ? ' · لوحة ${a['panelId']}' : ''}'
                      '${!_roomOwner && rank == 'panel' && a['panelId'] != null ? ' · لوحة ${a['panelId']}' : ''}'
                      '${rank == 'panel'
                          ? (pendingAssignment ? ' · بانتظار ربط غرفة' : ' · $linkedRoomCount غرف')
                          : roomId.isEmpty
                          ? ' · حساب عام'
                          : ' · ${(a['roomName'] ?? roomId)}'}'
                      '${!on
                          ? ' · موقوف'
                          : rank == 'panel' && !active
                          ? ' · غير فعّالة'
                          : ''}'
                      '${rank == 'root' ? ' · البداية ${_dateText((a['startsAt'] as num?)?.toInt() ?? 0)} · النهاية ${_dateText((a['expiresAt'] as num?)?.toInt() ?? 0)}' : ''}'
                      '${deviceLockEnabled ? (lockBound ? ' · قفل جهاز مفعّل' : ' · القفل ينتظر أول دخول') : ''}'
                      '${!_roomOwner && rank == 'panel' && email.isNotEmpty ? ' · البريد: $email' : ''}'
                      '${!_roomOwner && rank == 'panel' && phone.isNotEmpty ? ' · الهاتف: $phone' : ''}',
                      style: TextStyle(fontSize: 13, color: tone),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _copy('الاسم', user),
                icon: const Icon(Icons.copy_rounded, size: 18, color: _kMute),
                tooltip: 'انسخ الاسم',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _roomOwner
                ? [
                    if (rank == 'root')
                      _mini(
                        'تغيير اسم ROOT',
                        Icons.edit_rounded,
                        () => _renameAccount(a),
                      ),
                    if (rank != 'root' && !primaryMaster)
                      _mini(
                        'الرتبة',
                        Icons.military_tech_rounded,
                        () => _changeRank(a),
                      ),
                    if (!primaryMaster && rank != 'root')
                      _mini(
                        'تغيير الاسم',
                        Icons.edit_rounded,
                        () => _renameAccount(a),
                      ),
                    if (!primaryMaster)
                      _mini(
                        'الصلاحيات',
                        Icons.tune_rounded,
                        () => _editPermissions(a),
                      ),
                    _mini(
                      'تغيير الرمز',
                      Icons.key_rounded,
                      () => _changePass(a),
                    ),
                    if (!primaryMaster)
                      _mini(
                        'حذف',
                        Icons.delete_outline_rounded,
                        () => _deleteAccount(a),
                        danger: true,
                      ),
                  ]
                : [
                    if (_isSupport && rank == 'panel' && on && active)
                      _mini('منح خانات', Icons.add_box_outlined, () => _grantSlots(panelIdOf(a))),
                    if (_isSupport && rank == 'panel' && on && active)
                      _mini(
                        'إضافة غرفة لهذه اللوحة',
                        Icons.add_business_rounded,
                        () {
                          final id = panelIdOf(a);
                          if (id != null) {
                            _createRoom(preselectedPanelId: id);
                          }
                        },
                      ),
                    _mini(
                      'تغيير اسم اللوحة',
                      Icons.edit_rounded,
                      () => _renameAccount(a),
                    ),
                    _mini(
                      'تغيير رمز اللوحة',
                      Icons.key_rounded,
                      () => _changePass(a),
                    ),
                    if (_isSupport)
                      _mini(
                        'نسخ رمز اللوحة',
                        Icons.copy_rounded,
                        () => _copyAccountPass(a),
                      ),
                    if (_isSupport || _isAppOwner)
                      _mini(
                        'حذف اللوحة',
                        Icons.delete_outline_rounded,
                        () => _deleteAccount(a),
                        danger: true,
                      ),
                  ],
          ),
        ],
      ),
    );
  }

  Widget _roomLogView() => _logList(
    _roomLog,
    // الماستر الرئيسي يحذف سجل الدخول والخروج لغرفته (تقارير المشرفين تبقى).
    header: Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _mini(
        'حذف سجل الدخول والخروج',
        Icons.history_toggle_off_rounded,
        _clearRoomPanelPresence,
        danger: true,
      ),
    ),
    empty: 'ماكو أحداث مسجلة بهالغرفة بعد',
    onRoomBan: _banFromRoomLog,
    onRoomUnban: _unbanFromRoomLog,
    roomBannedIds: _roomBans
        .map((e) => (e['deviceId'] ?? '').toString())
        .toSet(),
  );

  Widget _roomBansView() => _logList(
    _roomBans,
    empty: 'ماكو أحد محظور من غرفتك',
    onRoomUnban: _unbanFromRoomLog,
    roomBannedIds: _roomBans
        .map((e) => (e['deviceId'] ?? '').toString())
        .toSet(),
  );

  Widget _roomMembersView() {
    if (_roomMembers.isEmpty) return _empty('ماكو متصلين حالياً بغرفتك');
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [for (final member in _roomMembers) _roomMemberCard(member)],
    );
  }

  Widget _roomMemberCard(Map<String, dynamic> member) {
    final name = (member['name'] ?? 'عضو').toString();
    final deviceId = (member['deviceId'] ?? '').toString();
    final role = (member['rank'] as num?)?.toInt() ?? 0;
    final stopped = member['stopped'] == true;
    final protected = !canPanelModerateRoomMember(
      rank: role,
      deviceId: deviceId,
    );
    final tone = switch (role) {
      9 => const Color(0xFFFF7A00),
      8 || 7 => _kOrange,
      6 || 4 => _kRed,
      5 => _kPinkC,
      3 => _kGreen,
      2 => _kBlue,
      0 || 1 => _kMute,
      _ => _kPurple,
    };
    final joinedAt = (member['joinedAt'] as num?)?.toInt() ?? 0;
    final joined = joinedAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(joinedAt).toLocal()
        : null;
    final platform = (member['platform'] ?? '').toString();
    final country = (member['countryName'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPaper,
        borderRadius: BorderRadius.circular(14),
        boxShadow: _kCardShadow,
        border: Border.all(color: tone.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 10, color: tone),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: tone,
                  ),
                ),
              ),
              Text(
                (member['rankName'] ?? 'عضو').toString(),
                style: TextStyle(fontSize: 13, color: tone),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (country.isNotEmpty) country,
              if (platform.isNotEmpty) platform,
              if (joined != null)
                '${joined.hour.toString().padLeft(2, '0')}:${joined.minute.toString().padLeft(2, '0')}',
            ].join(' · '),
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          if (!protected) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                _mini(
                  'طرد',
                  Icons.logout_rounded,
                  () => _moderateRoomMember('kick', member),
                  danger: true,
                ),
                _mini(
                  'حظر الغرفة',
                  Icons.block_rounded,
                  () => _moderateRoomMember('ban', member),
                  danger: true,
                ),
                if (stopped)
                  _mini(
                    'رفع الإيقاف',
                    Icons.play_arrow_rounded,
                    () => _moderateRoomMember('unstop', member),
                  )
                else
                  _mini(
                    'إيقاف',
                    Icons.pause_rounded,
                    () => _moderateRoomMember('stop', member),
                    danger: true,
                  ),
              ],
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 7),
              child: Text(
                'حساب محمي أو غير قابل للإشراف من لوحة الغرفة',
                style: TextStyle(fontSize: 13, color: _kMute),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _moderateRoomMember(
    String action,
    Map<String, dynamic> member,
  ) async {
    final api = _api;
    final deviceId = (member['deviceId'] ?? '').toString();
    final name = (member['name'] ?? 'زائر').toString();
    final rank = (member['rank'] as num?)?.toInt() ?? 0;
    if (!_roomOwner ||
        api == null ||
        !canPanelModerateRoomMember(rank: rank, deviceId: deviceId)) {
      return;
    }
    final labels = {
      'kick': 'طرد',
      'ban': 'حظر من الغرفة',
      'stop': 'إيقاف',
      'unstop': 'رفع الإيقاف',
    };
    if (await _confirm(
          labels[action] ?? 'إجراء',
          'تنفيذ «${labels[action]}» على «$name» في غرفتك فقط؟',
          okLabel: 'تنفيذ',
        ) !=
        true) {
      return;
    }
    var reason = '';
    if (action == 'ban' || action == 'stop') {
      reason = (await _prompt('السبب (اختياري)', TextEditingController()) ?? '')
          .trim();
    }
    final result = action == 'ban'
        ? await api.post('/room-ban', {
            'deviceId': deviceId,
            'name': name,
            'reason': reason,
          })
        : await api.post('/room-moderate', {
            'action': action,
            'deviceId': deviceId,
            'reason': reason,
          });
    _after(
      result,
      action == 'ban' ? 'انحظر من غرفتك فقط' : 'تم تنفيذ ${labels[action]}',
    );
  }

  Widget _programLogView() {
    final query = _programLogQuery.trim();
    final filtered = filterProgramLogEntries(
      programLogSection(_programLog, administrative: _programLogAdmin), query,
    );

    return _logList(
      filtered,
      empty: query.isEmpty
          ? (_programLogAdmin ? 'لا توجد تقارير مشرفين مسجلة' : 'لا يوجد دخول أو خروج مسجل')
          : 'ما لقينا سجلات تطابق البحث',
      header: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: ChoiceChip(
                  label: const Text('دخول وخروج'),
                  selected: !_programLogAdmin,
                  onSelected: (_) => setState(() => _programLogAdmin = false),
                )),
                const SizedBox(width: 8),
                Expanded(child: ChoiceChip(
                  label: const Text('تقارير المشرفين'),
                  selected: _programLogAdmin,
                  onSelected: (_) => setState(() => _programLogAdmin = true),
                )),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (value) => setState(() => _programLogQuery = value),
              decoration: const InputDecoration(
                hintText: 'ابحث بالاسم أو IP أو ID',
                prefixIcon: Icon(Icons.search_rounded),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      onProgramActions: !_programLogAdmin && _isSupport && !_roomOwner &&
          ['serverBan', 'globalStops', 'moderation'].any(_canSupport)
          ? _programLogActions : null,
    );
  }

  Widget _logList(
    List<Map<String, dynamic>> entries, {
    required String empty,
    Widget? header,
    Future<void> Function(Map<String, dynamic>)? onProgramActions,
    Future<void> Function(Map<String, dynamic>)? onRoomBan,
    Future<void> Function(Map<String, dynamic>)? onRoomUnban,
    Set<String> roomBannedIds = const {},
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        ?header,
        if (entries.isEmpty)
          _empty(empty)
        else
          ...entries.map((entry) {
              final name = (entry['name'] ?? entry['text'] ?? 'حدث').toString();
              final room = (entry['roomName'] ?? '').toString();
              final type = (entry['type'] ?? '').toString();
              final date = DateTime.fromMillisecondsSinceEpoch(
                (entry['at'] as num?)?.toInt() ?? 0,
              ).toLocal();
              final time =
                  '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
              final device = (entry['deviceId'] ?? '').toString();
              final event = type == 'login'
                  ? 'دخول'
                  : type == 'logout'
                  ? 'خروج'
                  : type == 'server-ban'
                  ? 'حظر سيرفر'
                  : type == 'server-unban'
                  ? 'فك حظر'
                  : type == 'sales-room-set'
                  ? 'غرفة المبيعات'
                  : type == 'sales-room-clear'
                  ? 'إلغاء غرفة المبيعات'
                  : (entry['text'] ?? type).toString();
              final hasActions = onProgramActions != null && isSafeProgramBanTarget(entry);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: hasActions ? () => onProgramActions(entry) : null,
                child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kPaper,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: _kCardShadow,
                  border: Border.all(color: _kLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$event · $name',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    if (room.isNotEmpty)
                      Text(
                        room,
                        style: const TextStyle(fontSize: 13, color: _kMute),
                      ),
                    if ((entry['ip'] ?? '').toString().isNotEmpty)
                      Text(
                        'IP: ${entry['ip']}',
                        style: const TextStyle(fontSize: 12, color: _kMute),
                      ),
                    if (device.isNotEmpty)
                      Text(
                        'ID: $device',
                        style: const TextStyle(fontSize: 12, color: _kMute),
                      ),
                    if ((entry['reason'] ?? '').toString().isNotEmpty)
                      Text(
                        'السبب: ${entry['reason']}',
                        style: const TextStyle(fontSize: 13, color: _kMute),
                      ),
                    if ((entry['byName'] ?? '').toString().isNotEmpty)
                      Text(
                        'بواسطة: ${entry['byName']}',
                        style: const TextStyle(fontSize: 13, color: _kMute),
                      ),
                    Text(
                      time,
                      style: const TextStyle(fontSize: 13, color: _kMute),
                    ),
                    if (hasActions)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _mini('إجراءات المستخدم', Icons.more_horiz_rounded,
                          () => onProgramActions(entry)),
                      ),
                    if (onRoomBan != null &&
                        device.isNotEmpty &&
                        !roomBannedIds.contains(device) &&
                        ['join', 'leave', 'disconnect'].contains(type))
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _mini(
                          'حظر من هذه الغرفة',
                          Icons.block_rounded,
                          () => onRoomBan(entry),
                          danger: true,
                        ),
                      ),
                    if (onRoomUnban != null &&
                        device.isNotEmpty &&
                        roomBannedIds.contains(device))
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _mini(
                          'فك حظر الغرفة',
                          Icons.lock_open_rounded,
                          () => onRoomUnban(entry),
                        ),
                      ),
                  ],
                ),
                ),
              );
            }),
      ],
    );
  }

  Future<void> _clearRoomPanelPresence() async {
    final sure = await _confirm(
      'حذف سجل الدخول والخروج',
      'سيُحذف سجل الدخول والخروج من غرفتك. تقارير المشرفين تبقى. هذا الإجراء لا يمكن التراجع عنه.',
    );
    if (sure != true || _api == null) return;
    final result = await _api!.delete('/logs/clear', {'kind': 'presence'});
    if (result['error'] != null) {
      _toast(result['error'].toString());
      return;
    }
    await _refresh();
    final deleted = (result['deletedEntries'] as num?)?.toInt() ?? 0;
    _toast('انحذفت $deleted سجلات');
  }

  Widget _serverBansView() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        // وضع الحماية (بوابة البرنامج) فوك قائمة الحظر.
        if (_api != null) SupportLockdownCard(api: _api!),
        if (_api != null) SupportWebAccessCard(api: _api!),
        ..._serverBansRows(),
      ],
    );
  }

  List<Widget> _serverBansRows() {
    return _serverBans.isEmpty
          ? [_empty('ماكو أجهزة محظورة من السيرفر')]
          : _serverBans.map((ban) {
              final name = (ban['name'] ?? 'عضو').toString();
              final id = (ban['deviceId'] ?? '').toString();
              final date = DateTime.fromMillisecondsSinceEpoch(
                (ban['at'] as num?)?.toInt() ?? 0,
              ).toLocal();
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kPaper,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: _kCardShadow,
                  border: Border.all(color: _kRed.withValues(alpha: .35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    Text(
                      'ID: ${id.length > 12 ? id.substring(0, 12) : id}  ·  '
                      '${ban['kind'] == 'hardware' ? 'حظر عتاد قديم (تاريخي)' : 'حظر معرّف التثبيت والشبكة'}',
                      style: const TextStyle(fontSize: 13, color: _kMute),
                    ),
                    if ((ban['reason'] ?? '').toString().isNotEmpty)
                      Text(
                        'السبب: ${ban['reason']}',
                        style: const TextStyle(fontSize: 13, color: _kMute),
                      ),
                    Text(
                      '${date.year}/${date.month}/${date.day} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 13, color: _kMute),
                    ),
                    if (_isAppOwner) Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _mini(
                        'فك الحظر',
                        Icons.lock_open_rounded,
                        () => _unbanServer(id),
                      ),
                    ),
                  ],
                ),
              );
            }).toList();
  }

  Future<void> _banFromRoomLog(Map<String, dynamic> entry) async {
    final id = (entry['deviceId'] ?? '').toString();
    if (id.isEmpty || _api == null || !_roomOwner) return;
    final name = (entry['name'] ?? 'عضو').toString();
    if (await _confirm('حظر من هذه الغرفة', 'حظر «$name» من غرفتك فقط؟') !=
        true) {
      return;
    }
    final reason = await _prompt(
      'سبب الحظر (اختياري)',
      TextEditingController(),
    );
    final result = await _api!.post('/room-ban', {
      'deviceId': id,
      'name': name,
      'reason': (reason ?? '').trim(),
    });
    _after(result, 'انحظر من هذه الغرفة فقط');
  }

  Future<void> _unbanFromRoomLog(Map<String, dynamic> entry) async {
    final id = (entry['deviceId'] ?? '').toString();
    if (id.isEmpty || _api == null || !_roomOwner) return;
    final result = await _api!.post('/room-unban', {'deviceId': id});
    _after(result, 'انفك حظره من غرفتك');
  }

  Future<void> _programLogActions(Map<String, dynamic> entry) async {
    if (!_isSupport || _roomOwner || !isSafeProgramBanTarget(entry) || _api == null) return;
    final name = (entry['name'] ?? 'عضو').toString();
    final actions = <(String, String, IconData, bool)>[
      if (_canSupport('serverBan'))
        ('ban', 'حظر سيرفر', Icons.gpp_bad_rounded, entry['serverBanned'] != true),
      if (_canSupport('globalStops'))
        ('stop', 'إيقاف سيرفر', Icons.block_rounded, entry['globallyStopped'] != true),
      if (_canSupport('moderation'))
        ('kick', 'طرد من الموقع', Icons.exit_to_app_rounded, entry['online'] == true),
    ];
    if (actions.isEmpty) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in actions)
              ListTile(
                leading: Icon(action.$3),
                title: Text(action.$2),
                enabled: action.$4,
                subtitle: !action.$4 ? Text(action.$1 == 'kick' ? 'غير متصل حالياً' : 'مطبق مسبقاً') : null,
                onTap: action.$4 ? () => Navigator.pop(ctx, action.$1) : null,
              ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء'))],
      ),
    );
    if (selected == null || !mounted || _api == null) return;
    final action = actions.firstWhere((a) => a.$1 == selected);
    if (await _confirm(action.$2, 'تأكيد ${action.$2} لـ «$name»؟') != true || !mounted || _api == null) return;
    final result = await _api!.post('/program-log/moderate', {
      'action': selected,
      'deviceId': entry['deviceId'],
      'at': entry['at'],
      'type': entry['type'],
      'roomId': entry['roomId'],
      'name': entry['name'],
    });
    if (!mounted) return;
    _after(result, 'تم تنفيذ ${action.$2}');
  }

  Future<void> _unbanServer(String id) async {
    if (!_isAppOwner || id.isEmpty || _api == null) return;
    final result = await _api!.post('/server-unban', {'deviceId': id});
    _after(result, 'انفك حظره من السيرفر');
  }

  /* ── عناصر مساعدة ── */

  Widget _primaryBtn(String label, IconData icon, VoidCallback onTap) {
    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _kNavy1,
          foregroundColor: _kGoldText,
          elevation: 0,
          side: BorderSide(color: kLuxeGold.withValues(alpha: 0.7)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _mini(
    String label,
    IconData icon,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    final c = danger ? _kRed : _kInk;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: c),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: c,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(String t) => Container(
    padding: const EdgeInsets.all(30),
    alignment: Alignment.center,
    child: Text(t, style: const TextStyle(fontSize: 13.5, color: _kMute)),
  );

  /* ── العمليات ── */

  /// فتح غرفة بتاريخ بداية ونهاية يحددهما الدعم من التقويم.
  Future<void> _createRoom({int? preselectedPanelId}) async {
    final availableCountries = _countries
        .where((entry) => !isFeaturedRoomsCategory(entry))
        .toList();
    if (availableCountries.isEmpty) {
      _toast('ما وصلت قائمة الدول');
      return;
    }
    final availablePanels = assignablePanelAccounts(_accounts);
    if (availablePanels.isEmpty) {
      _toast('ماكو لوحة فعالة؛ راجع تبويب لوحات الروم أو سجّل لوحة جديدة');
      return;
    }
    final name = TextEditingController();
    final ownerName = TextEditingController();
    final capacityInput = TextEditingController(text: '12');
    final memberLimitInput = TextEditingController(text: '40');
    final adminLimitInput = TextEditingController(text: '30');
    final superLimitInput = TextEditingController(text: '20');
    final masterLimitInput = TextEditingController(text: '25');
    final formKey = GlobalKey<FormState>();
    Widget quotaField(
      TextEditingController controller,
      String label, {
      int minimum = 0,
    }) => TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      validator: (value) {
        final parsed = int.tryParse((value ?? '').trim());
        if (parsed == null || parsed < minimum || parsed > 500) {
          return minimum == 1 ? '1–500' : '0–500';
        }
        return null;
      },
    );
    void disposeInputs() {
      for (final controller in [
        name,
        ownerName,
        capacityInput,
        memberLimitInput,
        adminLimitInput,
        superLimitInput,
        masterLimitInput,
      ]) {
        controller.dispose();
      }
    }

    var country = availableCountries.first['code'].toString();
    var selectedPanelId =
        availablePanels.any(
          (account) => panelIdOf(account) == preselectedPanelId,
        )
        ? preselectedPanelId
        : panelIdOf(availablePanels.first);
    final today = DateTime.now();
    var startDate = DateTime(today.year, today.month, today.day);
    var endDate = DateTime(today.year, today.month, today.day + 30);
    var featured = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'فتح غرفة جديدة',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: name,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'اسم الغرفة',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.isEmpty) return 'اكتب اسم الغرفة';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<bool>(
                      initialValue: featured,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نوع الغرفة',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem<bool>(
                          value: false,
                          child: Text('غرفة عادية'),
                        ),
                        DropdownMenuItem<bool>(
                          value: true,
                          child: Text('غرفة مميزة'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setS(() => featured = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: selectedPanelId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'اختيار لوحة فعالة (يمكن تكرارها)',
                        border: OutlineInputBorder(),
                      ),
                      items: availablePanels.map((account) {
                        final id = panelIdOf(account)!;
                        final displayName = (account['displayName'] ?? '')
                            .toString()
                            .trim();
                        final user = (account['user'] ?? '').toString().trim();
                        final name = displayName.isNotEmpty
                            ? displayName
                            : user;
                        return DropdownMenuItem<int>(
                          value: id,
                          child: Text(
                            'لوحة $id${name.isNotEmpty ? ' · $name' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        );
                      }).toList(),
                      validator: (value) =>
                          availablePanels.any(
                            (account) => panelIdOf(account) == value,
                          )
                          ? null
                          : 'اختار لوحة فعالة',
                      onChanged: (value) {
                        if (value != null) setS(() => selectedPanelId = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: ownerName,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'اسم صاحب الغرفة',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.length < 2 || text.length > 24) {
                          return 'اكتب من حرفين إلى 24 حرفاً';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: capacityInput,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'سعة الغرفة (2 إلى 1000)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final parsed = int.tryParse((value ?? '').trim());
                        if (parsed == null || parsed < 2 || parsed > 1000) {
                          return 'السعة من 2 إلى 1000';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'حدود الحسابات داخل هذه الغرفة فقط',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: quotaField(memberLimitInput, 'حد الأعضاء'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: quotaField(adminLimitInput, 'حد الأدمن'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: quotaField(superLimitInput, 'حد السوبر أدمن'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: quotaField(
                            masterLimitInput,
                            'حد الماسترات الإضافية',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: country,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الدولة',
                        border: OutlineInputBorder(),
                      ),
                      items: availableCountries
                          .map(
                            (c) => DropdownMenuItem<String>(
                              value: c['code'].toString(),
                              child: Text(
                                '${c['flag'] ?? ''} ${c['name'] ?? ''}',
                                style: const TextStyle(fontSize: 13.5),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setS(() => country = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    _dateButton('تاريخ البداية', startDate, () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: startDate,
                        firstDate: DateTime(today.year, today.month, today.day),
                        lastDate: DateTime(today.year + 10),
                      );
                      if (picked != null) setS(() => startDate = picked);
                    }),
                    const SizedBox(height: 8),
                    _dateButton('تاريخ النهاية', endDate, () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: endDate.isBefore(startDate)
                            ? startDate
                            : endDate,
                        firstDate: startDate,
                        lastDate: DateTime(today.year + 10),
                      );
                      if (picked != null) setS(() => endDate = picked);
                    }),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState?.validate() != true) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('فتح'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) {
      // ننتظر حركة سدّ النافذة قبل ما نتخلص من الحقول.
      Future<void>.delayed(const Duration(milliseconds: 600), disposeInputs);
      return;
    }
    final api = _api;
    if (api == null) {
      Future<void>.delayed(const Duration(milliseconds: 600), disposeInputs);
      return;
    }
    final startsAt = roomStartEpochMillisForDate(startDate);
    final expiresAt = roomExclusiveEndEpochMillisForDate(endDate);
    final startsImmediately = isSameLocalCalendarDate(
      startDate,
      DateTime.now(),
    );
    setState(() => _busy = true);
    final r = await api.post('/room/create', {
      'country': country,
      'panelId': selectedPanelId,
      'name': name.text.trim(),
      'ownerName': ownerName.text.trim(),
      'featured': featured,
      'capacity': int.tryParse(capacityInput.text) ?? 12,
      'accountLimits': {
        'member': int.parse(memberLimitInput.text.trim()),
        'admin': int.parse(adminLimitInput.text.trim()),
        'super': int.parse(superLimitInput.text.trim()),
        'master': int.parse(masterLimitInput.text.trim()),
      },
      'startsAt': startsAt,
      'expiresAt': expiresAt,
      'startsImmediately': startsImmediately,
    });
    setState(() => _busy = false);
    disposeInputs();
    if (r['error'] != null) {
      _toast(r['error'].toString());
      return;
    }
    await _refresh();
    if (!mounted) return;
    await _showCreds(
      roomName: (r['name'] ?? '').toString(),
      panelId: (r['panelId'] as num?)?.toInt() ?? 0,
      capacity: (r['capacity'] as num?)?.toInt() ?? 12,
      startsAt: (r['startsAt'] as num?)?.toInt() ?? startsAt,
      expiresAt: (r['expiresAt'] as num?)?.toInt() ?? expiresAt,
      masterUser: (r['masterUser'] ?? 'master').toString(),
      masterPass: (r['masterPass'] ?? '').toString(),
    );
  }

  Future<void> _setRoomFeatured(
    Map<String, dynamic> room,
    bool featured,
  ) async {
    if (_roomOwner || _api == null) return;
    final roomId = (room['id'] ?? '').toString();
    if (roomId.isEmpty) return;
    final result = await _api!.post('/room/featured', {
      'roomId': roomId,
      'featured': featured,
    });
    _after(result, featured ? 'تم تعيين الغرفة كمميزة' : 'تم تعيينها عادية');
  }

  Future<void> _grantRoot(Map<String, dynamic> room) async {
    if (_roomOwner || _api == null) return;
    final roomId = (room['id'] ?? '').toString();
    final name = (room['name'] ?? '').toString();
    final user = TextEditingController();
    final rootPass = TextEditingController();
    var autoRootPass = true;
    final rootPermissions = _panelPermissionMap('root');
    final today = DateTime.now();
    var startDate = DateTime(today.year, today.month, today.day);
    var endDate = DateTime(today.year, today.month, today.day + 1);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            title: const Text('إضافة ROOT'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('الغرفة: $name · لوحة ${room['panelId'] ?? '—'}'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: user,
                    decoration: const InputDecoration(
                      labelText: 'اسم مستخدم ROOT',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _dateButton('بداية صلاحية ROOT', startDate, () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: startDate,
                      firstDate: DateTime(today.year, today.month, today.day),
                      lastDate: DateTime(today.year + 10),
                    );
                    if (picked != null) setS(() => startDate = picked);
                  }),
                  const SizedBox(height: 8),
                  _dateButton('نهاية صلاحية ROOT', endDate, () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: endDate.isBefore(startDate)
                          ? startDate
                          : endDate,
                      firstDate: startDate,
                      lastDate: DateTime(today.year + 10),
                    );
                    if (picked != null) setS(() => endDate = picked);
                  }),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _passwordModeChips(
                      autoRootPass,
                      (value) => setS(() => autoRootPass = value),
                    ),
                  ),
                  if (!autoRootPass) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: rootPass,
                      decoration: const InputDecoration(
                        labelText: 'رمز ROOT',
                        helperText: 'بدون فراغات',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'صلاحيات ROOT',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  ..._permissionEditor('root', rootPermissions, setS),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('إضافة'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (user.text.trim().length < 3) {
      _toast('اسم ROOT لازم يكون 3 أحرف على الأقل');
      return;
    }
    final wantedRootPass = rootPass.text.trim();
    if (!autoRootPass &&
        (wantedRootPass.isEmpty || wantedRootPass.contains(' '))) {
      _toast('رمز ROOT لازم بدون فراغات');
      return;
    }
    final startsAt = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    ).millisecondsSinceEpoch;
    final expiresAt = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
      23,
      59,
      59,
    ).millisecondsSinceEpoch;
    final result = await _api!.post('/root/grant', {
      'roomId': roomId,
      'panelId': room['panelId'],
      'user': user.text.trim(),
      'startsAt': startsAt,
      'expiresAt': expiresAt,
      'permissions': rootPermissions,
      if (!autoRootPass) 'pass': wantedRootPass,
    });
    if (result['error'] != null) {
      _toast(result['error'].toString());
      await _refresh();
      return;
    }
    await _refresh();
    if (!mounted) return;
    await _showRootCreds(
      roomName: name,
      user: (result['user'] ?? '').toString(),
      pass: (result['pass'] ?? '').toString(),
      panelId: (result['panelId'] as num?)?.toInt() ?? 0,
      startsAt: (result['startsAt'] as num?)?.toInt() ?? startsAt,
      expiresAt: (result['expiresAt'] as num?)?.toInt() ?? expiresAt,
    );
  }

  Widget _dateButton(String label, DateTime date, VoidCallback onTap) =>
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.calendar_month_rounded, size: 18),
          label: Text('$label: ${_dateText(date.millisecondsSinceEpoch)}'),
        ),
      );

  String _dateText(int milliseconds) {
    if (milliseconds <= 0) return 'غير محدد';
    final date = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  String _roomEndDateText(int exclusiveEndMilliseconds) =>
      _dateText(roomInclusiveEndLabelEpochMillis(exclusiveEndMilliseconds));

  Future<void> _showRootCreds({
    required String roomName,
    required String user,
    required String pass,
    required int panelId,
    required int startsAt,
    required int expiresAt,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPaper,
          title: const Text('تم منح ROOT'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الغرفة: $roomName'),
              Text('رقم لوحة صاحب الغرفة: $panelId'),
              Text(
                'البداية: ${_dateText(startsAt)} · النهاية: ${_dateText(expiresAt)}',
              ),
              const SizedBox(height: 10),
              _credRow('اسم ROOT', user),
              const SizedBox(height: 8),
              _credRow('رمز ROOT', pass),
              const SizedBox(height: 8),
              const Text(
                'هذه البيانات تظهر الآن فقط؛ يمكن لصاحب الغرفة تغيير الاسم والرمز من لوحته.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => _copy('ROOT', '$user / $pass'),
              child: const Text('نسخ البيانات'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }

  /// رقم اللوحة يربط حساباً سجّله صاحبه مسبقاً، ورمز master منفصل.
  Future<void> _showCreds({
    required String roomName,
    required int panelId,
    required int capacity,
    required int startsAt,
    required int expiresAt,
    required String masterUser,
    required String masterPass,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPaper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: _kGreen, size: 22),
              SizedBox(width: 8),
              Text(
                'انفتحت الغرفة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('لوحة رقم $panelId · السعة $capacity'),
                Text(
                  'الصلاحية: ${_dateText(startsAt)} — ${_roomEndDateText(expiresAt)}',
                ),
                const SizedBox(height: 4),
                Text(
                  roomName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'حساب لوحة الغرفة',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                _credRow('رقم اللوحة', '$panelId'),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                const Text(
                  'حساب دخول الغرفة',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                _credRow('اسم الحساب', masterUser),
                const SizedBox(height: 8),
                _credRow('رمز الحساب', masterPass),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => _copy(
                'البيانات',
                'رقم اللوحة: $panelId\nحساب الغرفة: $masterUser / $masterPass',
              ),
              child: const Text('انسخ الكل'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _credRow(String label, String value, {bool quietCopy = false}) {
    return GestureDetector(
      onTap: () => quietCopy ? _copyQuietly(label, value) : _copy(label, value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _kSoft2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kLine),
        ),
        child: Row(
          children: [
            Text(
              '$label: ',
              style: const TextStyle(fontSize: 13, color: _kMute),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: _kInk,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const Icon(Icons.copy_rounded, size: 16, color: _kMute),
          ],
        ),
      ),
    );
  }

  /// تجديد غرفة منتهية أو تمديد مدتها — الغرفة المنتهية تبقى محفوظة ومقفولة
  /// لحد ما تتجدد من هنا أو تنحذف بيد الدعم.
  Future<void> _renewRoom(Map<String, dynamic> r) async {
    final days = await showDialog<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: SimpleDialog(
          backgroundColor: _kPaper,
          title: Text(
            'تجديد «${(r['name'] ?? '').toString()}»',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          children: [
            for (final (label, value) in const [
              ('شهر', 30),
              ('3 أشهر', 90),
              ('6 أشهر', 180),
              ('سنة', 365),
            ])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, value),
                child: Text(label, style: const TextStyle(fontSize: 15)),
              ),
          ],
        ),
      ),
    );
    if (days == null || _api == null) return;
    final res = await _api!.post('/room/renew', {
      'roomId': r['id'].toString(),
      'days': days,
    });
    _after(res, 'تم تجديد الغرفة');
  }

  /* ═══ تعديل الغرفة كاملة (لوحة الدعم) ═══
   * المستخدم: «ضيفلي خيار التعديل على الغرفة من لوحة الدعم الفني اكدر ازيد
   * عدد الاعضاء او ازيد الماسترية او السوبر ادمن او الادمن او ممبر وصلاحية».
   * نافذة وحدة: الاسم، النوع، السعة، حدود الحسابات (مع المستعمل حالياً)،
   * وتاريخ البداية والنهاية. ينحفظ بطلب واحد على /room/update. */
  Future<void> _editRoom(Map<String, dynamic> r) async {
    final api = _api;
    if (api == null) return;
    final limits = Map<String, dynamic>.from(
      (r['accountLimits'] as Map?) ?? const <String, dynamic>{},
    );
    final counts = Map<String, dynamic>.from(
      (r['accountCounts'] as Map?) ?? const <String, dynamic>{},
    );
    int limitOf(String key, int fallback) =>
        (limits[key] as num?)?.toInt() ?? fallback;
    int countOf(String key) => (counts[key] as num?)?.toInt() ?? 0;
    final name = TextEditingController(text: (r['name'] ?? '').toString());
    final capacityInput = TextEditingController(
      text: '${(r['capacity'] as num?)?.toInt() ?? 12}',
    );
    final memberInput = TextEditingController(text: '${limitOf('member', 40)}');
    final adminInput = TextEditingController(text: '${limitOf('admin', 30)}');
    final superInput = TextEditingController(text: '${limitOf('super', 20)}');
    final masterInput = TextEditingController(text: '${limitOf('master', 25)}');
    // 6.59.81: رقم اللوحة — تغييره ينقل الغرفة للوحة ثانية.
    final originalPanelId = (r['panelId'] as num?)?.toInt();
    final panelInput = TextEditingController(
      text: originalPanelId == null ? '' : '$originalPanelId',
    );
    final controllers = [
      name,
      panelInput,
      capacityInput,
      memberInput,
      adminInput,
      superInput,
      masterInput,
    ];
    final formKey = GlobalKey<FormState>();
    var featured = r['featured'] == true;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final startsAtMs = (r['startsAt'] as num?)?.toInt() ?? 0;
    final expiresAtMs = (r['expiresAt'] as num?)?.toInt() ?? 0;
    final originalStart = startsAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(startsAtMs)
        : todayDate;
    var startDate = DateTime(
      originalStart.year,
      originalStart.month,
      originalStart.day,
    );
    var endDate = expiresAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(
            roomInclusiveEndLabelEpochMillis(expiresAtMs),
          )
        : DateTime(today.year, today.month, today.day + 30);
    endDate = DateTime(endDate.year, endDate.month, endDate.day);
    var datesTouched = false;

    Widget numberField(
      TextEditingController controller,
      String label, {
      int min = 0,
      int max = 500,
      String? used,
    }) => TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: label,
        helperText: used,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      validator: (value) {
        final parsed = int.tryParse((value ?? '').trim());
        if (parsed == null || parsed < min || parsed > max) {
          return '$min–$max';
        }
        return null;
      },
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: kLuxeGold.withValues(alpha: 0.45)),
            ),
            title: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: kLuxeGoldGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: _kNavy1,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'تعديل الغرفة',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: name,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'اسم الغرفة',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.length < 2) return 'اكتب اسم الغرفة';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<bool>(
                      initialValue: featured,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نوع الغرفة',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem<bool>(
                          value: false,
                          child: Text('غرفة عادية'),
                        ),
                        DropdownMenuItem<bool>(
                          value: true,
                          child: Text('غرفة مميزة'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setS(() => featured = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: panelInput,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      decoration: InputDecoration(
                        labelText: 'رقم اللوحة',
                        helperText: originalPanelId == null
                            ? 'اكتب رقم اللوحة اللي تريد تربط الغرفة بيها'
                            : 'الحالية: $originalPanelId — غيّر الرقم حتى تنقل الغرفة لِلوحة ثانية',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.isEmpty) return null;
                        final parsed = int.tryParse(text);
                        if (parsed == null || parsed < 1) return 'رقم غير صالح';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    numberField(
                      capacityInput,
                      'سعة الغرفة (عدد الأعضاء)',
                      min: 2,
                      max: 1000,
                      used: 'من 2 إلى 1000',
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'حدود الحسابات داخل هذه الغرفة',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: numberField(
                            masterInput,
                            'ماستر إضافي',
                            used: 'مستعمل: ${countOf('masterQuotaUsed')}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: numberField(
                            superInput,
                            'سوبر أدمن',
                            used: 'مستعمل: ${countOf('super')}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: numberField(
                            adminInput,
                            'أدمن',
                            used: 'مستعمل: ${countOf('admin')}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: numberField(
                            memberInput,
                            'ممبر',
                            used: 'مستعمل: ${countOf('member')}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'صلاحية الغرفة',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _dateButton('تاريخ البداية', startDate, () async {
                      final first = startDate.isBefore(todayDate)
                          ? startDate
                          : todayDate;
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: startDate,
                        firstDate: first,
                        lastDate: DateTime(today.year + 10),
                      );
                      if (picked != null) {
                        setS(() {
                          startDate = picked;
                          datesTouched = true;
                          if (endDate.isBefore(startDate)) endDate = startDate;
                        });
                      }
                    }),
                    const SizedBox(height: 8),
                    _dateButton('تاريخ النهاية', endDate, () async {
                      final first = startDate.isAfter(todayDate)
                          ? startDate
                          : todayDate;
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: endDate.isBefore(first) ? first : endDate,
                        firstDate: first,
                        lastDate: DateTime(today.year + 10),
                      );
                      if (picked != null) {
                        setS(() {
                          endDate = picked;
                          datesTouched = true;
                        });
                      }
                    }),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (label, days) in const [
                          ('+ شهر', 30),
                          ('+ 3 أشهر', 90),
                          ('+ 6 أشهر', 180),
                          ('+ سنة', 365),
                        ])
                          ActionChip(
                            label: Text(
                              label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onPressed: () => setS(() {
                              final base = endDate.isBefore(todayDate)
                                  ? todayDate
                                  : endDate;
                              endDate = DateTime(
                                base.year,
                                base.month,
                                base.day + days,
                              );
                              datesTouched = true;
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState?.validate() != true) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('حفظ التعديل'),
              ),
            ],
          ),
        ),
      ),
    );
    /* الحقول تبقى مرسومة لحد ما تخلص حركة سدّ النافذة، فما نتخلص من
     * الـ controllers إلا بعدها (قبل جان يطلع «TextEditingController was
     * used after being disposed» لمن تحفظ). */
    void disposeLater() {
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        for (final c in controllers) {
          c.dispose();
        }
      });
    }

    if (ok != true || !mounted) {
      disposeLater();
      return;
    }
    final body = <String, dynamic>{
      'roomId': r['id'].toString(),
      'name': name.text.trim(),
      'featured': featured,
      'capacity': int.parse(capacityInput.text.trim()),
      'accountLimits': {
        'member': int.parse(memberInput.text.trim()),
        'admin': int.parse(adminInput.text.trim()),
        'super': int.parse(superInput.text.trim()),
        'master': int.parse(masterInput.text.trim()),
      },
      if (datesTouched) ...{
        'startsAt': roomStartEpochMillisForDate(startDate),
        'expiresAt': roomExclusiveEndEpochMillisForDate(endDate),
        'startsImmediately': !startDate.isAfter(todayDate),
      },
      if (panelInput.text.trim().isNotEmpty &&
          int.tryParse(panelInput.text.trim()) != originalPanelId)
        'panelId': int.parse(panelInput.text.trim()),
    };
    disposeLater();
    setState(() => _busy = true);
    final res = await api.post('/room/update', body);
    if (!mounted) return;
    setState(() => _busy = false);
    if (res['error'] == null && res['unchanged'] == true) {
      _toast('ما غيّرت شي');
      return;
    }
    _after(res, 'انحفظ تعديل الغرفة');
  }

  Future<void> _renameRoom(Map<String, dynamic> r) async {
    final c = TextEditingController(text: (r['name'] ?? '').toString());
    final v = await _prompt('اسم الغرفة', c);
    if (v == null || v.trim().length < 2) return;
    final res = await _api!.post('/room/rename', {
      'roomId': r['id'].toString(),
      'name': v.trim(),
    });
    _after(res, 'تم تعديل الاسم');
  }

  Future<void> _moveRoom(Map<String, dynamic> r) async {
    if (_countries.isEmpty) {
      _toast('ما وصلت قائمة الدول');
      return;
    }
    var country = r['country'].toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'نقل الغرفة',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            content: DropdownButtonFormField<String>(
              initialValue: country,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الدولة الجديدة',
                border: OutlineInputBorder(),
              ),
              items: _countries
                  .map(
                    (c) => DropdownMenuItem<String>(
                      value: c['code'].toString(),
                      child: Text(
                        '${c['flag'] ?? ''} ${c['name'] ?? ''}',
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setS(() => country = v);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('انقل'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await _api!.post('/room/move', {
      'roomId': r['id'].toString(),
      'country': country,
    });
    _after(res, 'انتقلت الغرفة');
  }

  Future<void> _deleteRoom(Map<String, dynamic> r) async {
    final sure = await _confirm(
      'حذف الغرفة',
      'تريد تحذف «${r['name']}»؟ ما ترجع.',
    );
    if (sure != true) return;
    final res = await _api!.post('/room/delete', {
      'roomId': r['id'].toString(),
    });
    _after(res, 'انحذفت الغرفة');
  }

  Future<void> _createAccount() async {
    final user = TextEditingController();
    final pass = TextEditingController();
    var rank = 'admin';
    var permissions = _panelPermissionMap(rank);
    var deviceLockEnabled = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'إضافة حساب',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: user,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      labelText: 'اسم المستخدم',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pass,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      labelText: 'الرمز (٤ خانات على الأقل)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: deviceLockEnabled,
                    onChanged: (v) => setS(() => deviceLockEnabled = v),
                    title: const Text(
                      'قفل الحساب على أول جهاز',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: rank,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الرتبة',
                      border: OutlineInputBorder(),
                    ),
                    items: kRoomGrantable
                        .map(
                          (r) => DropdownMenuItem<String>(
                            value: r,
                            child: Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: rankToneFor(r),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  rankLabelFor(r),
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setS(() {
                          rank = v;
                          permissions = _panelPermissionMap(rank, permissions);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('الصلاحيات داخل الغرفة'),
                    children: _permissionEditor(rank, permissions, setS),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('أضف'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await _api!.post('/account/create', {
      'user': user.text.trim(),
      'pass': pass.text,
      'rank': rank,
      'displayName': user.text.trim(),
      'roomId': _rooms.isEmpty ? '' : (_rooms.first['id'] ?? '').toString(),
      'deviceLockEnabled': deviceLockEnabled,
      'permissions': permissions,
    });
    _after(res, 'انضاف الحساب');
  }

  Future<void> _changeRank(Map<String, dynamic> a) async {
    var rank = (a['rank'] ?? 'admin').toString();
    var permissions = _panelPermissionMap(rank, a['permissions']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'رتبة ${a['user']}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: rank,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الرتبة',
                      border: OutlineInputBorder(),
                    ),
                    items: kRoomGrantable
                        .map(
                          (r) => DropdownMenuItem<String>(
                            value: r,
                            child: Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: rankToneFor(r),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  rankLabelFor(r),
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setS(() {
                          rank = v;
                          permissions = _panelPermissionMap(rank, permissions);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('صلاحيات الغرفة'),
                    children: _permissionEditor(rank, permissions, setS),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('احفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await _api!.post('/account/rank', {
      'accountId': (a['accountId'] ?? '').toString(),
      'user': a['user'].toString(),
      'roomId': (a['roomId'] ?? '').toString(),
      'rank': rank,
      'permissions': permissions,
    });
    _after(res, 'تغيّرت الرتبة والصلاحيات');
  }

  List<Widget> _permissionEditor(
    String rank,
    Map<String, bool> permissions,
    StateSetter setS,
  ) => [
    for (final (key, label) in _roomPermissionOptions)
      CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: const TextStyle(fontSize: 13)),
        value: permissions[key] == true,
        onChanged: _rankAllowsPanelPermission(rank, key)
            ? (value) => setS(() => permissions[key] = value == true)
            : null,
      ),
  ];

  Future<void> _editPermissions(Map<String, dynamic> a) async {
    final rank = (a['rank'] ?? 'member').toString();
    final permissions = _panelPermissionMap(rank, a['permissions']);
    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            title: Text('صلاحيات ${a['user']}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _permissionEditor(rank, permissions, setS),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (updated != true) return;
    final result = await _api!.post('/account/rank', {
      'accountId': (a['accountId'] ?? '').toString(),
      'user': a['user'].toString(),
      'roomId': (a['roomId'] ?? '').toString(),
      'rank': rank,
      'permissions': permissions,
    });
    _after(result, 'تم تحديث الصلاحيات');
  }

  Future<void> _renameAccount(Map<String, dynamic> a) async {
    final c = TextEditingController(text: (a['user'] ?? '').toString());
    final v = await _prompt('اسم المستخدم', c);
    if (v == null || v.trim().length < 3) return;
    final res = await _api!.post('/account/rename', {
      'accountId': (a['accountId'] ?? '').toString(),
      'user': a['user'].toString(),
      'roomId': (a['roomId'] ?? '').toString(),
      'newUser': v.trim(),
    });
    _after(res, 'تغيّر الاسم');
  }

  /// اختيار طريقة الرمز: تلقائي أو مكتوب.
  /// يرجّع null عند الإلغاء، '' للتلقائي، وإلا الرمز المكتوب.
  Future<String?> _askPassword(String title, {int minLength = 8}) async {
    final controller = TextEditingController();
    var auto = true;
    var error = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            title: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _passwordModeChips(auto, (value) => setS(() => auto = value)),
                if (!auto) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'الرمز',
                      helperText: '$minLength أحرف على الأقل بدون فراغات',
                      errorText: error.isEmpty ? null : error,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (auto) {
                    Navigator.pop(ctx, '');
                    return;
                  }
                  final value = controller.text.trim();
                  if (value.length < minLength || value.contains(' ')) {
                    setS(
                      () => error = 'الرمز لازم $minLength أحرف على الأقل بدون فراغات',
                    );
                    return;
                  }
                  Navigator.pop(ctx, value);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    return result;
  }

  Widget _passwordModeChips(bool auto, ValueChanged<bool> onChanged) => Wrap(
    spacing: 8,
    children: [
      ChoiceChip(
        label: const Text('رمز تلقائي'),
        selected: auto,
        onSelected: (_) => onChanged(true),
      ),
      ChoiceChip(
        label: const Text('أكتب الرمز أني'),
        selected: !auto,
        onSelected: (_) => onChanged(false),
      ),
    ],
  );

  Future<void> _showAccountCredentials({
    required String title,
    required String user,
    required String pass,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPaper,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _credRow('اسم الدخول', user, quietCopy: true),
              const SizedBox(height: 8),
              _credRow('الرمز', pass, quietCopy: true),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: '$user / $pass')),
              child: const Text('نسخ البيانات'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic> _accountRef(Map<String, dynamic> a) => {
    'accountId': (a['accountId'] ?? '').toString(),
    'user': (a['user'] ?? '').toString(),
    'roomId': (a['roomId'] ?? '').toString(),
  };

  Future<void> _changePass(Map<String, dynamic> a) async {
    final api = _api;
    if (api == null) return;
    final user = (a['user'] ?? '').toString();
    final chosen = await _askPassword('رمز جديد لـ«$user»', minLength: a['rank'] == 'root' ? 1 : 8);
    if (chosen == null) return;
    final res = await api.post('/account/pass', {
      ..._accountRef(a),
      if (chosen.isEmpty) 'auto': true else 'pass': chosen,
    });
    if (!mounted) return;
    final error = _registeredApiError(res);
    if (error.isNotEmpty) {
      _toast(error);
      return;
    }
    await _refresh();
    if (!mounted) return;
    final pass = (res['pass'] ?? chosen).toString();
    if (pass.isEmpty) {
      _toast('تغيّر الرمز');
      return;
    }
    await _showAccountCredentials(title: 'تم تغيير الرمز', user: user, pass: pass);
  }

  /// نسخ الرمز الحالي لحساب (لوحة / ROOT / ماستر) — للدعم الفني.
  Future<void> _copyAccountPass(
    Map<String, dynamic> a, {
    Future<void> Function()? onMissing,
  }) async {
    final api = _api;
    if (api == null) return;
    final res = await api.post('/account/pass/view', _accountRef(a));
    if (!mounted) return;
    final error = _registeredApiError(res);
    // رمز ماستر قديم ما محفوظ (انضاف قبل التحديث وصاحبه ما دخل بعده):
    // نعرض تغييره ونسخ الجديد بدل رسالة خطأ بس.
    if (error.isNotEmpty && res['error'] == 'no_pass_view' && onMissing != null) {
      _toast('رمز هذا الماستر ما محفوظ بعد — يتحفظ أول ما يدخل بيه، أو غيّره هسه');
      await onMissing();
      return;
    }
    if (error.isNotEmpty) {
      _toast(error);
      return;
    }
    final pass = (res['pass'] ?? '').toString();
    if (pass.isEmpty) {
      _toast('ماكو رمز محفوظ لهذا الحساب');
      return;
    }
    _copyQuietly('رمز «${a['user']}»', pass);
  }

  /* ── الروتات — كل روتات البرنامج، كل واحد بلوحته وغرفته ── */
  Widget _rootsView() {
    final visible = _roots
        .where(
          (root) => _matchesQuery(<Object?>[
            root['user'],
            root['roomName'],
            root['roomId'],
            root['panelId'],
          ]),
        )
        .toList(growable: false);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        if (_roots.isEmpty)
          _empty('ماكو روتات بعد')
        else if (visible.isEmpty)
          _empty('ماكو نتيجة لهذا البحث')
        else
          ...visible.map(_rootCard),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _rootCard(Map<String, dynamic> root) {
    final user = (root['user'] ?? '').toString();
    final roomName = (root['roomName'] ?? '').toString();
    final roomId = (root['roomId'] ?? '').toString();
    final panelId = (root['panelId'] as num?)?.toInt() ?? 0;
    final active = root['active'] == true;
    final permissionsValue = root['permissions'];
    final permissions = permissionsValue is Map
        ? permissionsValue
        : const <String, dynamic>{};
    final enabledCount = permissions.values.where((v) => v == true).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPaper,
        borderRadius: BorderRadius.circular(14),
        boxShadow: _kCardShadow,
        border: Border.all(
          color: active ? _kOrange.withValues(alpha: 0.45) : _kLine,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                size: 20,
                color: _kOrange,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  user,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: _kInk,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _kSoft2,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  panelId > 0 ? 'لوحة $panelId' : 'بدون لوحة',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _kInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'الغرفة: ${roomName.isEmpty ? '—' : roomName} · $roomId',
            style: const TextStyle(fontSize: 13, color: _kMute),
          ),
          // «والتاريخ شنو» — بداية ونهاية كل ROOT وكم باقي بوضوح.
          Text(
            'من ${_dateText((root['startsAt'] as num?)?.toInt() ?? 0)} '
            'إلى ${_dateText((root['expiresAt'] as num?)?.toInt() ?? 0)}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          Text(
            _rootRemainingText(
              (root['startsAt'] as num?)?.toInt() ?? 0,
              (root['expiresAt'] as num?)?.toInt() ?? 0,
            ),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _rootDaysLeft((root['expiresAt'] as num?)?.toInt() ?? 0) <= 3
                  ? _kRed
                  : _kMute,
            ),
          ),
          if (((root['createdAt'] as num?)?.toInt() ?? 0) > 0)
            Text(
              'انضاف ${_dateText((root['createdAt'] as num?)?.toInt() ?? 0)}'
              '${(root['createdBy'] ?? '').toString().isEmpty ? '' : ' · بواسطة ${root['createdBy']}'}',
              style: const TextStyle(fontSize: 12, color: _kMute),
            ),
          Text(
            '${active ? 'فعال' : 'غير فعال / خارج الصلاحية'} · الصلاحيات المفعّلة: $enabledCount من ${permissions.length}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: active ? _kGreen : _kMute,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _mini(
                'تجديد الأيام',
                Icons.event_repeat_rounded,
                () => _renewRoot(root),
              ),
              _mini('نسخ الرمز', Icons.copy_rounded, () => _copyAccountPass(root)),
              _mini('تغيير الرمز', Icons.key_rounded, () => _changePass(root)),
              _mini(
                'الصلاحيات',
                Icons.tune_rounded,
                () => _editRootPermissions(root),
              ),
              _mini(
                'حذف',
                Icons.delete_outline_rounded,
                () => _deleteAccount(root),
                danger: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// الأيام الباقية لنهاية ROOT (سالب = منتهي من كم يوم).
  int _rootDaysLeft(int expiresAt) {
    if (expiresAt <= 0) return 0;
    final left = expiresAt - DateTime.now().millisecondsSinceEpoch;
    return (left / Duration.millisecondsPerDay).ceil();
  }

  String _rootRemainingText(int startsAt, int expiresAt) {
    if (expiresAt <= 0) return 'بلا تاريخ نهاية';
    final now = DateTime.now().millisecondsSinceEpoch;
    if (startsAt > now) {
      final wait = ((startsAt - now) / Duration.millisecondsPerDay).ceil();
      return 'يبدي بعد $wait يوم';
    }
    final left = _rootDaysLeft(expiresAt);
    if (left > 0) return 'باقي $left يوم';
    final ago = -left;
    return ago == 0 ? 'منتهي اليوم' : 'منتهي من $ago يوم';
  }

  /* ═══ تجديد ROOT (v6.58.90) ═══
   * المستخدم: «ضيف زر تعديل على الروتات اكدر اجدد الايام». أيام جاهزة
   * (تنضاف على النهاية الحالية — أو من اليوم إذا خالص) أو تواريخ بالضبط. */
  Future<void> _renewRoot(Map<String, dynamic> root) async {
    final api = _api;
    if (api == null) return;
    final user = (root['user'] ?? '').toString();
    final currentStart = (root['startsAt'] as num?)?.toInt() ?? 0;
    final currentEnd = (root['expiresAt'] as num?)?.toInt() ?? 0;
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);
    var days = 30;
    var custom = false;
    var startDate = currentStart > 0
        ? DateTime.fromMillisecondsSinceEpoch(currentStart)
        : todayStart;
    startDate = DateTime(startDate.year, startDate.month, startDate.day);
    final endBase = currentEnd > today.millisecondsSinceEpoch
        ? DateTime.fromMillisecondsSinceEpoch(currentEnd)
        : today;
    var endDate = DateTime(endBase.year, endBase.month, endBase.day + 30);
    int previewEnd() {
      if (custom) {
        return DateTime(
          endDate.year,
          endDate.month,
          endDate.day,
          23,
          59,
          59,
        ).millisecondsSinceEpoch;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      final base = currentEnd > now ? currentEnd : now;
      return base + days * Duration.millisecondsPerDay;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            title: Text('تجديد ROOT «$user»'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الحالي: من ${_dateText(currentStart)} إلى ${_dateText(currentEnd)}',
                    style: const TextStyle(fontSize: 13, color: _kMute),
                  ),
                  Text(
                    _rootRemainingText(currentStart, currentEnd),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in const <(int, String)>[
                        (7, '+٧ أيام'),
                        (30, '+٣٠ يوم'),
                        (90, '+٩٠ يوم'),
                        (365, '+سنة'),
                      ])
                        ChoiceChip(
                          label: Text(option.$2),
                          selected: !custom && days == option.$1,
                          onSelected: (_) => setS(() {
                            custom = false;
                            days = option.$1;
                          }),
                        ),
                      ChoiceChip(
                        label: const Text('تحديد التاريخ'),
                        selected: custom,
                        onSelected: (_) => setS(() => custom = true),
                      ),
                    ],
                  ),
                  if (custom) ...[
                    const SizedBox(height: 12),
                    _dateButton('البداية', startDate, () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: startDate,
                        firstDate: DateTime(today.year - 5),
                        lastDate: DateTime(today.year + 10),
                      );
                      if (picked != null) {
                        setS(() {
                          startDate = picked;
                          if (!endDate.isAfter(startDate)) {
                            endDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day + 1,
                            );
                          }
                        });
                      }
                    }),
                    const SizedBox(height: 8),
                    _dateButton('النهاية', endDate, () async {
                      final first = startDate.isAfter(todayStart)
                          ? startDate
                          : todayStart;
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: endDate.isBefore(first) ? first : endDate,
                        firstDate: first,
                        lastDate: DateTime(today.year + 10),
                      );
                      if (picked != null) setS(() => endDate = picked);
                    }),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'الانتهاء الجديد: ${_dateText(previewEnd())}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: _kGreen,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('تجديد'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final body = <String, dynamic>{
      ..._accountRef(root),
      if (custom) ...{
        'startsAt': DateTime(
          startDate.year,
          startDate.month,
          startDate.day,
        ).millisecondsSinceEpoch,
        'expiresAt': previewEnd(),
      } else
        'addDays': days,
    };
    final result = await api.post('/account/validity', body);
    if (!mounted) return;
    final error = _registeredApiError(result);
    if (error.isNotEmpty) {
      _toast(
        result['error'] == 'unknown_route'
            ? 'حدّث السيرفر حتى يشتغل التجديد'
            : error,
      );
      return;
    }
    final renewed = result['root'];
    final until = renewed is Map
        ? (renewed['expiresAt'] as num?)?.toInt() ?? previewEnd()
        : previewEnd();
    _toast('تجدد ROOT «$user» لحد ${_dateText(until)}');
    await _refresh();
  }

  Future<void> _editRootPermissions(Map<String, dynamic> root) async {
    final api = _api;
    if (api == null) return;
    final permissions = _panelPermissionMap('root', root['permissions']);
    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: roohUiDirection,
          child: AlertDialog(
            backgroundColor: _kPaper,
            title: Text('صلاحيات ROOT «${root['user']}»'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _permissionEditor('root', permissions, setS),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (updated != true) return;
    final result = await api.post('/account/permissions', {
      ..._accountRef(root),
      'permissions': permissions,
    });
    if (!mounted) return;
    final error = _registeredApiError(result);
    if (error.isNotEmpty) {
      _toast(error);
      return;
    }
    _toast('تم تحديث صلاحيات ROOT');
    await _refresh();
  }

  Future<void> _deleteAccount(Map<String, dynamic> a) async {
    final sure = await _confirm('حذف الحساب', 'تريد تحذف «${a['user']}»؟');
    if (sure != true) return;
    final res = await _api!.post('/account/delete', {
      'accountId': (a['accountId'] ?? '').toString(),
      'user': a['user'].toString(),
      'roomId': (a['roomId'] ?? '').toString(),
    });
    _after(res, 'انحذف الحساب');
  }

  void _after(Map<String, dynamic> res, String okMsg) {
    if (res['error'] != null) {
      _toast(res['error'].toString());
      return;
    }
    _toast(okMsg);
    _refresh();
  }

  Future<String?> _prompt(
    String label,
    TextEditingController c, {
    bool obscure = false,
  }) async {
    return showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPaper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          content: TextField(
            controller: c,
            obscureText: obscure,
            autofocus: true,
            style: const TextStyle(fontSize: 15),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('احفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _confirm(
    String title,
    String body, {
    String okLabel = 'احذف',
    bool danger = true,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _kPaper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          content: Text(body, style: const TextStyle(fontSize: 13.5)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: danger
                  ? ElevatedButton.styleFrom(backgroundColor: _kRed)
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(okLabel),
            ),
          ],
        ),
      ),
    );
  }
}


/* ═══ حجم شارة الاسم المسجل ═══
 * «اذا اضيف ايقونة للاسم المميز اني اتحكم بالحجم: اختار الايقونة واشوفها شون
 * تطلع يم الاسم نفس النموذج، واكدر اكبرها واصغرها عبر شريط، وتظهر بقائمة
 * الاعضاء نفس الحجم اللي اخترته، ومن ادوس افتراضي يرجع للأصلية». */
const double kBadgeScaleMin = 0.5;
const double kBadgeScaleMax = 2.0;

class RegisteredBadgeSizeEditor extends StatelessWidget {
  const RegisteredBadgeSizeEditor({
    super.key,
    required this.name,
    required this.profileType,
    required this.scale,
    required this.onScale,
    required this.onDefault,
    this.badgeBase64,
    this.badgeUrl = '',
  });

  final String name;
  final String profileType;
  final double scale;
  final ValueChanged<double> onScale;
  final VoidCallback onDefault;
  final String? badgeBase64;
  final String badgeUrl;

  @override
  Widget build(BuildContext context) {
    final asset = registeredProfileBadgeAsset(profileType);
    final royal = hasRoyalCard(profileType);
    ImageProvider? image;
    if (badgeBase64 != null) {
      try {
        image = MemoryImage(base64Decode(badgeBase64!));
      } catch (_) {}
    }
    if (image == null && badgeUrl.isNotEmpty) image = NetworkImage('$kHttpBase$badgeUrl');
    if (image == null && asset != null) image = AssetImage(asset);
    final level = scale.clamp(kBadgeScaleMin, kBadgeScaleMax).toDouble();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // نموذج مثل سطر قائمة الأعضاء: الاسم ويمّه الشارة بالحجم المختار.
          SizedBox(
            height: 64,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    name.trim().isEmpty ? 'الاسم' : name.trim(),
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 26,
                  child: image == null
                      ? const SizedBox.shrink()
                      : Transform.scale(
                          scale: level,
                          child: Image(
                            image: image,
                            width: 25,
                            height: royal ? 30 : 25,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => asset == null
                                ? const SizedBox.shrink()
                                : Image.asset(asset, width: 25, height: royal ? 30 : 25),
                          ),
                        ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Text('حجم الشارة ${(level * 100).round()}%', style: const TextStyle(fontSize: 12.5)),
              Expanded(
                child: Slider(
                  value: level,
                  min: kBadgeScaleMin,
                  max: kBadgeScaleMax,
                  divisions: 30,
                  onChanged: onScale,
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Icons.restore),
              label: const Text('افتراضي'),
              onPressed: onDefault,
            ),
          ),
        ],
      ),
    );
  }
}
