import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'classic_scrollbar.dart';
import 'join_error_policy.dart';
import 'voice_client.dart';
import 'desktop_mode.dart';
import 'ref_popup_menu.dart' show showRefMenu, RefMenuEntry, RefMenuAlign, refGlobalRectOf;
import 'avatar_icons.dart';
import 'app_settings.dart';
import 'room_theme.dart';
import 'ref_dialog.dart';
import 'about_screen.dart';
import 'explore_ui_metrics.dart';
import 'room_login_style.dart';
import 'rooh_text.dart';
import 'i18n.dart';

/* ═══════════════════════ ألوان روّح ═══════════════════════ */

const kPink = defaultProgramColor;
const kPurple = Color(0xFFFCE6F2);
const kCountryText = Color(0xFF202020);
const kRoomNameColor = Color(0xFF171C28);
const kGroupCircle = Color(0xFFC76BA0);
const kRowDivider = Color(exploreListDividerArgb);
const kCountColor = Color(0xFF363636);
const kStarColor = Color(0xFF2B2B2B);

const kAccent = Color(0xFFFFC107);
const kBg = Color(0xFFF8FAFC);
const kCard = Color(0xFFFFFFFF);
const kCardSoft = Color(0xFFF1F5F9);
const kBorder = Color(0xFFE2E8F0);
const kText = Color(0xFF0F172A);
const kTextDim = Color(0xFF64748B);
const kTextFaint = Color(0xFF94A3B8);
const kGreen = Color(0xFF10B981);
const kChatYellow = Color(0xFFFFC107);
const kStatsBg = Color(0xFFF0F0F0);
const kRoomIcon = Color(0xFFC76BA0);

const _kFavKey = 'rooh.favorites.v2';
const _kProfilesKey = 'rooh.profiles.v1';
const _kSearchRoomsCacheTtl = Duration(minutes: 3);

class _SearchRoomsCache {
  const _SearchRoomsCache({required this.rooms, required this.savedAt});

  final List<Map<String, dynamic>> rooms;
  final int savedAt;
}

/* ═══════════════════════ البحث الذكي ═══════════════════════ */

String _normalizeArabic(String input) {
  var s = input.trim().toLowerCase();
  s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '');
  s = s.replaceAll(RegExp(r'[أإآٱ]'), 'ا');
  s = s.replaceAll('ى', 'ي');
  s = s.replaceAll('ئ', 'ي');
  s = s.replaceAll('ة', 'ه');
  s = s.replaceAll('ؤ', 'و');
  s = s.replaceAll('ء', '');
  const ar = '٠١٢٣٤٥٦٧٨٩';
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(ar[i], '$i');
    s = s.replaceAll(fa[i], '$i');
  }
  s = s.replaceAll(RegExp(r'[^\u0600-\u06FF\u0750-\u077Fa-z0-9\s]'), '');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

bool _matchesQuery(String target, String query) {
  final q = _normalizeArabic(query);
  if (q.isEmpty) return true;
  final t = _normalizeArabic(target);
  if (t.isEmpty) return false;
  if (t.contains(q)) return true;
  final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  return words.every((w) => t.contains(w));
}

class RoohBackground extends StatelessWidget {
  const RoohBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    color: kBg,
    child: SafeArea(bottom: false, child: child),
  );
}

/* ═══════════════════════ بروفايل محفوظ ═══════════════════════ */

class SavedProfile {
  SavedProfile({
    required this.name,
    this.pass = '',
    this.isMember = false,
    this.isRegistered = false,
    this.permissionPass = '',
    this.avatar = '',
  });

  final String name;
  /// الايقونة اللي جانت مختارة لمن انحفظ الاسم.
  final String avatar;
  final String pass;
  final bool isMember;
  final bool isRegistered;
  final String permissionPass;

  Map<String, dynamic> toJson() => {
    'name': name,
    'pass': pass,
    'isMember': isMember,
    'isRegistered': isRegistered,
    'permissionPass': permissionPass,
    if (avatar.isNotEmpty) 'avatar': avatar,
  };

  factory SavedProfile.fromJson(Map<String, dynamic> j) => SavedProfile(
    name: (j['name'] ?? '').toString(),
    pass: (j['pass'] ?? '').toString(),
    isMember: j['isMember'] == true,
    isRegistered: j['isRegistered'] == true,
    permissionPass: (j['permissionPass'] ?? '').toString(),
    avatar: (j['avatar'] ?? '').toString(),
  );
}

Future<List<SavedProfile>> _loadProfiles() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kProfilesKey) ?? '[]';
    return (jsonDecode(raw) as List)
        .map((e) => SavedProfile.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {
    return <SavedProfile>[];
  }
}

/* ═══ «طبيت باسم ورمز وطلعت — يرجعني على أول اسم» ═══
 * مربع الدخول كان ياخذ أول اسم محفوظ دايماً. هسه نحفظ آخر دخول ناجح
 * (الاسم والنوع والرمز) ونفتح المربع عليه. */
const String _kLastLoginKey = 'rooh.lastLogin';

Future<SavedProfile?> _loadLastLogin() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kLastLoginKey);
    if (raw == null || raw.isEmpty) return null;
    final profile = SavedProfile.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
    return profile.name.trim().isEmpty ? null : profile;
  } catch (_) {
    return null;
  }
}

Future<void> _rememberLastLogin(SavedProfile p) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastLoginKey, jsonEncode(p.toJson()));
  } catch (_) {}
}

Future<void> _saveProfile(SavedProfile p) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final list = await _loadProfiles();
    list.removeWhere((e) => e.name == p.name);
    list.insert(0, p);
    while (list.length > 12) {
      list.removeLast();
    }
    await prefs.setString(
      _kProfilesKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  } catch (_) {}
}

Future<void> _deleteProfile(String name) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final list = await _loadProfiles();
    list.removeWhere((e) => e.name == name);
    await prefs.setString(
      _kProfilesKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  } catch (_) {}
}

/* ═══════════════════════ إدارة المفضلة ═══════════════════════ */

Future<void> toggleFavoriteRoom(
  VoiceClient client,
  Map<String, dynamic> room,
) async {
  final id = (room['id'] ?? '').toString();
  if (id.isEmpty) return;
  final add = !client.isFavorite(id);
  client.setFavorite(id, add);
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kFavKey) ?? '[]';
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    final existing = list.where((e) => (e['id'] ?? '').toString() != id);
    final next = <Map<String, dynamic>>[...existing];
    if (add) {
      next.add({
        'id': id,
        'name': (room['name'] ?? '').toString(),
        'country': (room['country'] ?? '').toString(),
        'countryName': (room['countryName'] ?? '').toString(),
        'flag': (room['flag'] ?? '🌍').toString(),
        'ownerName': (room['ownerName'] ?? '').toString(),
        'count': (room['count'] as num?)?.toInt() ?? 0,
        'featured': isFeaturedRoom(room),
        'savedAt': DateTime.now().millisecondsSinceEpoch,
      });
    } else {
      // إزالة السجل حتى لو كان محفوظاً في بيانات الإصدار السابق.
    }
    await prefs.setString(_kFavKey, jsonEncode(next));
  } catch (_) {}
}

Future<List<Map<String, dynamic>>> loadFavoriteRooms() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kFavKey) ?? '[]';
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  } catch (_) {
    return [];
  }
}

/* ═══════════════════════ رحلة الاستكشاف ═══════════════════════ */

class ExploreFlow extends StatefulWidget {
  const ExploreFlow({
    super.key,
    required this.client,
    required this.playerName,
    required this.avatar,
    required this.onEntered,
    required this.onExit,
    this.onOpenConsole,
    this.autoLoad = true,
    this.lastRoom,
  });

  final VoiceClient client;
  final String playerName;
  final String avatar;
  final VoidCallback onEntered;
  final VoidCallback onExit;
  final VoidCallback? onOpenConsole;
  final bool autoLoad;
  final Map<String, dynamic>? lastRoom;

  @override
  State<ExploreFlow> createState() => _ExploreFlowState();
}

final ValueNotifier<int> roohExploreStep = ValueNotifier<int>(0);

class _ExploreFlowState extends State<ExploreFlow> {
  Map<String, dynamic>? _country;
  int _tab = 0;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _favorites = [];
  bool _loadingFav = false;

  List<Map<String, dynamic>> _allRoomsCache = [];
  bool _loadingAllRooms = false;
  bool _allRoomsLoaded = false;
  bool _fetchingAllRooms = false;
  int _allRoomsSavedAt = 0;

  void _setStep(int v) {
    if (roohExploreStep.value != v) roohExploreStep.value = v;
  }

  void _onStepChanged() {
    if (!mounted) return;
    if (roohExploreStep.value == 0 && _country != null) {
      setState(() {
        _country = null;
        _tab = 0;
        _searchOpen = false;
        _searchCtrl.clear();
      });
      unawaited(widget.client.loadCountries());
    }
  }

  late String _name = widget.playerName;
  late String _avatar = widget.avatar;

  /// اختار ايقونة بمربع الدخول (مو بس الايقونة المحفوظة) — السيرفر يعتمدها
  /// حتى للملف الملكي/العادي. يبقى لحد ما يدخل أو يلغي.

  @override
  void initState() {
    super.initState();
    /* «من شخص يطردني أو يحظرني يرجعني لقائمة الدول بعدين قائمة الغرف —
     * المفروض كبل على قائمة الغرف»: قبل جانت الصفحة تبدي بالدول وبعد ما
     * تتحمل تفتح الدولة. هسه إذا راجع من غرفة (طرد/حظر) تبدي مباشرة
     * بقائمة غرف نفس الدولة من أول إطار. */
    final preset = _presetCountry();
    if (preset != null) {
      _country = preset;
      _tab = 0;
      // رقم الخطوة يبلّغ صفحات ثانية — ما نغيّره وسط البناء.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _country != null) _setStep(1);
      });
    } else {
      _setStep(0);
    }
    widget.client.addListener(_onChange);
    roohExploreStep.addListener(_onStepChanged);
    // loadCountries notifies the HomePage listener synchronously. Start after
    // the first frame so the ancestor is no longer building its SafeArea.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.autoLoad) unawaited(widget.client.loadCountries());
      unawaited(_reloadFavorites());
      if (preset != null) {
        unawaited(widget.client.loadRooms(preset['code'].toString()));
      } else {
        unawaited(_returnToLastCountry());
      }
    });
  }

  @override
  void didUpdateWidget(covariant ExploreFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lastRoom, widget.lastRoom) &&
        widget.lastRoom?['returnToCountry'] == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_returnToLastCountry());
      });
    }
  }

  @override
  void dispose() {
    widget.client.removeListener(_onChange);
    roohExploreStep.removeListener(_onStepChanged);
    _searchCtrl.dispose();
    _desktopAvatarScroll.dispose();
    _deskCountryScroll.dispose();
    _deskRoomScroll.dispose();
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  /// المفضلة بنفس ترتيب قائمة الغرف، وبالعدد الحالي (مو المحفوظ وقت
  /// الإضافة). الغرف اللي مو بالقائمة هسه تنحط بالآخر بترتيب إضافتها.
  List<Map<String, dynamic>> _liveFavorites() {
    final live = <String, Map<String, dynamic>>{};
    final order = <String, int>{};
    var index = 0;
    for (final room in [...widget.client.rooms, ..._allRoomsCache]) {
      final id = (room['id'] ?? '').toString();
      if (id.isEmpty || live.containsKey(id)) continue;
      live[id] = room;
      order[id] = index++;
    }
    final merged = <Map<String, dynamic>>[];
    for (final fav in _favorites) {
      final id = (fav['id'] ?? '').toString();
      final current = live[id];
      merged.add(current == null ? fav : {...fav, ...current});
    }
    final saved = {for (var i = 0; i < merged.length; i++) merged[i]: i};
    merged.sort((a, b) {
      final ia = order[(a['id'] ?? '').toString()];
      final ib = order[(b['id'] ?? '').toString()];
      if (ia != null && ib != null) return ia.compareTo(ib);
      if (ia != null) return -1;
      if (ib != null) return 1;
      return saved[a]!.compareTo(saved[b]!);
    });
    return merged;
  }

  Future<void> _reloadFavorites() async {
    setState(() => _loadingFav = true);
    final list = await loadFavoriteRooms();
    if (!mounted) return;
    setState(() {
      _favorites = list;
      _loadingFav = false;
    });
  }

  String get _searchRoomsCacheKey {
    final server = base64Url
        .encode(utf8.encode(widget.client.httpBase))
        .replaceAll('=', '');
    return 'rooh.searchRooms.v1.$server';
  }

  bool _searchCacheFresh(int savedAt) =>
      savedAt > 0 &&
      DateTime.now().millisecondsSinceEpoch - savedAt <
          _kSearchRoomsCacheTtl.inMilliseconds;

  Future<_SearchRoomsCache?> _readSearchRoomsCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_searchRoomsCacheKey);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['rooms'] is! List) return null;
      final savedAt = (decoded['savedAt'] as num?)?.toInt() ?? 0;
      if (savedAt <= 0) return null;
      final rooms = (decoded['rooms'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      return _SearchRoomsCache(rooms: rooms, savedAt: savedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveSearchRoomsCache(
    List<Map<String, dynamic>> rooms,
    int savedAt,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _searchRoomsCacheKey,
        jsonEncode({'savedAt': savedAt, 'rooms': rooms}),
      );
    } catch (_) {}
  }

  Future<void> _ensureAllRoomsLoaded({bool force = false}) async {
    if (_fetchingAllRooms) return;
    if (!force && _allRoomsLoaded) {
      if (_searchCacheFresh(_allRoomsSavedAt)) return;
      unawaited(_fetchAllRooms(showLoading: false));
      return;
    }

    if (!force && _allRoomsCache.isEmpty && _allRoomsSavedAt == 0) {
      final cached = await _readSearchRoomsCache();
      if (!mounted) return;
      if (cached != null) {
        setState(() {
          _allRoomsCache = cached.rooms;
          _allRoomsSavedAt = cached.savedAt;
          _allRoomsLoaded = true;
          _loadingAllRooms = false;
        });
        if (_searchCacheFresh(cached.savedAt)) return;
        unawaited(_fetchAllRooms(showLoading: false));
        return;
      }
    }

    await _fetchAllRooms(showLoading: _allRoomsCache.isEmpty);
  }

  Future<void> _fetchAllRooms({required bool showLoading}) async {
    if (_fetchingAllRooms) return;
    _fetchingAllRooms = true;
    if (showLoading && mounted) setState(() => _loadingAllRooms = true);
    try {
      if (widget.client.countries.isEmpty) {
        await widget.client.loadCountries();
      }
      final countries = List<Map<String, dynamic>>.from(
        widget.client.countries.where((c) => !isFeaturedRoomsCategory(c)),
      );
      final all = <Map<String, dynamic>>[];
      var failed = countries.isEmpty;
      for (var start = 0; start < countries.length; start += 5) {
        final batch = countries.skip(start).take(5).toList();
        final results = await Future.wait(batch.map(_fetchRoomsForCountry));
        for (final result in results) {
          if (result == null) {
            failed = true;
          } else {
            all.addAll(result);
          }
        }
      }

      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (!failed) {
        setState(() {
          _allRoomsCache = all;
          _allRoomsSavedAt = now;
          _allRoomsLoaded = true;
          _loadingAllRooms = false;
        });
        await _saveSearchRoomsCache(all, now);
      } else {
        setState(() {
          if (_allRoomsCache.isEmpty && all.isNotEmpty) {
            _allRoomsCache = all;
            _allRoomsLoaded = true;
          }
          _loadingAllRooms = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingAllRooms = false);
    } finally {
      _fetchingAllRooms = false;
    }
  }

  Future<List<Map<String, dynamic>>?> _fetchRoomsForCountry(
    Map<String, dynamic> country,
  ) async {
    final code = (country['code'] ?? '').toString();
    if (code.isEmpty) return <Map<String, dynamic>>[];
    try {
      final uri = Uri.parse('${widget.client.httpBase}/api/rooms')
          .replace(queryParameters: {'country': code});
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['rooms'] is! List) return null;
      return (decoded['rooms'] as List).map((e) {
        final room = Map<String, dynamic>.from(e as Map);
        if (!isFeaturedRoomsCategory(country)) {
          room['country'] = code;
          room['countryName'] = (country['name'] ?? '').toString();
          room['flag'] = (country['flag'] ?? '🌍').toString();
        }
        return room;
      }).toList();
    } catch (_) {
      return null;
    }
  }

  /// بعد الطرد/الحظر: نفتح قائمة غرف الدولة اللي جان بيها مباشرة.
  Map<String, dynamic>? _presetCountry() {
    final last = widget.lastRoom;
    if (last == null || last['returnToCountry'] != true) return null;
    final code = (last['country'] ?? '').toString();
    if (code.isEmpty) return null;
    final known = widget.client.countries
        .where((c) => (c['code'] ?? '').toString() == code)
        .firstOrNull;
    return known ?? <String, dynamic>{'code': code};
  }

  Future<void> _returnToLastCountry() async {
    final last = widget.lastRoom;
    if (last == null || last['returnToCountry'] != true) return;
    final code = (last['country'] ?? '').toString();
    if (code.isEmpty) return;
    var country = widget.client.countries
        .where((c) => (c['code'] ?? '').toString() == code)
        .firstOrNull;
    if (country == null) {
      await widget.client.loadCountries();
      if (!mounted) return;
      country = widget.client.countries
          .where((c) => (c['code'] ?? '').toString() == code)
          .firstOrNull;
    }
    if (country == null || !mounted) return;
    _openCountry(country);
  }

  void _openCountry(Map<String, dynamic> country) {
    setState(() {
      _country = country;
      _tab = 0;
    });
    _setStep(1);
    unawaited(widget.client.loadRooms(country['code'].toString()));
  }

  void _goToCountries() {
    setState(() {
      _country = null;
      _tab = 0;
      _searchOpen = false;
      _searchCtrl.clear();
    });
    _setStep(0);
    unawaited(widget.client.loadCountries());
  }

  /* ═══ «غرفة المبيعات» بالمزيد ═══
   * الزر ثابت بالمزيد، بس الغرفة يحددها الدعم الفني من لوحته. نسأل
   * السيرفر وين، وندخلها بنفس طريقة أي غرفة (نفس مربع الدخول). */
  bool _openingSalesRoom = false;
  Future<Map<String,dynamic>?>? _salesLookup;
  Future<Map<String,dynamic>?> _loadSalesRoom() async {
    try {
      final res=await http.get(Uri.parse('${widget.client.httpBase}/api/sales-room')).timeout(const Duration(seconds:8));
      if(res.statusCode==200) {
        final room=jsonDecode(utf8.decode(res.bodyBytes))['room'];
        if(room is Map) return Map<String,dynamic>.from(room);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _openSalesRoom() async {
    if (_openingSalesRoom) return;
    _openingSalesRoom = true;
    try {
      final room = await (_salesLookup ??= _loadSalesRoom());
      _salesLookup=null;
      if (!mounted) return;
      if (room == null || (room['id'] ?? '').toString().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('غرفة المبيعات غير متاحة حالياً')),
        );
        return;
      }
      await _enter(room);
    } finally {
      _openingSalesRoom = false;
    }
  }

  /// نص التنبيه لكل سبب رفض (نفس نافذة المرجع).
  String _joinNotice(String code, String err) => switch (code) {
    'registered_name_required' =>
      'هذا الاسم محمي\nيرجى ادخال كلمة مرور صحيحة',
    'bad_registered' ||
    'bad_login' ||
    'bad_permission' => 'يرجى ادخال كلمة مرور صحيحة',
    'room_closed' =>
      err.trim().isEmpty || err.contains('مغلقة')
          ? (err.trim().isEmpty ? 'الغرفة مغلقة' : err)
          : 'الغرفة مغلقة\n$err',
    'gate_rejected' => 'تم رفض طلب الدخول',
    'name_taken' => 'الاسم مستخدم في هذه الغرفة',
    'program_lockdown' => 'يرجى الانتظار للموافقة من قبل ادارة البرنامج',
    'web_members_only' =>
      'الدخول من نسخة الويب للأعضاء والأسماء المسجلة فقط\n'
          'ادخل بحساب عضو أو باسمك المسجل',
    'bad_device' || 'name_too_long' || 'account_expired' ||
    'login_locked' => err,
    'room_expired' => 'تم انتهاء تاريخ الاشتراك\nيرجى المحاولة في وقت لاحق',
    'full' => 'الغرفة ممتلئة\nيرجى المحاولة في وقت لاحق',
    'room_not_started' => err,
    'clone_blocked' || 'emulator_blocked' || 'multi_room' => err,
    _ => '',
  };

  /* ═══ الدخول بالحاسبة (v6.59.64) ═══
   * المستخدم: «تسجيل الدخول بالحاسبة ما اريده نفس الهاتف — نفس السطر
   * المكتوب بيه "جاهز للاتصال" يظهر "جاري تسجيل الدخول ..."». نافذة الدخول
   * تبقى مفتوحة، السطر يتبدل («جاري تسجيل الدخول ...» / «بانتظار الموافقة
   * ...»)، و«الغاء» يوكف الدخول. إذا انرفض: التنبيه وبعدها السبب بنفس
   * السطر بالأحمر والنافذة باقية تصلّح وتعيد. */
  Future<void> _enterDesktop(Map<String, dynamic> room) async {
    final ok = await _askName(
      room,
      desktopJoin: (setStatus, cancelled) =>
          _desktopJoinAttempt(room, setStatus, cancelled),
    );
    if (ok == true && mounted && widget.client.joined) widget.onEntered();
  }

  Future<String> _desktopJoinAttempt(
    Map<String, dynamic> room,
    void Function(String) setStatus,
    Future<void> cancelled,
  ) async {
    if (_avatar.isNotEmpty) {
      unawaited(
        SharedPreferences.getInstance()
            .then((prefs) => prefs.setString('rooh.avatar', _avatar))
            .catchError((Object _) => false),
      );
    }
    final cancel = cancelled.then<Object?>((_) => null);
    setStatus('جاري تسجيل الدخول ...');
    widget.client.joinRoom(
      room,
      _name,
      _avatar,
      avatarPicked: _avatar.isNotEmpty,
    );
    final first = await Future.any<Object?>([
      widget.client.waitJoinResult(),
      cancel,
    ]);
    if (first == null) {
      widget.client.cancelGate();
      widget.client.leave();
      return 'cancelled';
    }
    var joined = first == true;
    if (!joined && widget.client.gatePending) {
      setStatus('بانتظار الموافقة ...');
      final gate = await Future.any<Object?>([
        widget.client.waitGateResult(),
        cancel,
      ]);
      if (gate == null) {
        widget.client.cancelGate();
        widget.client.leave();
        return 'cancelled';
      }
      if (gate == true) {
        setStatus('جاري تسجيل الدخول ...');
        joined = widget.client.joined || await widget.client.waitJoinResult();
      }
    }
    if (joined) return 'joined';
    final err = widget.client.joinError ?? 'ما گدرنا ندخلك — جرّب مرة ثانية';
    final code = widget.client.joinErrorCode ?? '';
    widget.client.joinError = null;
    widget.client.joinErrorCode = null;
    if (isBanJoinErrorCode(code)) return 'close';
    setStatus('');
    final notice = _joinNotice(code, err);
    if (notice.isNotEmpty && mounted) {
      await showRefNotice(context, notice);
      if (const {
        'room_closed',
        'gate_rejected',
        'room_expired',
        'room_not_started',
        'full',
        'program_lockdown',
        'bad_device',
        'clone_blocked',
        'emulator_blocked',
        'multi_room',
      }.contains(code)) {
        return 'close';
      }
      return isRegisteredCredentialJoinError(code)
          ? 'تأكد من كلمة المرور وجرّب مرة ثانية'
          : '';
    }
    return err;
  }

  Future<void> _enter(Map<String, dynamic> room) async {
    if (roohDesktop) {
      await _enterDesktop(room);
      return;
    }
    var err = '';
    var startAccount = false;
    var forceRegistered = false;
    for (var attempt = 0; attempt < 5; attempt++) {
      final ok = await _askName(
        room,
        initialError: err,
        startAccount: startAccount,
        forceRegistered: forceRegistered,
      );
      if (ok != true) {
        return;
      }
      // مثل المرجع: لوحة «تسجيل الدخول ...» بزر «الغاء» لحد ما يرد السيرفر،
      // وإذا الغرفة ببوابة تتحول بنفس مكانها إلى «بانتظار الموافقة ...»،
      // ولمن يوافق المشرف يدخل طبيعي.
      final status = ValueNotifier<String>('تسجيل الدخول ...');
      final cancelled = Completer<Object?>();
      final statusRoute = _showJoinStatus(status, () {
        if (!cancelled.isCompleted) cancelled.complete(null);
      });
      Future<void> closeStatus() async {
        final navigator = Navigator.of(context, rootNavigator: true);
        if (statusRoute.isCurrent) {
          navigator.pop();
        } else if (statusRoute.isActive) {
          navigator.removeRoute(statusRoute);
        }
        // اللوحة تختفي بتلاشي قصير قبل ما نكمل.
        await Future<void>.delayed(const Duration(milliseconds: 130));
      }

      // الايقونة المختارة بمربع الدخول تنحفظ فوراً للجهاز (حتى لو الصفحة
      // تنشال وقت الدخول) — ترجع نفسها بالمربع بعد ما تطلع من الغرفة.
      if (_avatar.isNotEmpty) {
        unawaited(
          SharedPreferences.getInstance()
              .then((prefs) => prefs.setString('rooh.avatar', _avatar))
              .catchError((Object _) => false),
        );
      }
      widget.client.joinRoom(
        room,
        _name,
        _avatar,
        avatarPicked: _avatar.isNotEmpty,
      );
      final firstResult = await Future.any<Object?>([
        widget.client.waitJoinResult(),
        cancelled.future,
      ]);
      if (!mounted) return;
      if (firstResult == null) {
        await closeStatus();
        widget.client.cancelGate();
        widget.client.leave();
        return;
      }
      var joined = firstResult == true;
      if (!joined && widget.client.gatePending) {
        status.value = 'بانتظار الموافقة ...';
        final gateResult = await Future.any<Object?>([
          widget.client.waitGateResult(),
          cancelled.future,
        ]);
        if (!mounted) return;
        if (gateResult == null) {
          await closeStatus();
          widget.client.cancelGate();
          widget.client.leave();
          return;
        }
        if (gateResult == true) {
          status.value = 'تسجيل الدخول ...';
          joined =
              widget.client.joined || await widget.client.waitJoinResult();
          if (!mounted) return;
        }
      }
      await closeStatus();
      if (!mounted) return;
      if (joined) {
        widget.onEntered();
        return;
      }
      err = widget.client.joinError ?? 'ما گدرنا ندخلك — جرّب مرة ثانية';
      final code = widget.client.joinErrorCode ?? '';
      widget.client.joinError = null;
      widget.client.joinErrorCode = null;
      if (isBanJoinErrorCode(code)) return;
      // نفس نافذة المرجع: تنبيه بزر «موافق» فوق نافذة الدخول.
      final notice = switch (code) {
        'registered_name_required' =>
          'هذا الاسم محمي\nيرجى ادخال كلمة مرور صحيحة',
        'bad_registered' ||
        'bad_login' ||
        'bad_permission' => 'يرجى ادخال كلمة مرور صحيحة',
        'room_closed' =>
          err.trim().isEmpty || err.contains('مغلقة')
              ? (err.trim().isEmpty ? 'الغرفة مغلقة' : err)
              : 'الغرفة مغلقة\n$err',
        'gate_rejected' => 'تم رفض طلب الدخول',
        'name_taken' => 'الاسم مستخدم في هذه الغرفة',
        'program_lockdown' => 'يرجى الانتظار للموافقة من قبل ادارة البرنامج',
        'web_members_only' =>
          'الدخول من نسخة الويب للأعضاء والأسماء المسجلة فقط\n'
          'ادخل بحساب عضو أو باسمك المسجل',
        'bad_device' || 'name_too_long' || 'account_expired' ||
        'login_locked' => err,
        // نفس نص نافذة المرجع.
        'room_expired' => 'تم انتهاء تاريخ الاشتراك\nيرجى المحاولة في وقت لاحق',
        'full' => 'الغرفة ممتلئة\nيرجى المحاولة في وقت لاحق',
        'room_not_started' => err,
        'clone_blocked' || 'emulator_blocked' || 'multi_room' => err,
        _ => '',
      };
      if (notice.isNotEmpty && mounted) {
        await showRefNotice(context, notice);
        if (!mounted) return;
        err = '';
        // الغرفة مغلقة / رُفض الدخول: نرجع لقائمة الغرف بدون إعادة نافذة الدخول.
        if (const {
          'room_closed',
          'gate_rejected',
          'room_expired',
          'room_not_started',
          'full',
          'program_lockdown',
          'bad_device',
          'clone_blocked',
          'emulator_blocked',
          'multi_room',
        }.contains(code)) {
          return;
        }
      }
      forceRegistered = isRegisteredCredentialJoinError(code);
      startAccount = !forceRegistered;
    }
  }

  /// لوحة «تسجيل الدخول ...» / «بانتظار الموافقة ...» مثل المرجع: بعرض
  /// الشاشة بنفس مكان مربع الدخول، نقاط وردية تتحرك فوك، الكلام بالنص،
  /// وزر «الغاء» الرمادي بكتابة حمراء. الخلفية تعتم.
  Route<void> _showJoinStatus(
    ValueNotifier<String> status,
    VoidCallback onCancel,
  ) {
    final route = RawDialogRoute<void>(
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      barrierLabel: 'join-status',
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (ctx, _, _) {
        final screenH = MediaQuery.sizeOf(ctx).height;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) onCancel();
          },
          child: MediaQuery.withNoTextScaling(
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: screenH * 0.40,
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: 46,
                          color: const Color(0xFFF3E6EC),
                          alignment: Alignment.bottomCenter,
                          padding: const EdgeInsets.only(bottom: 2),
                          child: const _JoinDots(),
                        ),
                        Container(
                          color: const Color(0xFFEDEDED),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ValueListenableBuilder<String>(
                                valueListenable: status,
                                builder: (_, text, _) => Text(
                                  text,
                                  textAlign: TextAlign.center,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF111111),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Material(
                                color: const Color(0xFFE3E3E3),
                                elevation: 2,
                                shadowColor: Colors.black54,
                                child: InkWell(
                                  onTap: onCancel,
                                  child: const SizedBox(
                                    width: 104,
                                    height: 40,
                                    child: Center(
                                      child: Text(
                                        'الغاء',
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFD01515),
                                        ),
                                      ),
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
                ),
              ],
            ),
          ),
        );
      },
      transitionBuilder: (ctx, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    unawaited(Navigator.of(context, rootNavigator: true).push<void>(route));
    return route;
  }

  Future<bool?> _askName(
    Map<String, dynamic> room, {
    String initialError = '',
    bool startAccount = false,
    bool forceRegistered = false,
    Future<String> Function(
      void Function(String status) setStatus,
      Future<void> cancelled,
    )?
    desktopJoin,
  }) async {
    final royalEntry = isFeaturedRoom(room);
    var profiles = await _loadProfiles();
    if (!mounted) return null;

    SavedProfile? current = profiles.isNotEmpty ? profiles.first : null;
    SavedProfile? lastLogin;
    if (!forceRegistered && !startAccount) {
      lastLogin = await _loadLastLogin();
      if (!mounted) return null;
      if (lastLogin != null) current = lastLogin;
    }
    var mode = lastLogin != null
        ? (lastLogin.isRegistered
              ? 'registered'
              : lastLogin.isMember
              ? 'member'
              : 'guest')
        : forceRegistered
        ? 'registered'
        : startAccount
        ? 'member'
        : current?.isRegistered == true ||
              (current == null && widget.client.savedRegisteredUser.isNotEmpty)
        ? 'registered'
        : current?.isMember == true || widget.client.savedAccUser.isNotEmpty
        ? 'member'
        : 'guest';

    final initialName =
        current?.name ??
        (forceRegistered
            ? (widget.client.savedRegisteredUser.isNotEmpty
                  ? widget.client.savedRegisteredUser
                  : _name)
            : widget.client.savedAccUser.isNotEmpty
            ? widget.client.savedAccUser
            : widget.client.savedRegisteredUser.isNotEmpty
            ? widget.client.savedRegisteredUser
            : _name);
    final initialPass = forceRegistered && current?.isRegistered != true
        ? widget.client.savedRegisteredPass
        : current?.pass ??
              (mode == 'registered'
                  ? widget.client.savedRegisteredPass
                  : widget.client.savedAccPass);
    final initialPermissionPass =
        current?.permissionPass ?? widget.client.savedRoomPermissionPass;

    final userCtrl = TextEditingController(text: initialName);
    final passCtrl = TextEditingController(text: initialPass);
    final permissionPassCtrl = TextEditingController(
      text: initialPermissionPass,
    );
    var hint = initialError;
    // ايقونة الجهاز (آخر وحدة اخترتها أو حفظتها)؛ اختيار اسم محفوظ من
    // القائمة يرجّع ايقونته.
    var pickedAvatar = _avatar;
    // الحاسبة: شبكة الأيقونات تنفتح داخل نافذة الدخول (مثل الصورة 10).
    var avatarGridOpen = false;
    // الحاسبة (v6.59.64): النافذة تبقى مفتوحة وقت الدخول، وسطر «جاهز
    // للاتصال» يصير «جاري تسجيل الدخول ...» بدل لوحة الهاتف.
    var joining = false;
    var joinStatus = '';
    Completer<void>? joinCancel;

    late final DialogRoute<bool> loginRoute;
    var routePushed = false;
    // ═══ مكان المربع مثل صور المرجع بالضبط ═══
    // بلا كيبورد: بنص الشاشة (بين شريط الحالة وشريط التنقل) — الصورة 1 و4.
    // لمن يطلع الكيبورد ويغطيه: يصعد بس بقدر ما أسفله يلزك بأعلى الكيبورد
    // بلا فراغ — الصورة 2 و3 و5. ولما الكيبورد ينسد يرجع لنص الشاشة (مو
    // لجوة)، يمشي ويا الكيبورد بنعومة وما ينزل تحت النص أبداً، فما يصير
    // «ينزل لجوة ويرجع يطلع».
    try {
      loginRoute = DialogRoute<bool>(
        context: context,
        barrierDismissible: true,
        // المرجع: الشاشة وراه تعتم ~70%. الحاسبة: بلا تعتيم (مثل صورها).
        barrierColor: roohDesktop ? Colors.transparent : kLoginBarrier,
        useSafeArea: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) {
            final mq = MediaQuery.of(ctx);

            void selectMode(String next) => setLocal(() {
              mode = next;
              hint = '';
            });

            Future<void> pickProfile() async {
              final picked = await _showProfilesSheet(ctx, profiles);
              if (picked == null || !ctx.mounted || !loginRoute.isCurrent) {
                return;
              }
              setLocal(() {
                userCtrl.text = picked.name;
                passCtrl.text = picked.pass;
                permissionPassCtrl.text = picked.permissionPass;
                mode = picked.isRegistered
                    ? 'registered'
                    : picked.isMember
                    ? 'member'
                    : 'guest';
                // الاسم المحفوظ يرجّع ايقونته ويا.
                if (picked.avatar.isNotEmpty) pickedAvatar = picked.avatar;
                hint = '';
              });
            }

            Future<void> pickAvatar() async {
              final picked = await _showAvatarPicker(ctx, pickedAvatar);
              if (picked == null || !ctx.mounted || !loginRoute.isCurrent) {
                return;
              }
              setLocal(() {
                pickedAvatar = picked;
              });
            }

            Future<void> saveCurrent() async {
              final u = userCtrl.text.trim();
              if (u.runes.length > 30) {
                await showRefNotice(ctx,'اسم المستخدم طويل جدا\nمسموح فقط 30 حرف');
                return;
              }
              if (u.length < 2) {
                setLocal(() => hint = 'اكتب الاسم حتى تكدر تحفظه');
                return;
              }
              final p = passCtrl.text;
              if (mode != 'guest' && p.isEmpty) {
                setLocal(() => hint = 'حتى تحفظ عضو، اكتب الرمز');
                return;
              }
              await _saveProfile(
                SavedProfile(
                  name: u,
                  pass: mode != 'guest' ? p : '',
                  isMember: mode == 'member',
                  isRegistered: mode == 'registered',
                  permissionPass: mode == 'registered'
                      ? permissionPassCtrl.text
                      : '',
                  avatar: pickedAvatar,
                ),
              );
              /* «من احفظ الاسم خلي الايقونة تنحفظ ويا قبل لا ادخل الغرفة»:
               * الايقونة المختارة تصير ايقونة الجهاز هسه (بلا ما تدخل). */
              if (pickedAvatar.isNotEmpty) {
                _avatar = pickedAvatar;
                try {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('rooh.avatar', pickedAvatar);
                } catch (_) {}
              }
              profiles = await _loadProfiles();
              if (!ctx.mounted) return;
              setLocal(() {
                hint = mode == 'member'
                    ? 'انحفظ: $u (عضو)'
                    : mode == 'registered'
                    ? 'انحفظ: $u (مسجل)'
                    : 'انحفظ: $u (زائر)';
              });
              Future<void>.delayed(const Duration(seconds: 2), () {
                if (ctx.mounted) setLocal(() => hint = '');
              });
            }

            void cancel() {
              if (joining) {
                // «الغاء» وقت الدخول: يوكف الدخول ويسد النافذة.
                final c = joinCancel;
                if (c != null && !c.isCompleted) c.complete();
                return;
              }
              widget.client.clearPendingLogin();
              Navigator.of(ctx).pop(false);
            }

            Future<void> finish() async {
              if (!ctx.mounted) return;
              final join = desktopJoin;
              if (join == null) {
                Navigator.of(ctx).pop(true);
                return;
              }
              final cancelSignal = Completer<void>();
              joinCancel = cancelSignal;
              setLocal(() {
                joining = true;
                joinStatus = 'جاري تسجيل الدخول ...';
                hint = '';
              });
              final outcome = await join((text) {
                if (ctx.mounted) setLocal(() => joinStatus = text);
              }, cancelSignal.future);
              joining = false;
              joinStatus = '';
              if (!ctx.mounted || !loginRoute.isActive) return;
              if (outcome == 'joined') {
                Navigator.of(ctx).pop(true);
                return;
              }
              if (outcome == 'close' || outcome == 'cancelled') {
                widget.client.clearPendingLogin();
                Navigator.of(ctx).pop(false);
                return;
              }
              setLocal(() => hint = outcome);
            }

            Future<void> submit() async {
              if (joining) return;
              final u = userCtrl.text.trim();
              if (u.runes.length > 30) {
                await showRefNotice(ctx,'اسم المستخدم طويل جدا\nمسموح فقط 30 حرف');
                return;
              }
              if (u.length < 2) {
                setLocal(() => hint = 'اكتب الاسم — حرفين على الأقل');
                return;
              }

              // ═══ يدخل فوراً — بلا «نتحقق…» ═══
              // السيرفر يتحقق من الرمز بالدخول نفسه؛ إذا غلط يطلع «الرمز
              // غير صحيح» ويرجع للغرف.
              if (mode == 'member') {
                /* 6.59.81 «كتبت اسم بس وما يطب — المفروض يطب»: بلا رمز
                 * يدخل. السيرفر يقرر: اسم بي صلاحية ← «يرجى ادخال كلمة
                 * مرور صحيحة»؛ اسم ماكو بي صلاحية ← يدخل عادي بلا رتبة؛
                 * رمز صح ← يدخل بصلاحيته فوراً. */
                final p = passCtrl.text;
                _name = u;
                _avatar = pickedAvatar;
                widget.client.queueLogin(u, p, allowEmptyPass: true);
                unawaited(
                  _rememberLastLogin(
                    SavedProfile(name: u, pass: p, isMember: true),
                  ),
                );
                if (p.isNotEmpty) unawaited(widget.client.saveAccount(u, p));
                widget.client.queueOwnerClaim(null);
                await finish();
                return;
              }

              if (mode == 'registered') {
                final p = passCtrl.text;
                if (p.isEmpty) {
                  setLocal(() => hint = 'اكتب كلمة مرور الاسم');
                  return;
                }
                _name = u;
                _avatar = pickedAvatar;
                final roomPass = permissionPassCtrl.text;
                widget.client.queueRegisteredLogin(u, p, roomPass);
                unawaited(
                  _rememberLastLogin(
                    SavedProfile(
                      name: u,
                      pass: p,
                      isRegistered: true,
                      permissionPass: roomPass,
                    ),
                  ),
                );
                unawaited(
                  widget.client.saveRegisteredAccount(u, p, roomPass),
                );
                widget.client.queueOwnerClaim(null);
                await finish();
                return;
              }

              _name = u;
              _avatar = pickedAvatar;
              unawaited(_rememberLastLogin(SavedProfile(name: u)));
              widget.client.clearPendingLogin();
              unawaited(widget.client.clearSavedAccount());
              try {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('rooh.name', u);
              } catch (_) {}
              widget.client.queueOwnerClaim(null);
              await finish();
            }

            if (roohDesktop) {
              return _desktopLoginBox(
                royalEntry: royalEntry,
                mode: mode,
                onMode: selectMode,
                userCtrl: userCtrl,
                passCtrl: passCtrl,
                permissionPassCtrl: permissionPassCtrl,
                avatar: pickedAvatar,
                gridOpen: avatarGridOpen,
                hint: hint,
                status: joinStatus,
                onToggleGrid: () => setLocal(() => avatarGridOpen = !avatarGridOpen),
                onPickAvatar: (value) => setLocal(() {
                  pickedAvatar = value;
                  avatarGridOpen = false;
                }),
                onCycleAvatar: (step) => setLocal(() {
                  final list = kAvatarChoices;
                  if (list.isEmpty) return;
                  final at = list.indexOf(pickedAvatar);
                  final next = at < 0 ? 0 : (at + step) % list.length;
                  pickedAvatar = list[next < 0 ? next + list.length : next];
                }),
                onSavedProfiles: () => unawaited(pickProfile()),
                onSave: () => unawaited(saveCurrent()),
                onDelete: () async {
                  final name = userCtrl.text.trim();
                  if (name.isEmpty) return;
                  await _deleteProfile(name);
                  profiles = await _loadProfiles();
                  if (ctx.mounted) setLocal(() => hint = 'انحذف: $name');
                },
                onReserveName: () => unawaited(
                  showRefNotice(ctx, 'لحجز اسمك (اسم مسجل) تواصل ويا الدعم الفني'),
                ),
                onCancel: cancel,
                onSubmit: () => unawaited(submit()),
              );
            }

            // ── الشريط الوردي: 4 خانات متساوية، الأولى (يمين) فاضية ──
            final tabsBar = Container(
              height: kLoginHeaderHeight,
              color: kLoginHeaderColor,
              padding: const EdgeInsets.fromLTRB(
                kLoginTabSideMargin,
                kLoginTabTop,
                kLoginTabSideMargin,
                kLoginHeaderHeight - kLoginTabTop - kLoginTabHeight,
              ),
              child: Directionality(
                textDirection: roohUiDirection,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: SizedBox()),
                    const SizedBox(width: kLoginTabGap),
                    _loginTab(
                      label: 'مسجل',
                      active: mode == 'registered',
                      onTap: () => selectMode('registered'),
                    ),
                    const SizedBox(width: kLoginTabGap),
                    _loginTab(
                      label: 'عضو',
                      active: mode == 'member',
                      onTap: () => selectMode('member'),
                    ),
                    const SizedBox(width: kLoginTabGap),
                    _loginTab(
                      label: 'زائر',
                      active: mode == 'guest',
                      onTap: () => selectMode('guest'),
                    ),
                  ],
                ),
              ),
            );

            // ── الأزرار يمين (الغاء ثم دخول) والحفظ يسار تحت ──
            final bottomRow = SizedBox(
              height: kLoginButtonHeight + kLoginBottomPadding,
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      textDirection: TextDirection.ltr,
                      children: [
                        _loginButton(
                          label: 'الغاء',
                          color: kLoginCancelTextColor,
                          weight: FontWeight.w700,
                          onTap: cancel,
                        ),
                        const SizedBox(width: kLoginButtonGap),
                        _loginButton(
                          label: royalEntry ? 'دخول ملكي' : 'دخول',
                          color: royalEntry
                              ? const Color(0xFF241900)
                              : kLoginEnterTextColor,
                          backgroundColor: royalEntry
                              ? const Color(0xFFFFD54F)
                              : null,
                          icon: royalEntry ? Icons.workspace_premium_rounded : null,
                          weight: FontWeight.w800,
                          onTap: () => unawaited(submit()),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left:
                        kLoginSaveIconLeft -
                        kLoginSideMargin -
                        kLoginSaveIconTouchPad,
                    bottom: kLoginSaveIconBottom - kLoginSaveIconTouchPad,
                    child: GestureDetector(
                      onTap: () => unawaited(saveCurrent()),
                      behavior: HitTestBehavior.opaque,
                      child: const Padding(
                        padding: EdgeInsets.all(kLoginSaveIconTouchPad),
                        child: CustomPaint(
                          size: Size.square(kLoginSaveIconSize),
                          painter: RoomLoginFloppyPainter(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final body = ColoredBox(
              color: kLoginBodyColor,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      kLoginSideMargin,
                      kLoginBodyTop,
                      kLoginSideMargin,
                      0,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // زر الكيبورد مثل المرجع: «التالي» إذا بعده حقل،
                        // و«تم» بآخر حقل.
                        _loginField(
                          ctrl: userCtrl,
                          hint: 'اسم المستخدم',
                          // الكيبورد ما يطلع لحاله — بس لمن تضغط على الحقل.
                          avatarText: pickedAvatar,
                          onAvatarTap: () => unawaited(pickAvatar()),
                          onArrow: () => unawaited(pickProfile()),
                          action: mode == 'guest'
                              ? TextInputAction.done
                              : TextInputAction.next,
                        ),
                        if (mode != 'guest') ...[
                          const SizedBox(height: kLoginFieldGap),
                          _loginField(
                            ctrl: passCtrl,
                            hint: mode == 'registered'
                                ? 'كلمة مرور الاسم'
                                : 'كلمة مرور الغرفة',
                            obscure: true,
                            action: mode == 'registered'
                                ? TextInputAction.next
                                : TextInputAction.done,
                          ),
                        ],
                        if (mode == 'registered') ...[
                          const SizedBox(height: kLoginFieldGap),
                          // اختياري: بدونه يدخل كاسم مسجل بلا رتبة.
                          _loginField(
                            ctrl: permissionPassCtrl,
                            hint: 'كلمة مرور الغرفة',
                            obscure: true,
                            action: TextInputAction.done,
                          ),
                          _reserveNameLink(ctx),
                        ] else
                          const SizedBox(height: kLoginNoLinkGap),
                        if (hint.isNotEmpty) ...[
                          _loginHintBox(hint),
                          const SizedBox(height: 8),
                        ],
                        bottomRow,
                      ],
                    ),
                  ),
                  // ظل الشريط الوردي على أول القسم الرمادي (مثل المرجع).
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: kLoginHeaderShadowHeight,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: kLoginHeaderShadow,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            // القياسات كلها بالـdp من صور المرجع بنفس التلفون، فخط الجهاز
            // المكبّر ما يكبّرها (مثل صفحة الملف).
            return MediaQuery.withNoTextScaling(
              child: CustomSingleChildLayout(
                delegate: RoomLoginLayoutDelegate(
                  safeTop: mq.viewPadding.top,
                  safeBottom: mq.viewPadding.bottom,
                  keyboard: mq.viewInsets.bottom,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [tabsBar, body],
                  ),
                ),
              ),
            );
          },
        ),
      );
      final result = Navigator.of(
        context,
        rootNavigator: true,
      ).push<bool>(loginRoute);
      routePushed = true;
      final popped = await result;
      // النافذة انسدت (ضغطة برا) وهي بعدها تدخل: نوكف الدخول.
      final c = joinCancel;
      if (joining && c != null && !c.isCompleted) c.complete();
      return popped;
    } finally {
      // A popped route keeps its TextFields mounted during the reverse animation.
      if (routePushed) await loginRoute.completed;
      userCtrl.dispose();
      passCtrl.dispose();
      permissionPassCtrl.dispose();
    }
  }

  /* ═══ نافذة الدخول بالحاسبة (مثل صور 8 لحد 12) ═══
   * عنوان «جمعتنا - الدخول» و✕ أحمر، الشعار، زائر/عضو/مسجل بدوائر،
   * الحقول بعناوينها يسار والأيقونة بمربع يمين (‹ › تبدّلها، والضغط عليها
   * يفتح شبكة الأيقونات داخل النافذة)، «جاهز للاتصال»، وتحت: حفظ وحذف،
   * «شراء اسم» للمسجل، «الغاء» و«الدخول». نفس منطق نافذة الهاتف بالضبط. */
  Widget _desktopLoginBox({
    bool royalEntry = false,
    required String mode,
    required void Function(String) onMode,
    required TextEditingController userCtrl,
    required TextEditingController passCtrl,
    required TextEditingController permissionPassCtrl,
    required String avatar,
    required bool gridOpen,
    required String hint,
    String status = '',
    required VoidCallback onToggleGrid,
    required ValueChanged<String> onPickAvatar,
    required ValueChanged<int> onCycleAvatar,
    required VoidCallback onSavedProfiles,
    required VoidCallback onSave,
    required Future<void> Function() onDelete,
    required VoidCallback onReserveName,
    required VoidCallback onCancel,
    required VoidCallback onSubmit,
  }) {
    const line = Color(0xFFB4B4B4);
    const labelStyle = TextStyle(fontSize: 12.5, color: Color(0xFF222222));

    Widget radio(String value, String label) => InkWell(
      onTap: () => onMode(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            Container(
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFE6E6E6), Color(0xFFFFFFFF)],
                ),
                border: Border.all(color: const Color(0xFF8A8A8A)),
              ),
              alignment: Alignment.center,
              child: mode == value
                  ? Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF111111),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 6),
            Text(label, style: labelStyle),
          ],
        ),
      ),
    );

    Widget field({
      required String label,
      required TextEditingController ctrl,
      required String placeholder,
      bool obscure = false,
      bool savedArrow = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          // مثل الصورة: «اسم المستخدم :» والنقطتين يمين (لازگة بالمربع)،
          // عريض. قبل جانت النقطتين يسار فيطلع الكلام «مقلوب».
          SizedBox(
            width: 98,
            child: Text(
              '$label :',
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.right,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111111),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 26,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFABADB3)),
              ),
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  Expanded(
                    // الكتابة تبدي من اليسار (الاسم والرموز) مثل الصورة،
                    // ويسارها الشريط الرمادي (أزرق لمن تكتب بيه).
                    child: _DeskLoginInput(
                      controller: ctrl,
                      obscure: obscure,
                      placeholder: placeholder,
                      onSubmitted: onSubmit,
                    ),
                  ),
                  if (savedArrow)
                    Tooltip(
                      message: 'الأسماء المحفوظة',
                      child: InkWell(
                        onTap: onSavedProfiles,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            border: Border(left: BorderSide(color: Color(0xFFABADB3))),
                          ),
                          child: const Icon(
                            Icons.arrow_circle_down,
                            size: 19,
                            color: Color(0xFF222222),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    Widget bottomButton(
      String label,
      VoidCallback onTap, {
      Color color = const Color(0xFF222222),
      IconData? icon,
    }) => InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: icon == null
            ? null
            : BoxDecoration(
                color: const Color(0xFFFFD54F),
                borderRadius: BorderRadius.circular(6),
              ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: const Color(0xFF8A5A00)),
              const SizedBox(width: 3),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: icon != null ? const Color(0xFF241900) : color,
              ),
            ),
          ],
        ),
      ),
    );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // العنوان و✕
        Container(
          height: 28,
          padding: const EdgeInsets.only(left: 8, right: 6),
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              // مثل «Lgana - الدخول»: اسم البرنامج يسار و«الدخول» يمينه.
              // السحب من العنوان يحرّك النافذة.
              const Expanded(
                child: DesktopWindowDragArea(
                  child: Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      Text(
                        'جمعتنا الصوتي',
                        style: TextStyle(fontSize: 12, color: Color(0xFF222222)),
                      ),
                      Text(
                        ' - ',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 12, color: Color(0xFF222222)),
                      ),
                      Text(
                        'الدخول',
                        style: TextStyle(fontSize: 12, color: Color(0xFF222222)),
                      ),
                    ],
                  ),
                ),
              ),
              InkWell(
                onTap: onCancel,
                child: Container(
                  width: 22,
                  height: 20,
                  color: const Color(0xFFC42B1C),
                  child: const Icon(Icons.close, size: 15, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        // الشعار
        Container(
          height: 62,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: const BoxDecoration(
            color: Color(0xFFF7F7F7),
            border: Border(
              top: BorderSide(color: line),
              left: BorderSide(color: line),
              right: BorderSide(color: line),
            ),
          ),
          alignment: Alignment.center,
          // مكان شعار «لقانا» بالصور: شعارنا واسم البرنامج بالوردي.
          child: Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              Image.asset(
                'assets/reference_icons/logo256.png',
                height: 46,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
              const SizedBox(width: 8),
              const Text(
                'جمعتنا الصوتي',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFC86A93),
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
        // زائر / عضو / مسجل
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: const BoxDecoration(
            color: Color(0xFFF7F7F7),
            border: Border(
              top: BorderSide(color: line),
              left: BorderSide(color: line),
              right: BorderSide(color: line),
            ),
          ),
          child: Row(
            textDirection: TextDirection.ltr,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              radio('guest', 'زائر'),
              radio('member', 'عضو'),
              radio('registered', 'مسجل'),
            ],
          ),
        ),
        // الحقول والأيقونة
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.fromLTRB(8, 9, 8, 4),
          decoration: const BoxDecoration(
            color: Color(0xFFF7F7F7),
            border: Border(
              top: BorderSide(color: line),
              left: BorderSide(color: line),
              right: BorderSide(color: line),
              bottom: BorderSide(color: line),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                textDirection: TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        field(
                          label: 'اسم المستخدم',
                          ctrl: userCtrl,
                          placeholder: 'الاسم',
                          savedArrow: true,
                        ),
                        if (mode == 'registered') ...[
                          field(
                            label: 'كلمة مرور الاسم',
                            ctrl: passCtrl,
                            placeholder: 'كلمة مرور الاسم',
                            obscure: true,
                          ),
                          field(
                            label: 'كلمة مرور الغرفة',
                            ctrl: permissionPassCtrl,
                            placeholder: 'كلمة مرور الغرفة',
                            obscure: true,
                          ),
                        ] else if (mode == 'member')
                          field(
                            label: 'كلمة مرور الغرفة',
                            ctrl: passCtrl,
                            placeholder: 'كلمة مرور الغرفة',
                            obscure: true,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // مربع الأيقونة: الضغط يفتح الشبكة، و‹ › تبدّل.
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: line),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: onToggleGrid,
                            child: Center(
                              child: SizedBox(
                                width: 32,
                                height: 32,
                                child: avatar.isEmpty
                                    ? Image.asset('assets/room_icons/member_default.png')
                                    : avatarVisual(avatar, size: 32),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          textDirection: TextDirection.ltr,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            InkWell(
                              onTap: () => onCycleAvatar(-1),
                              child: const Icon(
                                Icons.arrow_back_ios_new,
                                size: 15,
                                color: Color(0xFF111111),
                              ),
                            ),
                            const SizedBox(width: 12),
                            InkWell(
                              onTap: () => onCycleAvatar(1),
                              child: const Icon(
                                Icons.arrow_forward_ios,
                                size: 15,
                                color: Color(0xFF111111),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  status.isNotEmpty
                      ? status
                      : hint.isNotEmpty
                      ? hint
                      : 'جاهز للاتصال',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: status.isEmpty && hint.isNotEmpty
                        ? const Color(0xFFC0281C)
                        : const Color(0xFF222222),
                    fontWeight: status.isEmpty && hint.isNotEmpty
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
        // شبكة الأيقونات (صورة 10/11)
        if (gridOpen)
          Container(
            height: 200,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                left: BorderSide(color: line),
                right: BorderSide(color: line),
                bottom: BorderSide(color: line),
              ),
            ),
            // ⚠️ بالحاسبة الشبكة لازم ياخذ نفس المتحكم ويا شريط التمرير —
            // بدونه الشريط يرمي خطأ بكل رسمة والنافذة «تعلك».
            child: Scrollbar(
              controller: _desktopAvatarScroll,
              thumbVisibility: true,
              child: GridView.builder(
                controller: _desktopAvatarScroll,
                padding: const EdgeInsets.all(6),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisExtent: 62,
                ),
                itemCount: kAvatarChoices.length,
                itemBuilder: (context, i) => InkWell(
                  onTap: () => onPickAvatar(kAvatarChoices[i]),
                  child: Container(
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: kAvatarChoices[i] == avatar
                          ? const Color(0xFFCCE8FF)
                          : Colors.transparent,
                    ),
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: avatarVisual(kAvatarChoices[i], size: 42),
                    ),
                  ),
                ),
              ),
            ),
          ),
        // تحت: حفظ وحذف، شراء اسم، الغاء، الدخول
        Container(
          height: 34,
          margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF4F4F4), Color(0xFFDADADA)],
            ),
            border: Border(
              left: BorderSide(color: line),
              right: BorderSide(color: line),
              bottom: BorderSide(color: line),
            ),
          ),
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              const SizedBox(width: 6),
              Tooltip(
                message: 'حفظ',
                child: InkWell(
                  onTap: onSave,
                  child: const Icon(Icons.save, size: 20, color: Color(0xFF222222)),
                ),
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: 'حذف المحفوظ',
                child: InkWell(
                  onTap: () => unawaited(onDelete()),
                  child: const Icon(Icons.delete_outline, size: 20, color: Color(0xFF222222)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: mode == 'registered'
                    ? Center(
                        child: bottomButton(
                          'شراء اسم',
                          onReserveName,
                          color: const Color(0xFF1515D0),
                        ),
                      )
                    : const SizedBox(),
              ),
              bottomButton('الغاء', onCancel),
              const SizedBox(width: 6),
              bottomButton(
                royalEntry ? 'دخول ملكي' : 'الدخول',
                onSubmit,
                icon: royalEntry ? Icons.workspace_premium_rounded : null,
              ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ],
    );

    return MediaQuery.withNoTextScaling(
      child: Center(
        // تنسحب من شريط عنوانها (مثل نوافذ Lgana).
        child: DesktopMovableWindow(
          child: Material(
            color: const Color(0xFFF0F0F0),
            elevation: 10,
            shadowColor: Colors.black54,
            shape: const RoundedRectangleBorder(
              side: BorderSide(color: Color(0xFF8D8D8D)),
            ),
            child: SizedBox(width: 360, child: body),
          ),
        ),
      ),
    );
  }

  Future<String?> _showAvatarPicker(BuildContext parentCtx, String current) =>
      showRoohAvatarPicker(parentCtx, current);

  Future<SavedProfile?> _showProfilesSheet(
    BuildContext parentCtx,
    List<SavedProfile> initial,
  ) async {
    var list = List<SavedProfile>.from(initial);
    return showModalBottomSheet<SavedProfile>(
      context: parentCtx,
      useRootNavigator: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Icon(Icons.bookmark_rounded, color: kPink, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'الأسماء المحفوظة',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: kText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 30),
                  child: Text(
                    'ماكو أسماء محفوظة بعد\n'
                    'اكتب اسمك ودوس زر الحفظ 💾 حتى ينحفظ هنا',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: kTextDim,
                      height: 1.7,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      thickness: 0.6,
                      color: Color(0xFFEEEEEE),
                    ),
                    itemBuilder: (context, i) {
                      final p = list[i];
                      return ListTile(
                        onTap: () => Navigator.of(ctx).pop(p),
                        leading: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color:
                                ((p.isRegistered || p.isMember)
                                        ? kGreen
                                        : kTextFaint)
                                    .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            p.isRegistered
                                ? Icons.verified_rounded
                                : p.isMember
                                ? Icons.person_rounded
                                : Icons.person_outline_rounded,
                            color: (p.isRegistered || p.isMember)
                                ? kGreen
                                : kTextFaint,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: kText,
                          ),
                        ),
                        subtitle: Text(
                          p.isRegistered
                              ? (p.permissionPass.isNotEmpty
                                    ? 'مسجل • ويا صلاحية الغرفة'
                                    : 'مسجل • بلا رتبة خاصة')
                              : p.isMember
                              ? 'عضو • ويا كلمة مرور'
                              : 'زائر',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: (p.isRegistered || p.isMember)
                                ? kGreen
                                : kTextDim,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Color(0xFFEF4444),
                          ),
                          onPressed: () async {
                            await _deleteProfile(p.name);
                            setLocal(() => list.removeAt(i));
                          },
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  /// تبويب بشريط الدخول الوردي (مسجل/عضو/زائر) مثل المرجع: مستطيل بارز
  /// بزوايا 4 وظل ناعم؛ المختار وردي فاتح، والباقي بلون الشريط تقريباً.
  Widget _loginTab({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kLoginTabRadius),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: active ? kLoginTabActiveColors : kLoginTabIdleColors,
            ),
            boxShadow: kLoginTabShadows,
          ),
          // النص بحجمه الطبيعي بالنص (ما ينقص من فوك أو جوه).
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: kLoginTabFontSize,
                fontWeight: FontWeight.w500,
                color: kLoginTabTextColor,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// حقل مربع الدخول مثل المرجع بالضبط: مربع أبيض بإطار #E6E6E6 رفيع،
  /// والكتابة من اليسار. حقل الاسم بس: أيقونة الشخص يسار (تنضغط لتغييرها)
  /// وسهم القائمة الوردي يمين.
  Widget _loginField({
    required TextEditingController ctrl,
    required String hint,
    TextInputAction action = TextInputAction.done,
    bool obscure = false,
    String? avatarText,
    VoidCallback? onAvatarTap,
    VoidCallback? onArrow,
  }) {
    final isNameField = avatarText != null;
    final hasAvatar = avatarText != null && avatarText.isNotEmpty;
    const innerHeight = kLoginFieldHeight - 2;
    return Container(
      constraints: const BoxConstraints(minHeight: kLoginFieldHeight),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: kLoginFieldBorderColor, width: 1),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            if (isNameField)
              GestureDetector(
                onTap: onAvatarTap,
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  height: innerHeight,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: kLoginUserIconInset,
                      right: kLoginUserIconGap,
                    ),
                    child: Center(
                      child: SizedBox.square(
                        dimension: kLoginUserIconSize,
                        child: hasAvatar
                            ? avatarVisual(
                                avatarText,
                                size: kLoginUserIconSize,
                                textStyle: const TextStyle(fontSize: 20),
                              )
                            : Image.asset(
                                'assets/room_icons/member_default.png',
                                width: kLoginUserIconSize,
                                height: kLoginUserIconSize,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                              ),
                      ),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(width: kLoginTextInset),
            Expanded(
              child: TextField(
                controller: ctrl,
                obscureText: obscure,
                textInputAction: action,
                // الكيبورد ما يطلع لحاله — بس لمن تضغط على الحقل.
                autofocus: false,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
                textAlignVertical: TextAlignVertical.center,
                cursorColor: kLoginCursorColor,
                cursorWidth: 2,
                style: const TextStyle(
                  fontSize: kLoginFieldFontSize,
                  color: kLoginFieldTextColor,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: const TextStyle(
                    fontSize: kLoginFieldFontSize,
                    color: kLoginHintColor,
                    fontWeight: FontWeight.w700,
                  ),
                  hintMaxLines: 1,
                  border: InputBorder.none,
                  isCollapsed: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 1),
                ),
              ),
            ),
            if (onArrow != null)
              GestureDetector(
                onTap: onArrow,
                behavior: HitTestBehavior.opaque,
                child: const SizedBox(
                  height: innerHeight,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: kLoginChevronGap,
                      right: kLoginChevronInset,
                    ),
                    child: Center(
                      child: CustomPaint(
                        size: Size.square(kLoginChevronSize),
                        painter: RoomLoginChevronPainter(),
                      ),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(width: kLoginTextInset),
          ],
        ),
      ),
    );
  }

  /// زر رمادي مثل المرجع (103×39 بظل خفيف تحته).
  Widget _loginButton({
    required String label,
    required Color color,
    required FontWeight weight,
    required VoidCallback onTap,
    Color? backgroundColor,
    IconData? icon,
  }) {
    return Container(
      width: kLoginButtonWidth,
      height: kLoginButtonHeight,
      decoration: BoxDecoration(
        color: backgroundColor ?? kLoginButtonColor,
        borderRadius: const BorderRadius.all(Radius.circular(kLoginButtonRadius)),
        boxShadow: kLoginButtonShadows,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(
            Radius.circular(kLoginButtonRadius),
          ),
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxHeight: double.infinity,
            child: icon == null
                ? Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: kLoginButtonFontSize,
                      fontWeight: weight,
                      color: color,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 15, color: color),
                      const SizedBox(width: 3),
                      Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: kLoginButtonFontSize,
                          fontWeight: weight,
                          color: color,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// «احجز اسمك» أزرق عريض يسار، بنص الفراغ بين آخر حقل والأزرار.
  Widget _reserveNameLink(BuildContext ctx) {
    return SizedBox(
      height: kLoginLinkAreaHeight,
      child: OverflowBox(
        minWidth: 0,
        minHeight: 0,
        maxHeight: double.infinity,
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: kLoginLinkInset),
          child: GestureDetector(
            onTap: () => unawaited(
              showRefNotice(ctx, 'لحجز اسمك (اسم مسجل) تواصل ويا الدعم الفني'),
            ),
            behavior: HitTestBehavior.opaque,
            child: const Text(
              'احجز اسمك',
              maxLines: 1,
              style: TextStyle(
                color: kLoginLinkColor,
                fontSize: kLoginLinkFontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// سطر تنبيه صغير (اسم ناقص، انحفظ …) فوك الأزرار.
  Widget _loginHintBox(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.4),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          color: Color(0xFFB91C1C),
          height: 1.35,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (roohDesktop) return _desktopExplore();
    if (_country != null) {
      return GestureDetector(onHorizontalDragStart:(_)=>_swipeDistance=0,onHorizontalDragUpdate:(d)=>_swipeDistance+=d.delta.dx,onHorizontalDragEnd:_finishSwipe,child:_RoomsScreen(
        client: widget.client,
        country: _country!,
        onBack: _goToCountries,
        onEnter: _enter,
        onToggleFav: () => unawaited(_reloadFavorites()),
        tab: _tab,
        onTabChange: (tab) {
          if (tab == 0) {
            _goToCountries();
          } else {
            _selectExploreTab(tab);
          }
        },
        searchOpen: _searchOpen,
        searchCtrl: _searchCtrl,
      ));
    }

    final Widget body;
    if (_tab == 1) {
      body = _FavoritesView(
        favorites: _liveFavorites(),
        loading: _loadingFav,
        onEnter: _enter,
        onRemove: (room) async {
          await toggleFavoriteRoom(widget.client, room);
          await _reloadFavorites();
        },
      );
    } else if (_tab == 3) {
      body = _MoreView(
        client: widget.client,
        onOpenConsole: widget.onOpenConsole,
        onOpenSalesRoom: () => unawaited(_openSalesRoom()),
        onReload: () {
          setState(() => _tab = 0);
          widget.client.countries = [];
          unawaited(widget.client.loadCountries());
        },
      );
    } else if (_tab == 2 && _searchOpen) {
      body = _SearchRoomsView(
        rooms: _allRoomsCache,
        query: _searchCtrl.text,
        loading: _loadingAllRooms,
        client: widget.client,
        onEnter: _enter,
        onToggleFav: () => unawaited(_reloadFavorites()),
      );
    } else {
      body = _CountriesView(
        client: widget.client,
        search: '',
        onPick: _openCountry,
      );
    }

    int totalRooms = 0;
    int totalUsers = 0;
    for (final c in widget.client.countries) {
      if (isFeaturedRoomsCategory(c)) continue;
      totalRooms += (c['rooms'] ?? 0) as int;
      totalUsers += (c['people'] ?? 0) as int;
    }

    // أول فتح: طبقة غامقة «يرجى الانتظار — جاري تحميل قائمة الغرف» مثل
    // المرجع، وتختفي لحالها أول ما توصل القائمة.
    final firstLoad =
        widget.client.loadingList && widget.client.countries.isEmpty;
    return Stack(
      children: [
        _exploreColumn(body, totalRooms, totalUsers, firstLoad),
        if (firstLoad) const Positioned.fill(child: _FirstLoadOverlay()),
      ],
    );
  }

  /* ═══════════════ نسخة الحاسبة: قائمة الغرف ═══════════════
   * مثل صور «نسخة لابتوب»: فوك (الدول، المفضلة، البحث، القائمة)، الدول
   * يسار والغرف يمين بنفس الشاشة، وتحت عدد المستخدمين والغرف. الدخول
   * نفس نافذة الدخول مالت الهاتف. */
  final GlobalKey _desktopMenuKey = GlobalKey();

  /// شريط التمرير ظاهر دائماً بقائمتي الدول والغرف (مثل الصور 3 و5–12).
  /// ⚠️ كل قائمة إلها متحكم واحد مشترك ويا شريطها (بدونه يرمي خطأ).
  final ScrollController _deskCountryScroll = ScrollController();
  final ScrollController _deskRoomScroll = ScrollController();
  final ScrollController _desktopAvatarScroll = ScrollController();

  /// أول تشغيل بالحاسبة: شاشة «English / العربية» (الصورة 1) قبل كلشي.
  bool? _desktopLangChosen;

  Future<void> _loadDesktopLanguageChoice() async {
    var chosen = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      chosen = prefs.getString('ui.language') != null;
    } catch (_) {}
    if (mounted) setState(() => _desktopLangChosen = chosen);
  }

  Future<void> _chooseDesktopLanguage(bool english) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ui.language', english ? 'English' : 'العربية');
    } catch (_) {}
    applyRoohLanguage(english ? kRoohLangEnglish : kRoohLangArabic);
    if (mounted) setState(() => _desktopLangChosen = true);
  }

  Widget _desktopLanguageScreen() {
    Widget button(String label, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Container(
        width: 150,
        height: 28,
        alignment: Alignment.center,
        color: const Color(0xFFEDEDED),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
        ),
      ),
    );
    return ColoredBox(
      color: const Color(0xFFF3F3F3),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            button('English', () => unawaited(_chooseDesktopLanguage(true))),
            const SizedBox(width: 10),
            button('العربية', () => unawaited(_chooseDesktopLanguage(false))),
          ],
        ),
      ),
    );
  }

  /// شاشة التحميل (الصورة 2): الشعار الكبير و«جاري التحميل ...».
  Widget _desktopLoadingScreen() => ColoredBox(
    color: const Color(0xFFF3F3F3),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 190,
            height: 190,
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Color(0xFFFFFFFF), Color(0xFFD5D5D5)],
              ),
              boxShadow: [
                BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 3)),
              ],
            ),
            // الصورة 2: شعار البرنامج (الوردي بالمايك) بنص الدائرة.
            child: Image.asset(
              'assets/reference_icons/logo256.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'جاري التحميل ...',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF444444),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _desktopExplore() {
    final client = widget.client;
    final countries = client.countries;
    if (_desktopLangChosen == null) {
      unawaited(_loadDesktopLanguageChoice());
      _desktopLangChosen = true; // مؤقتاً لحد ما يرجع الجواب
    }
    if (_desktopLangChosen == false) return _desktopLanguageScreen();
    if (client.loadingList && countries.isEmpty) return _desktopLoadingScreen();
    // أول ما توصل الدول: نفتح أول وحدة (الغرف المميزة) يمين.
    if (_country == null && _tab == 0 && !_searchOpen && countries.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _country != null || _tab != 0 || _searchOpen) return;
        final list = widget.client.countries;
        if (list.isNotEmpty) _openCountry(list.first);
      });
    }
    int totalRooms = 0;
    int totalUsers = 0;
    for (final c in countries) {
      if (isFeaturedRoomsCategory(c)) continue;
      totalRooms += (c['rooms'] ?? 0) as int;
      totalUsers += (c['people'] ?? 0) as int;
    }
    final firstLoad = client.loadingList && countries.isEmpty;

    Widget roomsList(List<Map<String, dynamic>> list, String emptyText) =>
        list.isEmpty
        ? _empty(emptyText)
        : ClassicScrollbar(
            controller: _deskRoomScroll,
            child: ListView.builder(
              controller: _deskRoomScroll,
              padding: EdgeInsets.zero,
              itemCount: list.length,
              itemBuilder: (context, i) => _DesktopRoomTile(
                data: list[i],
                isFav: client.isFavorite(list[i]['id'].toString()),
                onStar: () async {
                  await toggleFavoriteRoom(client, list[i]);
                  await _reloadFavorites();
                },
                onTap: () => _enter(list[i]),
              ),
            ),
          );

    final Widget right;
    if (_tab == 1) {
      right = _loadingFav
          ? const Center(child: CircularProgressIndicator())
          : roomsList(_liveFavorites(), 'ماكو غرف بالمفضلة بعد');
    } else if (_searchOpen && _searchCtrl.text.trim().isNotEmpty) {
      final q = _searchCtrl.text.trim();
      final found = _allRoomsCache.where((r) {
        final name = (r['name'] ?? '').toString();
        final country = (r['countryName'] ?? '').toString();
        return _matchesQuery(name, q) || _matchesQuery(country, q);
      }).toList();
      right = _loadingAllRooms && _allRoomsCache.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : roomsList(found, 'ماكو غرفة بهذا الاسم');
    } else if (_country != null) {
      final list = roomsForExploreCategory(client.rooms, _country!);
      right = client.loadingList && list.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : roomsList(list, client.listError ?? 'ماكو غرف بهذي الدولة بعد');
    } else {
      right = const SizedBox.expand();
    }

    final selectedCode = (_country?['code'] ?? '').toString();
    final Widget left = countries.isEmpty
        ? (firstLoad
              ? const ColoredBox(color: Colors.white)
              : _errorOrEmpty(
                  client.listError,
                  onRetry: () => unawaited(client.loadCountries()),
                ))
        : Container(
            color: Colors.white,
            child: ClassicScrollbar(
              controller: _deskCountryScroll,
              child: ListView.builder(
              controller: _deskCountryScroll,
              padding: EdgeInsets.zero,
              itemCount: countries.length,
              itemBuilder: (context, i) {
                final country = countries[i];
                final code = (country['code'] ?? '').toString();
                return _DesktopCountryTile(
                  data: country,
                  selected: _tab == 0 && !_searchOpen && code == selectedCode,
                  onTap: () {
                    setState(() {
                      _searchOpen = false;
                      _searchCtrl.clear();
                    });
                    _openCountry(country);
                  },
                );
              },
            ),
            ),
          );

    return Stack(
      children: [
        Column(
          children: [
            _desktopExploreToolbar(),
            // مثل الصورة بالضبط: القائمتين بمربع واحد ملزوگات، بينهن خط واحد
            // بس — بلا فراغات بيناتهن ولا فوكهن. حوالين المربع 6 رمادي.
            Expanded(
              child: Container(
                color: const Color(0xFFE5E7E6),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFA0A0A4)),
                  ),
                  child: Row(
                    textDirection: TextDirection.ltr,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_tab != 1 && !(_searchOpen && _searchCtrl.text.trim().isNotEmpty)) ...[
                        SizedBox(width: 278, child: left),
                        const ColoredBox(
                          color: Color(0xFFA0A0A4),
                          child: SizedBox(width: 1),
                        ),
                      ],
                      Expanded(child: right),
                    ],
                  ),
                ),
              ),
            ),
            _desktopStatsBar(totalUsers, totalRooms),
          ],
        ),
        if (firstLoad) const Positioned.fill(child: _FirstLoadOverlay()),
      ],
    );
  }

  /// الشريط اللي تحت (الصورة 3): يسار، 👥 «2668 مستخدم» و🗨 «211 غرفة».
  Widget _desktopStatsBar(int users, int rooms) {
    const style = TextStyle(fontSize: 11.5, color: Color(0xFF333333));
    return Container(
      height: 25,
      color: const Color(0xFFE5E7E6),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          Image.asset('assets/room_icons/users_gray.png', width: 22, height: 22),
          const SizedBox(width: 6),
          Text('مستخدم $users', textDirection: TextDirection.rtl, style: style),
          const SizedBox(width: 26),
          Image.asset('assets/room_icons/rooms_gray.png', width: 22, height: 22),
          const SizedBox(width: 6),
          Text('غرفة $rooms', textDirection: TextDirection.rtl, style: style),
        ],
      ),
    );
  }

  Widget _desktopExploreToolbar() {
    Widget tool(String tooltip, Widget icon, VoidCallback onTap, {bool active = false}) =>
        Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              child: icon,
            ),
          ),
        );
    return Container(
      color: const Color(0xFFE5E7E6),
      height: 42,
      padding: const EdgeInsets.only(left: 12, right: 8),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          tool(
            'الدول',
            Opacity(
              opacity: _tab == 1 ? 0.35 : 1,
              // الدبوس مثل الصورة: أزرق فاتح بحافة رمادية غامقة.
              child: const SizedBox(
                width: 32,
                height: 32,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(Icons.location_on, size: 34, color: Color(0xFF3F5566)),
                    Padding(
                      padding: EdgeInsets.only(bottom: 3),
                      child: Icon(Icons.location_on, size: 26, color: Color(0xFF8DBCE0)),
                    ),
                  ],
                ),
              ),
            ),
            () {
              setState(() {
                _tab = 0;
                _searchOpen = false;
                _searchCtrl.clear();
              });
              unawaited(widget.client.loadCountries());
            },
            active: _tab == 0 && !_searchOpen,
          ),
          tool(
            'المفضلة',
            Opacity(
              opacity: _tab == 1 ? 1 : 0.45,
              child: Image.asset('assets/reference_icons/fav1.png', width: 30, height: 30),
            ),
            () => _selectExploreTab(1),
            active: _tab == 1,
          ),
          Container(
            width: 1,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: const Color(0xFFB9B9B9),
          ),
          SizedBox(
            width: 255,
            height: 30,
            // اتجاه الحقل يسار→يمين حتى العدسة تطلع آخره يمين (مثل الصورة).
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
              controller: _searchCtrl,
              onChanged: (value) {
                setState(() {
                  _searchOpen = value.trim().isNotEmpty;
                  if (_searchOpen) _tab = 2;
                  if (!_searchOpen && _tab == 2) _tab = 0;
                });
                if (value.trim().isNotEmpty) unawaited(_ensureAllRoomsLoaded());
              },
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 26),
                prefixIcon: null,
                suffixIcon: _searchCtrl.text.isEmpty
                    ? const Icon(Icons.search, size: 20, color: Color(0xFF222222))
                    : InkWell(
                        onTap: () => setState(() {
                          _searchCtrl.clear();
                          _searchOpen = false;
                          if (_tab == 2) _tab = 0;
                        }),
                        child: const Icon(Icons.close_rounded, size: 18),
                      ),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFB5B5B5)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFB5B5B5)),
                ),
              ),
            ),
            ),
          ),
          const Spacer(),
          Container(
            width: 1,
            height: 28,
            margin: const EdgeInsets.only(right: 6),
            color: const Color(0xFFB9B9B9),
          ),
          KeyedSubtree(
            key: _desktopMenuKey,
            child: tool(
              'القائمة',
              Image.asset(
                'assets/reference_icons/menu.png',
                width: 30,
                height: 30,
                filterQuality: FilterQuality.medium,
              ),
              () => unawaited(_desktopExploreMenu()),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _desktopExploreMenu() async {
    final menuContext = _desktopMenuKey.currentContext;
    final value = await showRefMenu<String>(
      context,
      anchorRect: menuContext == null ? null : refGlobalRectOf(menuContext),
      align: RefMenuAlign.end,
      entries: const [
        // «Language ▸» تفتح اللغات يمينها والقائمة تبقى (مثل الصورة 20).
        RefMenuEntry(
          'language',
          'Language',
          submenu: [
            RefMenuEntry('lang:ar', 'العربية'),
            RefMenuEntry('lang:en', 'English'),
          ],
        ),
        RefMenuEntry('buy', 'شراء خدمة'),
        RefMenuEntry('reload', 'اعادة تحميل الغرف'),
        RefMenuEntry('sales', 'غرفة المبيعات'),
        RefMenuEntry('about', 'معلومات'),
        RefMenuEntry('settings', 'الاعدادات'),
        RefMenuEntry('console', 'لوحة التحكم'),
      ],
    );
    if (!mounted || value == null) return;
    if (value == 'lang:ar' || value == 'lang:en') {
      await _chooseDesktopLanguage(value == 'lang:en');
      return;
    }
    switch (value) {
      case 'language':
        // نرجع ناخذ مكان الزر بعد الانتظار (مو السياق القديم)، وبس إذا
        // الزر بعده موجود (فحص mounted على سياقه هو).
        final langAnchor = _desktopMenuKey.currentContext;
        Rect? langRect;
        if (langAnchor != null && langAnchor.mounted) {
          langRect = refGlobalRectOf(langAnchor);
        }
        final lang = await showRefMenu<String>(
          context,
          anchorRect: langRect,
          align: RefMenuAlign.end,
          entries: const [
            RefMenuEntry('ar', 'العربية'),
            RefMenuEntry('en', 'English'),
          ],
        );
        if (lang != null && mounted) {
          await _chooseDesktopLanguage(lang == 'en');
        }
        break;
      case 'buy':
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الخدمة غير متاحة حالياً')),
        );
        break;
      case 'reload':
        setState(() {
          _tab = 0;
          _country = null;
          _searchOpen = false;
          _searchCtrl.clear();
        });
        widget.client.countries = [];
        unawaited(widget.client.loadCountries());
        break;
      case 'sales':
        unawaited(_openSalesRoom());
        break;
      case 'settings':
        await Navigator.of(context).push<void>(
          roohPageRoute<void>(
            builder: (_) => AppSettingsScreen(
              onSaved: (color, _) =>
                  widget.client.updatePublicProfile(textColor: color),
            ),
          ),
        );
        break;
      case 'console':
        widget.onOpenConsole?.call();
        break;
      case 'about':
        if (roohDesktop) {
          await showDesktopAbout(context);
          break;
        }
        await Navigator.of(context).push<void>(
          roohPageRoute<void>(builder: (_) => const AboutScreen()),
        );
        break;
    }
  }

  Widget _exploreColumn(
    Widget body,
    int totalRooms,
    int totalUsers,
    bool firstLoad,
  ) {
    return Column(
      children: [
        const _WevoHeader(),

        if (_searchOpen && _tab != 3)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              onChanged: (_) {
                setState(() {});
                unawaited(_ensureAllRoomsLoaded());
              },
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: 'دوّر على غرفة…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 4,
                  horizontal: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

        Expanded(
          // «سحب تنقل بين … المزيد والمفضلة يمين ويسار» (v6.58.91).
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => _swipeDistance=0,
            onHorizontalDragUpdate: (d) => _swipeDistance+=d.delta.dx,
            onHorizontalDragEnd: _finishSwipe,
            child: body,
          ),
        ),

        _StatsBar(rooms: totalRooms, users: totalUsers, unknown: firstLoad),

        _BottomBar(
          tab: _tab,
          searchOpen: _searchOpen,
          onTab: _selectExploreTab,
        ),
      ],
    );
  }

  void _selectExploreTab(int t) {
    setState(() {
      _country = null;
      _tab = t;
      if (t == 2) _searchOpen = true;
      if (t != 2) _searchOpen = false;
    });
    _setStep(0);
    if (t == 3) _salesLookup = _loadSalesRoom();
    if (t == 1) unawaited(_reloadFavorites());
    if (t == 2) unawaited(_ensureAllRoomsLoaded());
  }

  /// السحب: الغرف ← المفضلة ← المزيد بنفس ترتيب الشريط (البحث بالزر بس،
  /// حتى ما يطلع الكيبورد من سحبة). بالعربي الشريط من اليمين لليسار، فسحب
  /// الإصبع لليمين = التبويب اللي بعده (يساره).
  double _swipeDistance = 0;
  void _finishSwipe(DragEndDetails d) {
    final speed = d.primaryVelocity ?? 0;
    if (_swipeDistance.abs() >= 48 || speed.abs() >= 300) {
      _swipeTab(speed.abs() >= 300 ? speed : _swipeDistance.sign * 300);
    }
    _swipeDistance = 0;
  }
  void _swipeTab(double velocity) {
    if (velocity.abs() < 300) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final forward = rtl ? velocity > 0 : velocity < 0;
    final next = (_tab + (forward ? 1 : -1)).clamp(0,3).toInt();
    if (next == _tab) return;
    _selectExploreTab(next);
  }
}

/* ═══════════════════════ طبقة التحميل الأولى ═══════════════════════ */

class _FirstLoadOverlay extends StatefulWidget {
  const _FirstLoadOverlay();

  @override
  State<_FirstLoadOverlay> createState() => _FirstLoadOverlayState();
}

class _FirstLoadOverlayState extends State<_FirstLoadOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 18,
      fontWeight: FontWeight.w700,
    );
    return AbsorbPointer(
      child: ColoredBox(
        color: const Color(0xB3000000),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // نقطتين وحدة تكبر والثانية تصغر بالتناوب مثل المرجع.
              AnimatedBuilder(
                animation: _dots,
                builder: (_, _) {
                  final first = _dots.value < 0.5;
                  Widget dot(bool big) => Container(
                    width: big ? 7 : 3.5,
                    height: big ? 7 : 3.5,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  );
                  return SizedBox(
                    height: 10,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      textDirection: TextDirection.ltr,
                      children: [dot(first), dot(!first)],
                    ),
                  );
                },
              ),
              const SizedBox(height: 32),
              const Text('يرجى الانتظار', style: style),
              const SizedBox(height: 8),
              const Text('جاري تحميل قائمة الغرف', style: style),
            ],
          ),
        ),
      ),
    );
  }
}

/* ═══════════════════════ الهيدر WEVO ═══════════════════════ */

class _WevoHeader extends StatelessWidget {
  const _WevoHeader();

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final topPadding = MediaQuery.viewPaddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: Container(
        width: double.infinity,
        color: kPink,
        padding: EdgeInsets.only(top: topPadding + 7, bottom: 7),
        child: const Center(
          child: Text(
            'جمعتنا الصوتي',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}

/* ═══════════════════════ شريط الإحصائيات ═══════════════════════ */

class _StatsBar extends StatelessWidget {
  const _StatsBar({
    required this.rooms,
    required this.users,
    this.unknown = false,
  });
  final int rooms;
  final int users;
  final bool unknown;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    // مثل المرجع: يبدأ من اليمين، أيقونة ثم الرقم عريض ثم الكلمة، بدون خط
    // فاصل. الرقم والكلمة نفس الحجم ونفس الرمادي مثل لقانا (قبل جان الرقم
    // أكبر وأغمق).
    const valueStyle = TextStyle(
      fontSize: exploreStatValueFontSize,
      fontWeight: FontWeight.w800,
      color: Color(exploreStatsBarColorArgb),
      height: 1.1,
    );
    const labelStyle = TextStyle(
      fontSize: exploreStatLabelFontSize,
      fontWeight: FontWeight.w600,
      color: Color(exploreStatsBarColorArgb),
      height: 1.1,
    );
    return Container(
      color: kStatsBg,
      constraints: const BoxConstraints(minHeight: 30),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          Image.asset(
            'assets/room_icons/users_gray.png',
            width: 20,
            height: 20,
          ),
          const SizedBox(width: 5),
          Text(unknown ? '---' : '$users', style: valueStyle),
          if (!unknown) ...[
            const SizedBox(width: 4),
            const Text('مستخدم', style: labelStyle),
          ] else
            const Spacer(),
          const SizedBox(width: 9),
          Image.asset(
            'assets/room_icons/rooms_gray.png',
            width: 20,
            height: 20,
          ),
          const SizedBox(width: 5),
          Text(unknown ? '---' : '$rooms', style: valueStyle),
          if (!unknown) ...[
            const SizedBox(width: 4),
            const Text('غرفة', style: labelStyle),
          ] else
            const Spacer(),
        ],
      ),
    );
  }
}

/* ═══════════════════════ الشريط السفلي ═══════════════════════ */

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tab,
    required this.searchOpen,
    required this.onTab,
  });

  final int tab;
  final bool searchOpen;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: Container(
        color: kPink,
        child: SafeArea(
          top: false,
          child: SizedBox(
            // المرجع أطول ×1.17 والكلام أكبر ×1.2.
            height: 63,
            child: Row(
              children: [
                _item(0, 'bottom_rooms.png', 'الغرف'),
                _item(1, 'bottom_favorites.png', 'المفضلة'),
                _item(2, 'bottom_search.png', 'بحث'),
                _item(3, 'bottom_more.png', 'المزيد'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int index, String icon, String label) {
    final active = tab == index || (index == 2 && searchOpen);
    return Expanded(
      child: InkWell(
        onTap: () => onTab(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: active ? 1 : 0.72,
              child: Image.asset(
                'assets/room_icons/$icon',
                width: exploreBottomNavIconSize,
                height: exploreBottomNavIconSize,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ═══════════════════════ شاشة الدول ═══════════════════════ */

class _CountriesView extends StatelessWidget {
  const _CountriesView({
    required this.client,
    required this.search,
    required this.onPick,
  });

  final VoiceClient client;
  final String search;
  final void Function(Map<String, dynamic>) onPick;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final all = client.countries;
    if (client.loadingList && all.isEmpty) {
      return const ColoredBox(color: Colors.white);
    }
    if (all.isEmpty) {
      return RefreshIndicator(
        onRefresh: client.loadCountries,
        child: ListView(
          children: [
            const SizedBox(height: 80),
            _errorOrEmpty(
              client.listError,
              onRetry: () => unawaited(client.loadCountries()),
            ),
          ],
        ),
      );
    }
    final q = search.trim();
    final list = q.isEmpty
        ? all
        : all.where((x) {
            final name = (x['name'] ?? '').toString();
            final code = (x['code'] ?? '').toString();
            return _matchesQuery(name, q) || _matchesQuery(code, q);
          }).toList();

    return RefreshIndicator(
      onRefresh: client.loadCountries,
      child: Container(
        color: Colors.white,
        child: list.isEmpty
            ? _empty('ماكو نتائج')
            : ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(
                  height: 1,
                  thickness: 0.8,
                  color: Color(0xFFD3D3D3),
                ),
                itemBuilder: (context, i) =>
                    _CountryRow(data: list[i], onTap: () => onPick(list[i])),
              ),
      ),
    );
  }
}

/* ═══════════════════════ البحث عن غرف ═══════════════════════ */

class _SearchRoomsView extends StatelessWidget {
  const _SearchRoomsView({
    required this.rooms,
    required this.query,
    required this.loading,
    required this.client,
    required this.onEnter,
    required this.onToggleFav,
  });

  final List<Map<String, dynamic>> rooms;
  final String query;
  final bool loading;
  final VoiceClient client;
  final Future<void> Function(Map<String, dynamic>) onEnter;
  final VoidCallback onToggleFav;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (loading && rooms.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text(
              'نجيب الغرف…',
              style: TextStyle(fontSize: 12.5, color: kTextDim),
            ),
          ],
        ),
      );
    }

    final q = query.trim();
    final list = q.isEmpty
        ? rooms
        : rooms.where((r) {
            final name = (r['name'] ?? '').toString();
            final country = (r['countryName'] ?? '').toString();
            return _matchesQuery(name, q) || _matchesQuery(country, q);
          }).toList();

    if (list.isEmpty) {
      return _empty(
        q.isEmpty
            ? 'اكتب اسم الغرفة…\nراح نطلّعلك نتائج من كل الدول'
            : 'ماكو غرفة بهذا الاسم',
      );
    }

    return Container(
      color: Colors.white,
      child: ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox.shrink(),
        itemBuilder: (context, i) {
          final room = list[i];
          return _RoomRow(
            data: room,
            isFav: client.isFavorite(room['id'].toString()),
            onStar: () async {
              await toggleFavoriteRoom(client, room);
              onToggleFav();
            },
            onTap: () => onEnter(room),
          );
        },
      ),
    );
  }
}

/* ═══════════════════════ شاشة الغرف ═══════════════════════ */

class _RoomsScreen extends StatelessWidget {
  const _RoomsScreen({
    required this.client,
    required this.country,
    required this.onBack,
    required this.onEnter,
    required this.onToggleFav,
    required this.tab,
    required this.onTabChange,
    required this.searchOpen,
    required this.searchCtrl,
  });

  final VoiceClient client;
  final Map<String, dynamic> country;
  final VoidCallback onBack;
  final Future<void> Function(Map<String, dynamic>) onEnter;
  final VoidCallback onToggleFav;
  final int tab;
  final ValueChanged<int> onTabChange;
  final bool searchOpen;
  final TextEditingController searchCtrl;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final list = roomsForExploreCategory(client.rooms, country);

    int totalRooms = 0;
    int totalUsers = 0;
    for (final c in client.countries) {
      if (isFeaturedRoomsCategory(c)) continue;
      totalRooms += (c['rooms'] ?? 0) as int;
      totalUsers += (c['people'] ?? 0) as int;
    }

    return Column(
      children: [
        const _WevoHeader(),

        Expanded(
          child: Container(
            color: Colors.white,
            child: client.loadingList && list.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () =>
                        client.loadRooms(country['code'].toString()),
                    child: list.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 70),
                              _empty(
                                client.listError ?? 'ماكو غرف بهذي الدولة بعد',
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: EdgeInsets.zero,
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const SizedBox.shrink(),
                            itemBuilder: (context, i) => _RoomRow(
                              data: list[i],
                              isFav: client.isFavorite(
                                list[i]['id'].toString(),
                              ),
                              onStar: () async {
                                await toggleFavoriteRoom(client, list[i]);
                                onToggleFav();
                              },
                              onTap: () => onEnter(list[i]),
                            ),
                          ),
                  ),
          ),
        ),

        _StatsBar(rooms: totalRooms, users: totalUsers),

        _BottomBar(tab: 0, searchOpen: false, onTab: onTabChange),
      ],
    );
  }
}

/* ═══════════════════════════════════════════════════════════════
 *  صف المفضلة — مطابق تماماً لصف الغرفة
 * ═══════════════════════════════════════════════════════════════
 *
 *  ⚠️ **الإصلاح الجذري:**
 *
 *  المشكلة: في النسخة السابقة، العمود كان:
 *
 *      Column(crossAxisAlignment: CrossAxisAlignment.end, ...)
 *
 *  والتطبيق RTL — يعني `end` في RTL = **يسار**. فالنص كان يتزحلق
 *  لليسار داخل مساحته، فيبدو كأن ترتيب الصف معكوس.
 *
 *  الحل: استبدلناها بـ `CrossAxisAlignment.stretch` — يخلي الـText
 *  ياخذ كامل عرض المساحة، و `textAlign: TextAlign.right` +
 *  `textDirection: TextDirection.rtl` تخلي النص يبدأ من اليمين
 *  تماماً مثل صف الغرفة.
 *
 *  الترتيب من اليمين لليسار:
 *    [دائرة] [اسم الغرفة] [النجمة] [العدد]
 */
class _FavoritesView extends StatelessWidget {
  const _FavoritesView({
    required this.favorites,
    required this.loading,
    required this.onEnter,
    required this.onRemove,
  });

  final List<Map<String, dynamic>> favorites;
  final bool loading;
  final Future<void> Function(Map<String, dynamic>) onEnter;
  final Future<void> Function(Map<String, dynamic>) onRemove;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (favorites.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.favorite_border_rounded, size: 44, color: kTextFaint),
              SizedBox(height: 12),
              Text(
                'ماكو غرف بالمفضلة بعد',
                style: TextStyle(fontSize: 13, color: kTextDim),
              ),
              SizedBox(height: 6),
              Text(
                'دوس على النجمة ⭐ جنب أي غرفة',
                style: TextStyle(fontSize: 11.5, color: kTextFaint),
              ),
            ],
          ),
        ),
      );
    }
    // نفس صف قائمة الغرف بالضبط (الأيقونة، الاسم، النجمة، العدد).
    return Container(
      color: Colors.white,
      child: ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: favorites.length,
        itemBuilder: (context, i) {
          final r = favorites[i];
          return _RoomRow(
            data: r,
            isFav: true,
            onTap: () => unawaited(onEnter(r)),
            onStar: () => unawaited(onRemove(r)),
          );
        },
      ),
    );
  }
}

/* ═══════════════════════ المزيد ═══════════════════════ */

class _MoreView extends StatelessWidget {
  const _MoreView({
    required this.client,
    this.onOpenConsole,
    this.onReload,
    this.onOpenSalesRoom,
  });
  final VoiceClient client;
  final VoidCallback? onOpenConsole;
  final VoidCallback? onReload;

  /// «غرفة المبيعات»: الزر ثابت هنا، والغرفة يحددها الدعم الفني من لوحته.
  final VoidCallback? onOpenSalesRoom;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    // نفس قائمة المرجع وترتيبها، و«لوحة التحكم» تبقى بأولها.
    // «عنوان السيرفر» انشال.
    final actions = <String>[
      'لوحة التحكم',
      'الاعدادات',
      'غرفة المبيعات',
      'شراء خدمة',
      'خدمة العملاء',
      'اعادة تحميل القائمة',
      'عن البرنامج',
    ];
    return Container(
      color: Colors.white,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(70, 4, 70, 18),
        itemCount: actions.length,
        separatorBuilder: (_, _) => const Divider(
          height: 1,
          thickness: 0.9,
          color: Color(0xFFE3E3E3),
        ),
        itemBuilder: (context, index) => SizedBox(
          height: exploreMoreOptionHeight,
          child: InkWell(
            onTap: () async {
              switch (actions[index]) {
                case 'لوحة التحكم':
                  onOpenConsole?.call();
                  break;
                case 'الاعدادات':
                  await Navigator.of(context).push<void>(
                    roohPageRoute<void>(
                      builder: (_) => AppSettingsScreen(
                        onSaved: (color, _) =>
                            client.updatePublicProfile(textColor: color),
                      ),
                    ),
                  );
                  break;
                case 'غرفة المبيعات':
                  onOpenSalesRoom?.call();
                  break;
                case 'شراء خدمة':
                case 'خدمة العملاء':
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('الخدمة غير متاحة حالياً')),
                  );
                  break;
                case 'اعادة تحميل القائمة':
                  // يرجع لقائمة الغرف ويعيد تحميلها (تطلع طبقة الانتظار).
                  onReload?.call();
                  break;
                case 'عن البرنامج':
                  if (roohDesktop) {
                    await showDesktopAbout(context);
                    break;
                  }
                  await Navigator.of(context).push<void>(
                    roohPageRoute<void>(builder: (_) => const AboutScreen()),
                  );
                  break;
              }
            },
            child: Center(
              child: Text(
                actions[index],
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: exploreMoreOptionFontSize,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF292929),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ═══════════════════════ صف دولة ═══════════════════════ */

class _CountryRow extends StatelessWidget {
  const _CountryRow({required this.data, required this.onTap});
  final Map<String, dynamic> data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final people = (data['people'] ?? 0) as int;
    final rooms = (data['rooms'] ?? 0) as int;
    final code = (data['code'] ?? '').toString();
    final name = (data['name'] ?? '').toString();
    final flag = (data['flag'] ?? '🌍').toString();
    final featuredCategory = isFeaturedRoomsCategory(data);

    // «ضبطلي رقم مستخدم وغرفة ارقام نفس لقانا — لون وحجم»: قست صورتك
    // وصورة لقانا بنفس التلفون: الرقم والكلمة بلقانا نفس الحجم ونفس الرمادي
    // (#878787)، عندنا الرقم جان أكبر وأغمق. والصف بلقانا أطول (56).
    const valueStyle = TextStyle(
      fontSize: exploreStatValueFontSize,
      fontWeight: FontWeight.w800,
      color: Color(exploreStatColorArgb),
      height: 1.1,
    );
    const labelStyle = TextStyle(
      fontSize: exploreStatLabelFontSize,
      fontWeight: FontWeight.w600,
      color: Color(exploreStatColorArgb),
      height: 1.1,
    );
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: exploreCountryRowHeight),
        // الغرف المميزة بالمرجع خلفيتها بيضاء مثل باقي الدول.
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(8, 3, 5, 3),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: featuredCategory
                  ? Image.asset(
                      'assets/room_icons/featured_star.png',
                      width: 40,
                      height: 40,
                      filterQuality: FilterQuality.medium,
                    )
                  : countryFlagVisual(code, flag, size: 40),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      fontSize: exploreListTitleFontSize,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111111),
                      height: 1.15,
                    ),
                  ),
                  // فراغ بين اسم الدولة وسطر الإحصاء مثل لقانا (14px).
                  const SizedBox(height: 2),
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Image.asset(
                        'assets/room_icons/users_gray.png',
                        width: 20,
                        height: 20,
                      ),
                      const SizedBox(width: 6),
                      Text('$people', style: valueStyle),
                      const SizedBox(width: 4),
                      const Text('مستخدم', style: labelStyle),
                      // بلقانا بين «مستخدم» وأيقونة الغرف فراغ أوسع (≈14dp).
                      const SizedBox(width: 13),
                      Image.asset(
                        'assets/room_icons/rooms_gray.png',
                        width: 20,
                        height: 20,
                      ),
                      const SizedBox(width: 6),
                      Text('$rooms', style: valueStyle),
                      const SizedBox(width: 4),
                      const Text('غرفة', style: labelStyle),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ═══════════════════════ صف غرفة ═══════════════════════ */

/* ═══ صفوف قائمة الغرف بالحاسبة (مثل الصورة 3 بالضبط) ═══
 * الدولة: العلم بدائرة يسار، الاسم، وتحته المستخدمين والغرف رمادي.
 * الغرفة: الفقاعة يسار (صفرة بنجمة للمميزة)، الاسم، ويمين النجمة والعدد. */
/* ═══ حقل نافذة الدخول بالحاسبة (مثل الصورة) ═══
 * الكتابة من اليسار (اتجاه يسار→يمين)، ويسار الحقل شريط رمادي 6 يصير
 * أزرق لمن يكون المؤشر بالحقل. */
class _DeskLoginInput extends StatefulWidget {
  const _DeskLoginInput({
    required this.controller,
    required this.obscure,
    required this.placeholder,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool obscure;
  final String placeholder;
  final VoidCallback onSubmitted;

  @override
  State<_DeskLoginInput> createState() => _DeskLoginInputState();
}

class _DeskLoginInputState extends State<_DeskLoginInput> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        Container(
          width: 6,
          margin: const EdgeInsets.symmetric(vertical: 2),
          color: _focus.hasFocus
              ? const Color(0xFF3B8EEA)
              : const Color(0xFFDDDDDD),
        ),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            obscureText: widget.obscure,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.left,
            onSubmitted: (_) => widget.onSubmitted(),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: widget.placeholder,
              hintTextDirection: TextDirection.rtl,
              hintStyle: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF6F6F6F),
              ),
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DesktopCountryTile extends StatelessWidget {
  const _DesktopCountryTile({
    required this.data,
    required this.onTap,
    this.selected = false,
  });
  final Map<String, dynamic> data;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final people = (data['people'] ?? 0) as int;
    final rooms = (data['rooms'] ?? 0) as int;
    final code = (data['code'] ?? '').toString();
    final name = (data['name'] ?? '').toString();
    final flag = (data['flag'] ?? '🌍').toString();
    final featured = isFeaturedRoomsCategory(data);
    const stat = TextStyle(fontSize: 12, color: Color(0xFF9A9A9A), height: 1.1);
    return InkWell(
      onTap: onTap,
      // مرور الماوس أزرق فاتح مثل قوائم ويندوز.
      hoverColor: const Color(0x3391C9F7),
      child: Container(
        height: 43,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFA4D9E3) : Colors.white,
          border: const Border(
            bottom: BorderSide(color: Color(0xFFA0A0A4), width: 1),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: featured
                  ? Image.asset('assets/room_icons/featured_star.png', width: 32, height: 32)
                  : ClipOval(child: countryFlagVisual(code, flag, size: 32)),
            ),
            const SizedBox(width: 6),
            Expanded(
              // الاسم جنب العلم يسار (قبل جان يطلع آخر الصف يمين).
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF111111),
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      Image.asset('assets/room_icons/users_gray.png', width: 22, height: 22),
                      const SizedBox(width: 3),
                      Text('مستخدم $people', textDirection: TextDirection.rtl, style: stat),
                      const SizedBox(width: 12),
                      Image.asset('assets/room_icons/rooms_gray.png', width: 22, height: 22),
                      const SizedBox(width: 3),
                      Text('غرفة $rooms', textDirection: TextDirection.rtl, style: stat),
                    ],
                  ),
                ],
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopRoomTile extends StatelessWidget {
  const _DesktopRoomTile({
    required this.data,
    required this.onTap,
    this.isFav = false,
    this.onStar,
  });
  final Map<String, dynamic> data;
  final VoidCallback onTap;
  final bool isFav;
  final VoidCallback? onStar;

  @override
  Widget build(BuildContext context) {
    final count = (data['count'] ?? 0) as int;
    final roomName = (data['name'] ?? 'غرفة').toString();
    final featured = isFeaturedRoom(data);
    return InkWell(
      onTap: onTap,
      // مرور الماوس أزرق فاتح مثل قوائم ويندوز.
      hoverColor: const Color(0x3391C9F7),
      // «اسم الغرفة من برا كبره شوية ويا الأيقونة» (v6.59.61): الصف 44
      // (كان 40)، الأيقونة 32 (كانت 28)، والاسم 15 (كان 13).
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: featured ? const Color(0xFFE3F0FF) : Colors.white,
          border: const Border(
            bottom: BorderSide(color: Color(0xFFEFEFEF), width: 1),
          ),
        ),
        padding: const EdgeInsets.only(left: 6, right: 4),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            Image.asset(
              featured
                  ? 'assets/reference_icons/room1.png'
                  : 'assets/reference_icons/room_pc.png',
              width: 32,
              height: 32,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                roomName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.left,
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  fontSize: 15,
                  color: Color(0xFF111111),
                  height: 1.2,
                ),
              ),
            ),
            GestureDetector(
              onTap: onStar,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: 38,
                height: 44,
                child: Center(
                  child: Image.asset(
                    isFav
                        ? 'assets/reference_icons/fav1.png'
                        : 'assets/reference_icons/fav0.png',
                    width: 30,
                    height: 30,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 34,
              child: Text(
                '$count',
                textAlign: TextAlign.left,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 13, color: Color(0xFF222222)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.data,
    required this.onTap,
    this.isFav = false,
    this.onStar,
  });

  final Map<String, dynamic> data;
  final VoidCallback onTap;
  final bool isFav;
  final VoidCallback? onStar;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final count = (data['count'] ?? 0) as int;
    final roomName = (data['name'] ?? 'غرفة').toString();
    final featured = isFeaturedRoom(data);

    /* «ضل من ادوس على اسمها ما يدخل»: العدد المعروض يحسب الأسماء الوهمية
     * هم، فالغرفة اللي بيها وهميين توصل للسعة (مثلاً 12/12) والضغط جان
     * ينطفي بالكامل. هسه الضغط دائماً شغّال، والسيرفر هو اللي يقرر
     * (يحسب الحاضرين الحقيقيين بس)، وإذا فعلاً ممتلئة تطلع نافذة
     * «الغرفة ممتلئة» مثل المرجع. */
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: exploreRoomRowMinHeight),
        decoration: BoxDecoration(
          color: featured ? const Color(0xFFE5F2FF) : Colors.white,
          // خط فاصل رمادي فاتح رفيع بعرض الشاشة بين كل غرفة والثانية.
          border: const Border(
            bottom: BorderSide(
              color: Color(0xFFD6D6D6),
              width: exploreRoomDividerThickness,
            ),
          ),
        ),
        // القياسات من صورة المرجع (1080px ÷ 2.75): أيقونة 26، نجمة 23،
        // العدد 20 عريض بعمود ضيق يسار، ارتفاع الصف ≈ 46.
        padding: const EdgeInsets.fromLTRB(
          4,
          exploreRoomRowVerticalPadding,
          5,
          exploreRoomRowVerticalPadding,
        ),
        child: Row(
          children: [
            Image.asset(
              featured
                  ? 'assets/reference_icons/room1.png'
                  : 'assets/reference_icons/room.png',
              width: exploreRoomIconSize,
              height: exploreRoomIconSize,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                roomName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: exploreRoomNameFontSize,
                  fontWeight: FontWeight.w900,
                  // اسم الغرفة المميزة أسود مثل الصورة.
                  color: featured ? const Color(0xFF111111) : kRoomNameColor,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onStar,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: exploreFavoriteBoxWidth,
                height: exploreRoomRowMinHeight,
                // أيقونات المرجع: fav1 (مفضلة) و fav0 (مو مفضلة).
                child: Center(
                  child: Image.asset(
                    isFav
                        ? 'assets/reference_icons/fav1.png'
                        : 'assets/reference_icons/fav0.png',
                    width: exploreFavoriteIconSize,
                    height: exploreFavoriteIconSize,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ),
            // العدد مثل لقانا: أسفل الرقم على أسفل النجمة بالضبط (مهما جان
            // خط التلفون)، وثلاث أرقام تصغر شوية حتى تكعد بالعمود.
            SizedBox(
              width: exploreRoomCountWidth,
              height: exploreRoomRowMinHeight,
              child: Baseline(
                baseline:
                    (exploreRoomRowMinHeight + exploreFavoriteIconSize) / 2,
                baselineType: TextBaseline.alphabetic,
                child: SizedBox(
                  width: exploreRoomCountWidth,
                  child: Text(
                    '$count',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: count >= 100
                          ? exploreRoomCountFontSize * 0.85
                          : exploreRoomCountFontSize,
                      fontWeight: FontWeight.w700,
                      color: const Color(exploreRoomCountArgb),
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
}

/* ═══════════════════════ عناصر مساعدة ═══════════════════════ */

Widget _empty(String text) => Center(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.inbox_rounded,
          size: 44,
          color: kTextFaint.withValues(alpha: 0.5),
        ),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, color: kTextDim, height: 1.7),
        ),
      ],
    ),
  ),
);

Widget _errorOrEmpty(String? error, {required VoidCallback onRetry}) {
  if (error == null) return _empty('ماكو نتائج');
  return Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          Icon(Icons.wifi_off_rounded, size: 46, color: kPink),
          const SizedBox(height: 14),
          Text(
            error,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: kTextDim, height: 1.8),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: activeRoomTheme.lightActionSurfaceColor,
              foregroundColor: activeRoomTheme.actionTextColor,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('جرّب مرة ثانية'),
          ),
        ],
      ),
    ),
  );
}

class RoomCover extends StatelessWidget {
  const RoomCover({
    super.key,
    required this.photo,
    required this.fallbackIcon,
    required this.fallbackColor,
    this.size = 22,
  });

  final String photo;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final p = photo.trim();
    if (p.isEmpty) {
      return Icon(fallbackIcon, color: fallbackColor, size: size);
    }
    if (p.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Image.network(
          p,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          width: size + 8,
          height: size + 8,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              Icon(fallbackIcon, color: fallbackColor, size: size),
        ),
      );
    }
    return Text(p, style: TextStyle(fontSize: size));
  }
}

const List<String> kRoomAvatarChoices = [
  '🦁',
  '🐯',
  '🐼',
  '🦊',
  '🐺',
  '🐸',
  '🐧',
  '🦅',
  '🌙',
  '⭐',
  '🔥',
  '💎',
  '🎧',
  '⚽',
  '🌹',
  '👑',
];

/// نافذة اختيار الأيقونة (نفسها اللي تطلع قبل الدخول للغرفة) — تنستخدم هم
/// من «تغيير الايقونة» على اسمي بقائمة الأعضاء.
Future<String?> showRoohAvatarPicker(BuildContext parentCtx, String current) {
  return showDialog<String>(
    context: parentCtx,
    useRootNavigator: true,
    barrierDismissible: true,
    builder: (ctx) {
      final size = MediaQuery.sizeOf(ctx);
      final columns = size.width < 390 ? 6 : 8;
      return Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: 22,
          vertical: 24,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: SizedBox(
          width: size.width * 0.84,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Directionality(
                  textDirection: roohUiDirection,
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_emotions_rounded,
                        color: kPink,
                        size: 21,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'اختار صورتك',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: kText,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: kTextDim,
                        visualDensity: VisualDensity.compact,
                        tooltip: 'إغلاق',
                      ),
                    ],
                  ),
                ),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'راح تظهر صورتك يم اسمك بالغرفة',
                      style: TextStyle(fontSize: 11.5, color: kTextDim),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: size.height * 0.54),
                  child: GridView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(4),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 4,
                      mainAxisSpacing: 4,
                    ),
                    itemCount: kAvatarChoices.length,
                    itemBuilder: (context, index) {
                      final avatar = kAvatarChoices[index];
                      final selected = avatar == current;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: 'اختيار صورة ${index + 1}',
                        child: InkWell(
                          onTap: () => Navigator.of(ctx).pop(avatar),
                          borderRadius: BorderRadius.circular(8),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFFCE4F2)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selected ? kPink : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: avatarVisual(avatar, size: 38),
                          ),
                        ),
                      );
                    },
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


/// النقاط الوردية الثلاث اللي تتحرك فوك لوحة «تسجيل الدخول ...».
class _JoinDots extends StatefulWidget {
  const _JoinDots();

  @override
  State<_JoinDots> createState() => _JoinDotsState();
}

class _JoinDotsState extends State<_JoinDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Builder(
                builder: (_) {
                  // كل نقطة تكبر وتصغر ورا اللي قبلها.
                  final phase = (_c.value - i / 3) % 1.0;
                  final wave = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
                  final size = 4.0 + 6.0 * wave;
                  return Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    alignment: Alignment.center,
                    child: Container(
                      width: size,
                      height: size,
                      decoration: const BoxDecoration(
                        color: Color(0xFFCF6A9E),
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
