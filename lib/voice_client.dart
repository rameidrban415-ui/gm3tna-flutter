import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'camera.dart';
import 'camera_quirks.dart';

import 'package:permission_handler/permission_handler.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:just_audio/just_audio.dart' show AudioPlayer, ProcessingState;

import 'alert_sounds.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'device_id.dart';
import 'build_safe_callback.dart';
import 'chat_design.dart';
import 'i18n.dart' show roohIsEnglish;
import 'join_error_policy.dart';
import 'keep_alive.dart';
import 'mic_status.dart';
import 'music.dart';
import 'room_share_capture.dart';
import 'windows_direct_audio.dart';
import 'room_list_cache.dart';
import 'registered_profile.dart';

const String noServerConnectionMessage = 'لا يوجد اتصال بالسيرفر';

enum LinkStatus { offline, connecting, online }

final List<String> roohDebugLines = <String>[];

void _dbg(String line) {
  try {
    roohDebugLines.add(
      '${DateTime.now().toIso8601String().substring(11, 19)}  $line',
    );
    if (roohDebugLines.length > 60) {
      roohDebugLines.removeAt(0);
    }
  } catch (_) {}
  if (kIsWeb) {
    return;
  }
  try {
    File(_debugLogPath()).writeAsStringSync(
      '[${DateTime.now().toIso8601String()}] $line\n',
      mode: FileMode.append,
    );
  } catch (_) {}
}

String _debugLogPath() {
  try {
    final custom = Platform.environment['ROOH_DEBUG_LOG'];
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
  } catch (_) {}
  return '/tmp/rooh-debug.log';
}

/// «#RRGGBB» من السيرفر ← لون كامل (0xFFRRGGBB)، أو null.
int? parseSupportNameColor(Object? value) {
  final text = (value ?? '').toString().trim();
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(text)) {
    return null;
  }
  return 0xFF000000 | int.parse(text.substring(1), radix: 16);
}

class Member {
  Member({
    required this.id,
    required this.name,
    required this.muted,
    required this.speaking,
    this.offline = false,
    this.hand = false,
    this.avatar = '',
    this.relay = false,
    this.rtcVoice = false,
    this.rtcShare = false,
    this.rtcTalk = false,
    this.role = 1,
    this.deviceId = '',
    this.model = '',
    this.platform = 'unknown',
    this.countryName = '',
    this.stopped = false,
    this.support = false,
    this.nameColor,
    this.nameGlow,
    this.nameGlowStrength,
    this.nameColors = const [],
    this.deafened = false,
    this.cameraOn = false,
    this.registered = false,
    this.registeredProfileType = '',
    this.royalEntry = false,
    this.badge = '', this.banner = '', this.storyIds = const [],
    this.badgeScale = 1.0,
    this.tamra = '',
    this.registeredBackground = 0,
    this.bgStrength = 76,
    this.registeredProfileImage = '',
    this.registeredProfileCity = '',
    this.registeredProfileWork = '',
    this.registeredProfileRealName = '',
    this.registeredProfileInterests = '',
    this.registeredProfileGender = '',
    this.registeredProfileBirthday = '',
    this.registeredProfileCountry = '',
    this.registeredProfileBio = '',
    this.statusColor,
    this.registeredProfileStatusText = '',
    this.registeredProfileSocialStatus = '',
    this.status = '',
    this.textColor = 0xFF111827,
    this.textSize = 14,
    this.stopScopes = const <String>{},
    this.dmStoppedFlag = false,
    this.talkStoppedFlag = false,
    this.chatStoppedFlag = false,
    this.cameraStoppedFlag = false,
  });

  final String id;
  final String name;
  final bool relay;
  final bool rtcVoice;
  final bool rtcShare;
  final bool rtcTalk;

  /// انقطع (سد التطبيق أو طاح النت): السيرفر يخليه بالقائمة 30 ثانية قبل
  /// ما ينشال (إذا رجع خلالها يكمل بصمت).
  final bool offline;
  /// تتغيّر محلياً لحظة «تغيير الايقونة» (قبل ما يوصل رد السيرفر).
  String avatar;
  final bool muted;
  // تتغير بحدث «speaking» الخفيف بدل إعادة بناء القائمة كاملة.
  bool speaking;
  final bool hand;
  final int role;
  final bool deafened;
  final String deviceId;
  final String model;
  final String platform;
  final String countryName;
  final bool stopped;
  final bool support;

  /// لون اسم الدعم الفني (متوهج) المختار من لوحة الدعم — null = الذهبي.
  final int? nameColor;

  /// لون توهج اسم الدعم (null = نفس لون الاسم) وقوته 0..10 (null = 5).
  final int? nameGlow;
  final int? nameGlowStrength;

  /// 6.59.80: الاسم المميز بألوان متحركة (٢–٥ ألوان تمشي على الحروف).
  /// فاضية = مطفي.
  final List<int> nameColors;

  /// هل هذا العضو فاتح كامرته؟ نعرض «مشاهدة الكامرة» بس لو فاتح.
  final bool cameraOn;
  final bool registered;
  final String registeredProfileType;
  final bool royalEntry;
  final String badge, banner;
  /// «الطمرة»: صوته الشخصي لمن يصعد المايك (رابط بالسيرفر، أو فاضي).
  final String tamra;
  /// حجم الشارة يم الاسم (0.5–2) — يختاره الدعم من لوحته.
  final double badgeScale;
  final List<String> storyIds;
  final int registeredBackground;
  /// قوة لون خلفية البطاقة 10..100 (100 = قوية، الأقل = أشفّ).
  final int bgStrength;
  final String registeredProfileImage;
  final String registeredProfileCity;
  final String registeredProfileWork;
  final String registeredProfileRealName;
  final String registeredProfileInterests;
  final String registeredProfileGender;
  final String registeredProfileBirthday;
  final String registeredProfileCountry;
  final String registeredProfileBio;
  final int? statusColor;
  final String registeredProfileStatusText;
  final String registeredProfileSocialStatus;
  final String status;
  final int textColor;
  final double textSize;

  /// أنواع الإيقاف عليه (chat/talk/dm/camera) — فاضية = إيقاف كلي.
  final Set<String> stopScopes;

  /// السيرفر يحسبها: موقوف من الخاص بالغرفة أو من الدعم الفني.
  final bool dmStoppedFlag;

  /// موقوف من الرسائل الخاصة من رتبة (إيقاف «الرسائل الخاصة» أو إيقاف
  /// كلي). إغلاق الخاص من إعدادات الشخص نفسه **ما** يحسب هنا.
  bool get dmStopped =>
      dmStoppedFlag ||
      (stopped && (stopScopes.isEmpty || stopScopes.contains('dm')));

  /// علامات الإيقاف بقائمة الأعضاء (مثل المرجع): التحدث، الرسائل العامة،
  /// الكامرة — من السيرفر، أو من أنواع الإيقاف لو السيرفر أقدم.
  final bool talkStoppedFlag;
  final bool chatStoppedFlag;
  final bool cameraStoppedFlag;
  bool _scopeStopped(String scope) =>
      stopped && (stopScopes.isEmpty || stopScopes.contains(scope));
  bool get talkStopped => talkStoppedFlag || _scopeStopped('talk');
  bool get chatStopped => chatStoppedFlag || _scopeStopped('chat');
  bool get cameraStopped => cameraStoppedFlag || _scopeStopped('camera');

  String get roleName => switch (role) {
    9 => 'صاحب البرنامج',
    8 => 'دعم فني',
    7 => 'ROOT',
    6 => 'صاحب الروم',
    5 => 'ماستر بنت',
    4 => 'ماستر',
    3 => 'سوبر أدمن',
    2 => 'أدمن',
    _ => '',
  };

  String get roleBadge => switch (role) {
    5 => '🛡️',
    4 => '👑',
    3 => '🏠',
    2 => '⭐',
    _ => '',
  };

  bool get isPrivileged => role >= 2;

  String get stateLabel {
    if (speaking) {
      return 'يتكلم الآن';
    }
    if (!muted) {
      return 'على المايك';
    }
    if (hand) {
      return 'رافع إيده';
    }
    return 'مايك مسكّر';
  }

  factory Member.fromJson(Map<String, dynamic> json) => Member(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? 'زائر').toString(),
    avatar: (json['avatar'] ?? '').toString(),
    muted: json['muted'] == true,
    speaking: json['speaking'] == true,
    offline: json['offline'] == true,
    hand: json['hand'] == true,
    relay: json['relay'] == true,
    rtcVoice: json['sfu'] == true,
    rtcShare: json['rtcShare'] == true,
    rtcTalk: json['rtcTalk'] == true,
    role: (json['role'] as num?)?.toInt() ?? 1,
    deviceId: (json['deviceId'] ?? '').toString(),
    model: (json['model'] ?? '').toString(),
    platform: (json['platform'] ?? 'unknown').toString(),
    countryName: (json['countryName'] ?? '').toString(),
    stopped: json['stopped'] == true,
    stopScopes: json['stopScopes'] is List
        ? {for (final s in json['stopScopes'] as List) s.toString()}
        : const <String>{},
    dmStoppedFlag: json['dmStopped'] == true,
    talkStoppedFlag: json['talkStopped'] == true,
    chatStoppedFlag: json['chatStopped'] == true,
    cameraStoppedFlag: json['cameraStopped'] == true,
    deafened: json['deafened'] == true,
    support: json['support'] == true,
    statusColor: json['registeredProfileType'] == 'premium' ? parseSupportNameColor(json['statusColor']) : null,
    bgStrength: ((json['bgStrength'] as num?)?.round() ?? 76).clamp(10, 100),
    nameColor: parseSupportNameColor(json['nameColor']),
    nameGlow: parseSupportNameColor(json['nameGlow']),
    nameGlowStrength: (json['nameGlowStrength'] as num?)?.toInt(),
    nameColors: json['registeredProfileType'] == 'premium' && json['nameColors'] is List
        ? [
            for (final value in (json['nameColors'] as List).take(5))
              if (parseSupportNameColor(value) case final int color) color,
          ]
        : const [],
    cameraOn: json['cameraOn'] == true,
    registered: json['registered'] == true,
    registeredProfileType: normalizeRegisteredProfileType(
      json['registeredProfileType'],
      registered: json['registered'] == true,
    ),
    royalEntry: json['registered'] == true && json['royalEntry'] == true &&
        hasRoyalCard(normalizeRegisteredProfileType(json['registeredProfileType'])),
    badge: json['badge'] as String? ?? '', banner: json['banner'] as String? ?? '',
    badgeScale: ((json['badgeScale'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0).toDouble(),
    tamra: (json['tamra'] ?? '').toString(),
    storyIds: (json['storyIds'] as List? ?? []).whereType<String>().toList(),
    registeredBackground:
        json['registered'] == true &&
            hasRoyalCard(json['registeredProfileType']?.toString() ?? '')
        ? normalizeRegisteredBackground(json['registeredBackground'])
        : 0,
    registeredProfileImage: json['registered'] == true
        ? normalizeRegisteredProfileImagePath(json['registeredProfileImage'])
        : '',
    registeredProfileCity: json['registered'] == true
        ? (json['registeredProfileCity'] ?? '').toString()
        : '',
    registeredProfileWork: json['registered'] == true
        ? (json['registeredProfileWork'] ?? '').toString()
        : '',
    registeredProfileRealName: json['registered'] == true
        ? normalizeRegisteredProfileDisplayText(
            json['registeredProfileRealName'],
          )
        : '',
    registeredProfileInterests: json['registered'] == true
        ? (json['registeredProfileInterests'] ?? '').toString()
        : '',
    registeredProfileGender: normalizeRegisteredProfileGender(
      json['registeredProfileGender'],
      registered: json['registered'] == true,
    ),
    registeredProfileBirthday: normalizeRegisteredBirthday(
      json['registeredProfileBirthday'],
      registered: json['registered'] == true,
    ),
    registeredProfileCountry: json['registered'] == true
        ? (json['registeredProfileCountry'] ?? '').toString()
        : '',
    registeredProfileBio: json['registered'] == true
        ? (json['registeredProfileBio'] ?? '').toString()
        : '',
    registeredProfileStatusText: json['registered'] == true
        ? normalizeRegisteredProfileDisplayText(
            json['registeredProfileStatusText'],
          )
        : '',
    registeredProfileSocialStatus: normalizeRegisteredSocialStatus(
      json['registeredProfileSocialStatus'],
      registered: json['registered'] == true,
    ),
    status: normalizeRegisteredProfileDisplayText(json['status']),
    textColor: int.tryParse((json['textColor'] ?? '').toString()) ?? 0xFF111827,
    textSize: (json['textSize'] as num?)?.toDouble() ?? 14,
  );
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.text,
    this.name,
    this.from,
    this.at,
    this.avatar,
    this.system = false,
    this.pending = false,
    this.kind = 'text',
    this.media = '',
    this.mediaRef = '',
    this.mime = '',
    this.durationMs = 0,
    this.verified = false,
    this.profileType = '',
    this.broadcast = false,
    this.moderatorsOnly = false,
    this.textColor = 0xFF111827,
    this.textSize = 18,
    this.textBold = true,
    this.textItalic = false,
    this.mentions = const <String>[],
    this.tone = '',
    this.ephemeralSeconds = 0,
  });

  final String id;
  final String text;
  final String? name;
  final String? avatar;
  final String? from;
  final DateTime? at;
  final bool system;
  final bool pending;
  final String kind;
  final String media;

  /// رابط الصورة/البصمة بالسيرفر (العام): تنسحب بطلب منفصل حتى ما تسد سوكت
  /// الصوت. فاضي = الملف نفسه بـ[media] (سيرفر قديم أو الخاص).
  final String mediaRef;
  final String mime;
  final int durationMs;
  final bool verified;
  /// نوع الملف المسجل: royal = ملكي (تاج p.png)، غيره = عادي (صح r.png).
  final String profileType;
  /// «رسالة عامة» من المشرف — تنعرض بخلفية زرقاء وأيقونة bb.png.
  final bool broadcast;
  final bool moderatorsOnly;
  final int textColor;
  /// حجم خط المرسل نفسه — كل واحد رسائله بحجمه.
  final double textSize;
  final bool textBold;
  /// «الخط المائل»: صاحب الرسالة فعّله من الإعدادات — يطلع مائل للكل.
  final bool textItalic;

  final List<String> mentions;

  /// نوع سطر النظام الخاص: «profileView» = «‹الاسم› شاهد ملفك الشخصي.»
  /// (يطلع عند صاحب الملف فقط بخلفية زرقاء فاتحة).
  final String tone;

  /// صورة مؤقتة (تدمير ذاتي): كم ثانية تنعرض لمن تنفتح (مرة وحدة بس).
  final int ephemeralSeconds;
  bool get isEphemeral => kind == 'ephemeral';

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: (json['id'] ?? '').toString(),
    text: (json['text'] ?? '').toString(),
    name: json['name']?.toString(),
    from: json['from']?.toString(),
    avatar: json['avatar']?.toString(),
    at: DateTime.fromMillisecondsSinceEpoch(
      int.tryParse((json['at'] ?? '').toString()) ?? 0,
    ),
    system: json['system'] == true,
    kind: (json['kind'] ?? 'text').toString(),
    media: (json['media'] ?? '').toString(),
    mediaRef: (json['mediaRef'] ?? '').toString(),
    mime: (json['mime'] ?? '').toString(),
    durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
    verified: json['verified'] == true,
    profileType: (json['profileType'] ?? '').toString(),
    broadcast: json['broadcast'] == true,
    moderatorsOnly: json['moderatorsOnly'] == true,
    textColor: int.tryParse((json['textColor'] ?? '').toString()) ?? 0xFF111827,
    textSize: (json['textSize'] as num?)?.toDouble() ?? 18,
    textBold: json['textBold'] != false,
    textItalic: json['textItalic'] == true,
    mentions: ((json['mentions'] as List?) ?? const [])
        .map((value) => value.toString())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(),
    tone: (json['tone'] ?? '').toString(),
    ephemeralSeconds: (json['ephemeralSeconds'] as num?)?.toInt() ?? 0,
  );

  static String _arabicDigits(String value) {
    // بالإنكليزي الأرقام تبقى إنكليزية.
    if (roohIsEnglish) {
      return value;
    }
    const digits = '٠١٢٣٤٥٦٧٨٩';
    final out = StringBuffer();
    for (final unit in value.codeUnits) {
      out.write(unit >= 48 && unit <= 57 ? digits[unit - 48] : String.fromCharCode(unit));
    }
    return out.toString();
  }

  /// تصميم الفقاعات: «٢:٤٢ م».
  String get clock {
    final t = at;
    if (t == null || t.millisecondsSinceEpoch == 0) {
      return '';
    }
    return roomClock(t);
  }

  /// التصميم القديم: «٢:٤٣:٤٤» بالثواني.
  String get clockWithSeconds {
    final t = at;
    if (t == null || t.millisecondsSinceEpoch == 0) {
      return '';
    }
    return roomClockWithSeconds(t);
  }
}

String roomClock(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    if (roohIsEnglish) {
      return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
    }
    return '${ChatMessage._arabicDigits('$h:$m')} ${t.hour < 12 ? 'ص' : 'م'}';
}

/// وقت الرسالة بالتصميم القديم — نفسه للعام والخاص: «٦:٤٥:٣٨ م» بالأرقام
/// العربية. مثل المرجع: بعد الظهر تنضاف «م»، والصبح بلا علامة.
String roomClockWithSeconds(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  final s = t.second.toString().padLeft(2, '0');
  // بالإنكليزي: «6:45:38 PM» (قبل جان يطلع «٦:٤٥:٣٨ m»).
  if (roohIsEnglish) {
    return '$h:$m:$s ${t.hour >= 12 ? 'PM' : 'AM'}';
  }
  final clock = ChatMessage._arabicDigits('$h:$m:$s');
  return t.hour >= 12 ? '$clock م' : clock;
}

enum MicHealth { idle, live, noMicrophone }

/// 6.59.85: رقم هالنسخة من البرنامج (كل نافذة/تبويب إلها رقم). السيرفر
/// يفرّق بيه بين «نفس النسخة تتنقّل بين الغرف» و«نافذة ثانية بنفس الجهاز».
final String appInstanceId = () {
  final random = math.Random.secure();
  return List<String>.generate(
    16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}();

class VoiceClient extends ChangeNotifier {
  final _dmUiUpdates = BuildSafeCallback();
  // نبقي اسم الوسيط العام serverUrl ونخزّنه داخلياً حتى لا تتغير واجهة الاستدعاء.
  // ignore: prefer_initializing_formals
  /// آخر اتصال انخلق (للإعدادات اللي تنفتح من أكثر من مكان).
  static VoiceClient? current;

  VoiceClient({required this._serverUrl}) {
    current = this;
    myDeviceId = DeviceId.id;
    _watchNetwork();
    RoohKeepAlive.onHeadsetChanged = () {
      if (_disposed) return;
      unawaited(_restartMicForRoute());
      /* 6.59.79: بلوتوث ممكن يتأخر بالفصل — بعد ثانيتين ونص نتأكد إن وضع
       * إلغاء الصدى يطابق السماعة فعلاً، وإذا لا نعيد فتح المايك مرة ثانية. */
      _echoRecheck?.cancel();
      _echoRecheck = Timer(const Duration(milliseconds: 2500), () async {
        if (_disposed || !micOn || _localStream == null) return;
        final guard = !(await RoohKeepAlive.headsetConnected());
        if (guard != _micEchoGuard && !_disposed) {
          _note('echo guard mismatch ($guard) — reopening mic');
          unawaited(_restartMicForRoute());
        }
      });
    };
    dmAcceptMode.addListener(_sendDmMode);
    shareCapture = RoomShareCapture(_sendSharedFrame, () {
      final pending = _firstNativeShareSend;
      if (!shareCapture.active && pending != null && !pending.isCompleted) {
        pending.complete(false);
      }
      if (!_disposed) {
        if (usesWindowsDirectAudio && !shareCapture.active &&
            _windowsAudioStatus == 'active') {
          _windowsAudioStatus = 'failed';
        }
        _notify();
        unawaited(_syncPeers());
      }
    });

    // ✅ عدّاد محلي للوقت المتبقي على المايك — يبلّغ بطاقة المايك بس
    // (micClock). قبل جان notifyListeners كل ثانية: الغرفة والعام والأعضاء
    // والخاص كلها تنبني من جديد كل ثانية = «داحسة نفس ديتحدث او ثكيل».
    _micTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) {
        return;
      }
      if (micMode == 'timed' && micLeftLive > 0) {
        micLeftLive = micLeftLive - 1;
        micClock.value = micLeftLive;
      }
    });
  }

  late final RoomShareCapture shareCapture;
  /// المايك الحالي منفتح ويا إلغاء الصدى؟ (بلا سماعة = نعم)
  bool _micEchoGuard = false;
  Timer? _echoRecheck;
  int _nextSession = DateTime.now().microsecondsSinceEpoch;
  String _songSession = '';
  /// الطمرة الشغّالة هسه: صوت بس من السيرفر، بلا شريط الأغنية.
  String _tamraSession = '';

  /// «كتم صوتي» من اسمي وأنا على المايك: أبقى صاعد ومشاركة الصوت/الأغنية
  /// تكمل، بس صوتي ما يطلع. ينرجع تلقائياً لمن أنزل من المايك.
  bool selfVoiceMuted = false;

  void setSelfVoiceMuted(bool muted) {
    if (!micOn) return;
    selfVoiceMuted = muted;
    if (muted) {
      RoohAlertSounds.silence();
    }
    _applyMicEnabled();
    /* «لابس سماعة وصاعد مايك وسويت مشاركة الصوت وكتمت صوتي، صوت اليوتيوب
     * ينصّ ويعلى تلقائي»: المايك جان يبقى مفتوح (بس صامت)، وتسجيل المكالمة
     * المفتوح يخلي الهاتف يعالج/يخفّض صوت الميديا. هسه «كتم صوتي» بأندرويد
     * يسكّر المايك فعلاً (الدور والمشاركة يبقون)، والفك يرجّعه. */
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      if (muted) {
        unawaited(_releaseMicWhileMuted());
      } else if (_micReleasedByMute) {
        _micReleasedByMute = false;
        unawaited(openMicrophone().then((ok) async {
          if (ok && _allowedToSend) await _applyLocalAudio();
        }));
      }
    }
    notifyListeners();
  }

  bool _micReleasedByMute = false;

  Future<void> _releaseMicWhileMuted() async {
    final stream = _localStream;
    if (stream == null || !selfVoiceMuted) return;
    _captureGeneration++;
    _localStream = null;
    _micReleasedByMute = true;
    final mic = _peers['@mic'];
    try { await mic?.sender?.replaceTrack(null); } catch (_) {}
    RoohKeepAlive.micActive = false;
    await RoohKeepAlive.setAudioRoute(joined);
    for (final track in stream.getTracks()) {
      try { await track.stop(); } catch (_) {}
    }
    try { await stream.dispose(); } catch (_) {}
    // ممكن فكّ الكتم وإحنا نسكّر: نرجّع المايك.
    if (!selfVoiceMuted && micOn && _micReleasedByMute) {
      _micReleasedByMute = false;
      if (await openMicrophone() && _allowedToSend) await _applyLocalAudio();
    }
  }

  Timer? _micTickTimer;

  /// ✅ الوقت الحي للمايك — يعد تنازلي محلياً، حتى لو المستخدم دخل
  /// متأخر يبين له الوقت المتبقي بدقة من السيرفر ثم يكمل محلياً.
  int micLeftLive = 0;

  /// يتغيّر ويه عدّاد المايك (كل ثانية). بطاقة المايك (العام والخاص) بس
  /// تسمعه — حتى العدّاد ما يعيد بناء البرنامج كله كل ثانية.
  final ValueNotifier<int> micClock = ValueNotifier<int>(0);

  /// يتغيّر لمن أحد يبدي/يوقف كلام (حدث «speaking» يجي هواية مرات
  /// بالثانية). ما يبلّغ كل البرنامج: ماكو شي ظاهر يعتمد عليه هسه.
  final ValueNotifier<int> speakingChanges = ValueNotifier<int>(0);

  /// شكل المايك بدون الوقت: إذا ما تغيّر غير الوقت (بث السيرفر كل ثانية)
  /// نحدّث العدّاد بس، بلا ما ينبني شي ثاني.
  String _micShapeKey() => [
    micMode,
    micSeconds,
    micHolder,
    micHolderName,
    micShared.join(','),
    micQueue.join(','),
    micQueueNames.join(','),
    micUnlimited,
  ].join('§');


  void _watchNetwork() {
    if (kIsWeb) {
      return;
    }
    _netDelay = Timer(const Duration(seconds: 2), () {
      try {
        _netSub = Connectivity().onConnectivityChanged.listen(
          _onConnectivity,
          onError: (_) {},
        );
      } catch (_) {}
    });
  }

  /* ═══ «فصلة» بلا سبب: إشعار «ماكو نت» اللحظي ═══
   * الهاتف يبلّغ «ماكو نت» لحظياً وقت التبديل بين الواي فاي والبيانات أو
   * لمن يتجدد الـVPN — والاتصال نفسه بعده شغّال. قبل: هالإشعار يوقف إرسال
   * الصوت فوراً، وبعدين يقطع الاتصال ويعيده من الصفر = فصلة كاملة وقطعة.
   * هسه: ننتظر ٢.٥ ثانية؛ إذا السوكت بعده يستلم ما نلمس شي، ولمن يرجع النت
   * نتأكد بنبضة بدل ما نقطع اتصال سليم. */
  Timer? _netProbe;

  String _lastNetSignature = '';

  void _onConnectivity(List<ConnectivityResult> results) {
    if (_disposed) {
      return;
    }
    final online = results.any((r) => r != ConnectivityResult.none);
    if (!online) {
      if (_netDown) {
        return;
      }
      _netDown = true;
      final since = DateTime.now();
      // نبضة فوراً: إذا السوكت بعده عايش يرد خلال المهلة (الصوت صار بالخط
      // المباشر، فالسوكت ما يستلم إطارات تثبت إنه عايش).
      _send('ping', {'background': _background});
      _netProbe?.cancel();
      _netProbe = Timer(Duration(seconds: _background ? 12 : 3), () {
        if (!_netDown || _disposed) {
          return;
        }
        if (_lastInbound.isAfter(since)) {
          return;
        } // السوكت بعده يشتغل
        if (status != LinkStatus.offline) {
          status = LinkStatus.offline;
          _syncWindowsDirectAudio();
          statusDetail = 'الإنترنت مقطوع';
          notifyListeners();
        }
      });
      return;
    }
    // النت تبدّل فعلاً (واي فاي ↔ بيانات): سوكت UDP جديد على النت الجديد.
    // (نفس النوع يتكرر بالإشعارات — ما نعيد الربط بلا داعي.)
    final kinds = results.map((r) => r.name).toList()..sort();
    final signature = kinds.join(',');
    final changed = _lastNetSignature.isNotEmpty && signature != _lastNetSignature;
    if (changed) {
      for (final id in _peers.keys.toList()) { unawaited(_closePeer(id)); }
      unawaited(_syncPeers());
    }
    _lastNetSignature = signature;
    if (!_netDown && !changed) {
      return;
    }
    _netDown = false;
    _netProbe?.cancel();
    _retryCount = 0;
    if (status != LinkStatus.online) {
      reconnectNow();
      return;
    }
    // رجع النت والاتصال يبين شغّال: نتأكد بنبضة، وإذا ما رد نعيد الاتصال.
    final probeAt = DateTime.now();
    _send('ping', {'background': _background});
    _netProbe = Timer(Duration(seconds: _background ? 12 : 3), () {
      if (_disposed || status != LinkStatus.online) {
        return;
      }
      if (_lastInbound.isAfter(probeAt)) {
        return;
      }
      reconnectNow();
    });
  }

  String _serverUrl;
  String get serverUrl => _serverUrl;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  Timer? _pulseTimer;
  Timer? _micWatchdog;
  Timer? _netDelay;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  int _retryCount = 0;
  bool _netDown = false;
  DateTime _lastInbound = DateTime.now();
  int _localSeq = 0;
  bool _wantJoin = false;
  bool _resumeJoin = false;
  String _myAvatar = '';

  LinkStatus status = LinkStatus.offline;
  String statusDetail = 'غير متصل';
  String? error;

  String selfId = '';
  String name = '';
  String selfAvatar = '';
  bool joined = false;
  bool get wantsRoomSession => _wantJoin && !_disposed && !_closedByServer;

  Completer<bool>? _joinWaiter;

  Future<bool> waitJoinResult({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (_channel == null) {
      return true;
    }
    final c = Completer<bool>();
    _joinWaiter = c;
    try {
      return await c.future.timeout(timeout, onTimeout: () => false);
    } finally {
      if (identical(_joinWaiter, c)) {
        _joinWaiter = null;
      }
    }
  }

  bool get awaitingJoinResult => _joinWaiter != null || _gateWaiter != null;

  /* ── بوابة الدخول ──
   * الزائر: السيرفر يرد gate.wait فننتظر موافقة مشرف (gate.approved) أو
   * الرفض (error: gate_rejected). المشرف: تجيه gate.request ويجاوب. */
  bool gatePending = false;
  String gateMessage = '';
  Completer<bool>? _gateWaiter;

  /// (deviceId, الاسم) لكل زائر ينتظر عند البوابة — تظهر للمشرفين فقط.
  final List<(String, String)> gateRequests = <(String, String)>[];

  /// true = تمت الموافقة وأُعيد إرسال طلب الدخول، false = رُفض أو انتهى الوقت.
  Future<bool> waitGateResult({
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final c = Completer<bool>();
    _gateWaiter = c;
    try {
      return await c.future.timeout(timeout, onTimeout: () => false);
    } finally {
      if (identical(_gateWaiter, c)) {
        _gateWaiter = null;
      }
    }
  }

  void _finishGateWait(bool ok) {
    final c = _gateWaiter;
    if (c != null && !c.isCompleted) {
      c.complete(ok);
    }
  }

  void cancelGate() {
    gatePending = false;
    _finishGateWait(false);
  }

  void answerGate(String deviceId, bool accept) {
    gateRequests.removeWhere((request) => request.$1 == deviceId);
    _send('gate.answer', {'deviceId': deviceId, 'accept': accept});
    notifyListeners();
  }

  void _finishJoinWait(bool ok) {
    final c = _joinWaiter;
    if (c != null && !c.isCompleted) {
      c.complete(ok);
    }
  }

  List<Member> members = const [];
  bool _royalEntryEvents = false;
  int royalEntryRevision = 0;
  String royalEntryName = '';
  List<ChatMessage> chat = <ChatMessage>[];
  int chatRevision = 0;
  final publicChatUpdates = ValueNotifier<int>(0);
  bool _hasPrivateUpdate = false;
  int? _chatFrame;

  void _scheduleChatUpdate({bool privateMessage = false}) {
    if (_disposed) return;
    if (privateMessage) _hasPrivateUpdate = true;
    _chatFrame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _chatFrame = null;
      final updateInbox = _hasPrivateUpdate;
      _hasPrivateUpdate = false;
      if (updateInbox) {
        _notify();
      } else {
        publicChatUpdates.value = chatRevision;
      }
    });
  }
  List<Map<String, dynamic>> iceServers = const [];
  final Map<String, int> registeredProfileViewCounts = <String, int>{};

  bool micOn = false;
  bool deafened = false;
  bool get supportsDeviceShare => kIsWeb || {
    TargetPlatform.android, TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux,
  }.contains(defaultTargetPlatform);
  bool get phoneAudioSharing => shareCapture.active;

  bool wipeDms = false;

  String micMode = 'open';
  int micSeconds = 120;
  String micHolder = '';
  String micHolderName = '';
  List<String> micShared = [];
  List<String> micQueue = [];
  List<String> micQueueNames = [];
  int micLeft = 0;
  /// صاحب المايك وقته مفتوح (بلا عدّاد).
  bool micUnlimited = false;

  bool get iHoldMic =>
      micMode == 'open' || (micHolder.isNotEmpty && micHolder == myDeviceId);

  int get myQueuePos {
    final i = micQueue.indexOf(myDeviceId);
    return i < 0 ? 0 : i + 1;
  }

  bool get iShareMic => micShared.contains(myDeviceId);

  void setMicMode({required String mode, int seconds = 120}) {
    _send('room.mic', {'mode': mode, 'seconds': seconds});
  }

  bool get canGrantSharedMic => joined && myRoomPermissions['mic'] == true;

  void micAdmin(String action, {String target = '', int seconds = 0}) {
    if (action == 'share' && !canGrantSharedMic) {
      return;
    }
    _send('mic.admin', {
      'action': action,
      'target': target,
      if (seconds > 0) 'seconds': seconds,
    });
  }

  final Set<String> favoriteRooms = <String>{};

  bool isFavorite(String roomId) => favoriteRooms.contains(roomId);

  void toggleFavorite(String roomId) =>
      setFavorite(roomId, !favoriteRooms.contains(roomId));

  void setFavorite(String roomId, bool favorite) {
    final id = roomId.trim();
    if (id.isEmpty) {
      return;
    }
    final changed = favorite ? favoriteRooms.add(id) : favoriteRooms.remove(id);
    if (!changed) {
      return;
    }
    notifyListeners();
    unawaited(_saveFavorites());
  }

  Future<void> _saveFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('rooh.favorites', favoriteRooms.toList());
    } catch (_) {}
  }

  Future<void> loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = <String>{
        ...(prefs.getStringList('rooh.favorites') ?? const <String>[]),
      };
      try {
        final rawMetadata = prefs.getString('rooh.favorites.v2');
        if (rawMetadata != null) {
          final metadata = jsonDecode(rawMetadata);
          if (metadata is List) {
            for (final item in metadata) {
              if (item is Map) {
                final id = (item['id'] ?? '').toString().trim();
                if (id.isNotEmpty) {
                  list.add(id);
                }
              }
            }
          }
        }
      } catch (_) {}
      favoriteRooms
        ..clear()
        ..addAll(list);
      notifyListeners();
    } catch (_) {}
  }

  String savedAccUser = '';
  String savedAccPass = '';

  Future<void> loadSavedAccount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      savedAccUser = (prefs.getString('rooh.accUser') ?? '').trim();
      savedAccPass = prefs.getString('rooh.accPass') ?? '';
      savedRegisteredUser = (prefs.getString('rooh.registered.user') ?? '')
          .trim();
      savedRegisteredPass = prefs.getString('rooh.registered.pass') ?? '';
      savedRoomPermissionPass =
          prefs.getString('rooh.registered.roomPass') ?? '';
      // لون الخط المختار يتحمّل قبل الدخول — حتى أول رسالة تطلع بيه.
      profileTextColor =
          prefs.getInt('rooh.profile.textColor') ?? profileTextColor;
    } catch (_) {}
  }

  Future<void> saveAccount(String user, String pass) async {
    savedAccUser = user;
    savedAccPass = pass;
    savedRegisteredUser = '';
    savedRegisteredPass = '';
    savedRoomPermissionPass = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('rooh.accUser', user);
      await prefs.setString('rooh.accPass', pass);
      await prefs.remove('rooh.registered.user');
      await prefs.remove('rooh.registered.pass');
      await prefs.remove('rooh.registered.roomPass');
    } catch (_) {}
  }

  String savedRegisteredUser = '';
  String savedRegisteredPass = '';
  String savedRoomPermissionPass = '';

  Future<void> saveRegisteredAccount(
    String user,
    String pass,
    String roomPass,
  ) async {
    savedRegisteredUser = user;
    savedRegisteredPass = pass;
    savedRoomPermissionPass = roomPass;
    savedAccUser = '';
    savedAccPass = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('rooh.registered.user', user);
      await prefs.setString('rooh.registered.pass', pass);
      await prefs.setString('rooh.registered.roomPass', roomPass);
      await prefs.remove('rooh.accUser');
      await prefs.remove('rooh.accPass');
    } catch (_) {}
  }

  Future<void> clearSavedAccount() async {
    savedAccUser = '';
    savedAccPass = '';
    savedRegisteredUser = '';
    savedRegisteredPass = '';
    savedRoomPermissionPass = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('rooh.accUser');
      await prefs.remove('rooh.accPass');
      await prefs.remove('rooh.registered.user');
      await prefs.remove('rooh.registered.pass');
      await prefs.remove('rooh.registered.roomPass');
    } catch (_) {}
  }

  String _httpBase() => httpBase;

  Future<Map<String, dynamic>> checkAccount(
    String user,
    String pass, {
    String roomId = '',
  }) async {
    try {
      final r = await http
          .post(
            Uri.parse('${_httpBase()}/api/login-check'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user': user,
              'pass': pass,
              'deviceId': DeviceId.id,
              if (roomId.trim().isNotEmpty) 'roomId': roomId.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      final j = jsonDecode(r.body);
      if (j is Map) {
        return Map<String, dynamic>.from(j);
      }
      return {
        'ok': false,
        'unreachable': true,
        'message': 'ما گدرنا نتحقق من السيرفر — راح نجرب الدخول',
      };
    } catch (_) {
      return {
        'ok': false,
        'unreachable': true,
        'message': 'ما گدرنا نوصل للسيرفر — تحقق من النت',
      };
    }
  }

  Future<Map<String, dynamic>> checkRegisteredAccount(
    String user,
    String pass, {
    required String roomId,
    String permissionPass = '',
  }) async {
    try {
      final r = await http
          .post(
            Uri.parse('${_httpBase()}/api/registered-check'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user': user,
              'pass': pass,
              'roomId': roomId,
              'permissionPass': permissionPass,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final j = jsonDecode(r.body);
      if (j is Map) return Map<String, dynamic>.from(j);
      return {
        'ok': false,
        'unreachable': true,
        'message': 'ما گدرنا نتحقق من السيرفر — راح نجرب الدخول',
      };
    } catch (_) {
      return {
        'ok': false,
        'unreachable': true,
        'message': 'ما گدرنا نوصل للسيرفر — تحقق من النت',
      };
    }
  }

  String roomPhoto = '';
  String roomNote = '';

  /// رسالة الترحيب — يكتبها صاحب الغرفة وتظهر لكل من يدخل.
  String roomWelcome = '';

  /// هل الكامرة مسموحة بهذي الغرفة؟ صاحب الغرفة يتحكم بها.
  bool cameraAllowed = true;
  String? get cameraStartDenial {
    final me = members.where((m) => m.id == selfId).firstOrNull;
    if (me?.cameraStopped == true) return 'أنت موقوف عن استخدام الكاميرا';
    final policy = roomSettings['cameraPolicy'];
    if (!cameraAllowed || policy == 'none') return 'الكاميرا متوقفة للجميع في هذه الغرفة';
    if (policy == 'moderators' && myRank < 2) return 'الكاميرا متاحة فقط للمشرفين في هذه الغرفة';
    if (policy == 'registered' && myRank < 2 && me?.registered != true &&
        !(accountUser != null && myRank > 0)) {
      return 'الكاميرا متاحة فقط للأعضاء في هذه الغرفة';
    }
    return null;
  }
  bool _background = false;
  void setBackground(bool background) {
    if (_background == background) return;
    _background = background;
    if (status == LinkStatus.online) _send('ping', {'background': background});
  }

  /// إعدادات الغرفة المحفوظة من الخادم. تبقى افتراضياً مطابقة للسلوك القديم.
  Map<String, dynamic> roomSettings = <String, dynamic>{
    'talkPolicy': 'everyone',
    'micSecondsByRank': <String, dynamic>{},
    'cameraPolicy': 'everyone',
    'dmPolicy': 'everyone',
    'design': 'phone',
    'closeMode': 'open',
    'closeReason': '',
    'allowImages': true,
    'masterCanAddMaster': true,
    'masterCanEditSettings': true,
    'roomColors': <String, dynamic>{
      'bar': 0xFFAD72E0,
      'chat': 0xFFFFFFFF,
      'highlight': 0xFFFFE58F,
    },
  };

  void updateRoomSettings(Map<String, dynamic> settings) {
    _send('room.settings.update', {'settings': settings});
  }

  void _applyRoomSettings(Object? value) {
    if (value is! Map) {
      return;
    }
    final incoming = Map<String, dynamic>.from(value);
    final rawDurations = incoming['micSecondsByRank'];
    if (rawDurations is Map) {
      incoming['micSecondsByRank'] = Map<String, dynamic>.from(rawDurations);
    }
    final rawColors = incoming['roomColors'];
    if (rawColors is Map) {
      incoming['roomColors'] = Map<String, dynamic>.from(rawColors);
    }
    final rawWindowsColors = incoming['windowsRoomColors'];
    if (rawWindowsColors is Map) {
      incoming['windowsRoomColors'] = Map<String, dynamic>.from(rawWindowsColors);
    } else {
      // A legacy server has no Windows palette. Do not retain the last room's.
      incoming['windowsRoomColors'] = <String, dynamic>{};
    }
    roomSettings = <String, dynamic>{...roomSettings, ...incoming};
  }

  void _applyMyRoomPermissions(Object? value) {
    if (value is! Map) {
      myRoomPermissions = {};
      return;
    }
    myRoomPermissions = {
      for (final entry in value.entries)
        if (entry.value is bool) entry.key.toString(): entry.value as bool,
    };
  }

  /// يطلب من السيرفر يسمح/يمنع الكامرة.
  void setCameraAllowed(bool allow) {
    cameraAllowed = allow;
    _send('camera.allow', {'allow': allow});
    notifyListeners();
  }

  /// الكامرة — WebRTC مع موافقة صريحة قبل أي مشاهدة.
  late final RoomCamera camera = RoomCamera(
    onSend: (type, payload) => _send(type, payload),
    iceServersProvider: () => iceServers,
  )..onNotify = _notify;

  /// غلاف الغرفة: ينرفع بطلب لحاله (الصوت ما يوكف)، والسيرفر القديم بالسوكت.
  Future<void> uploadRoomCover(String base64) async {
    if (canUploadSeparately) {
      List<int> bytes;
      try {
        bytes = base64Decode(base64);
      } catch (_) {
        return;
      }
      final uploadId = await _uploadMedia(bytes, imageMimeOf(bytes));
      if (uploadId != null) {
        _send('room.cover', {'uploadId': uploadId});
        return;
      }
      moderationNotice = 'تعذر رفع الصورة — جرّب مرة ثانية';
      moderationNoticeIsError = true;
      _notify();
      return;
    }
    _send('room.cover', {'data': base64});
  }

  /// اسم عضو من معرّف جهازه — نستعمله بشرائط الكامرة.
  String memberName(String deviceId) => memberByDevice(deviceId)?.name ?? 'عضو';

  /* ── الأغاني ──
   *
   * المستخدم: «الكل يسمعه اللي بالروم».
   */
  void musicPlay(String id) => _send('music.play', {'id': id});
  void musicStop([String? id]) {
    final trackId = id ?? RoomMusic.i.currentId;
    _send('music.stop', {
      if (trackId != null && trackId.isNotEmpty) 'id': trackId,
    });
  }

  void musicList() => _send('music.list');
  void musicVolume(double value) =>
      _send('music.volume', {'volume': value.clamp(0.0, 1.0)});

  /// صاحب الروم ينقل غرفته لأي دولة.
  ///
  /// المستخدم: «طيني بنفس وقت غرفته، فقط بحسابه يكدر ينقل رومه وين ما
  /// يحب، ويكدر يتحكم بكامل رومه».
  void moveRoom(String country) {
    if (country.trim().isEmpty) {
      return;
    }
    _send('room.move', {'country': country.trim().toUpperCase()});
  }

  /// صاحب الروم يغيّر اسم غرفته.
  void renameRoom(String name) {
    if (name.trim().length < 2) {
      return;
    }
    _send('room.rename', {'name': name.trim()});
  }

  void setRoomStyle({
    required String photo,
    required String note,
    String welcome = '',
  }) {
    _send('room.style', {'photo': photo, 'note': note, 'welcome': welcome});
  }

  void toggleDeafen() {
    deafened = !deafened;
    if (deafened) {
      RoohAlertSounds.silence();
    }
    for (final peer in _peers.values) {
      for (final track in peer.remoteAudioTracks) {
        try {
          track.enabled = !deafened && _peerAllowed(peer);
        } catch (_) {}
      }
      // «اسوي ميوت مديصير الميوت بالمتصفح»: بالمتصفح الصوت يطلع من عنصر
      // صوت (renderer) خاص بكل شخص، وتعطيل التراك وحده ما يسكّته بكل
      // المتصفحات. نسكّت العنصر نفسه هم.
      if (kIsWeb) {
        try {
          peer.output?.muted = deafened;
        } catch (_) {}
      }
    }
    _send('deafen', {'deafened': deafened});
    notifyListeners();
  }

  bool speaking = false;
  bool microphoneReady = false;
  String? micError;
  bool micNeedsSettings = false;

  void Function(String)? diagSink;

  void sendDiag(String line) => _send('diag', {'text': line});

  final Map<String, _Peer> _peers = {};
  final Map<String, Future<_Peer>> _pending = {};
  MediaStream? _localStream;

  int connectedPeers = 0;
  int inboundBytes = 0;
  int outboundBytes = 0;

  bool get onMic => micOn && microphoneReady;

  MicHealth get micHealth {
    if (micError != null) {
      return MicHealth.noMicrophone;
    }
    if (onMic && connectedPeers > 0) {
      return MicHealth.live;
    }
    return MicHealth.idle;
  }

  void useServer(String url) {
    final clean = url.trim();
    if (clean.isEmpty || clean == _serverUrl) {
      return;
    }
    _listLoadGeneration++;
    _closedByServer = false;
    _serverUrl = clean;
    countries = [];
    rooms = [];
    loadingList = false;
    listError = null;
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
    for (final id in _peers.keys.toList()) { unawaited(_closePeer(id)); }
    status = LinkStatus.offline;
    joined = false;
    _closeVoicePeers();
    members = const [];
    _membersById.clear();
    notifyListeners();
    connect();
  }

  void connect() {
    if (_closedByServer || _disposed) return;
    if (status == LinkStatus.connecting || status == LinkStatus.online) {
      return;
    }
    _retryTimer?.cancel();
    _pulseTimer?.cancel();
    _micWatchdog?.cancel();
    status = LinkStatus.connecting;
    statusDetail = 'جاري الاتصال…';
    notifyListeners();

    try {
      final channel = WebSocketChannel.connect(Uri.parse(serverUrl));
      _channel = channel;
      _subscription = channel.stream.listen(
        (raw) {
          if (identical(_channel, channel)) {
            _onRaw(raw);
          }
        },
        onError: (Object e) {
          if (identical(_channel, channel)) {
            _drop('خطأ بالاتصال');
          }
        },
        onDone: () {
          if (identical(_channel, channel)) {
            _drop('انقطع الاتصال');
          }
        },
        cancelOnError: true,
      );
      status = LinkStatus.online;
      statusDetail = 'متصل';
      _lastInbound = DateTime.now();
      _startPulse();
      _startMicWatchdog();
      notifyListeners();
      if (_wantJoin && name.isNotEmpty) {
        _send('join', {
          'name': name,
          'avatar': _myAvatar,
          if (!_resumeJoin && _myAvatar.isNotEmpty) 'avatarPicked': true,
          'room': roomId,
          'country': roomCountry,
          'roomName': roomName,
      'sfu': true,
      'relay': false,
          ..._deviceJoinFields(),
          'speakingEvents': true,
          'dmMode': dmAcceptMode.value,
          'deviceId': DeviceId.id,
          'platform': DeviceId.platform,
          if (_pendingLogin != null) 'loginUser': _pendingLogin!.$1,
          if (_pendingLogin != null) 'loginPass': _pendingLogin!.$2,
          // 6.59.81: دخول «عضو» — حتى بلا رمز السيرفر يفحص الاسم.
          if (_pendingLogin != null) 'memberLogin': true,
          'instance': appInstanceId,
          if (_pendingRegisteredLogin != null)
            'registeredUser': _pendingRegisteredLogin!.$1,
          if (_pendingRegisteredLogin != null)
            'registeredPass': _pendingRegisteredLogin!.$2,
          if (_pendingRegisteredLogin != null &&
              _pendingRegisteredLogin!.$3.isNotEmpty)
            'permissionPass': _pendingRegisteredLogin!.$3,
          if (_sessionToken != null) 'token': _sessionToken,
          if (_resumeJoin) 'resume': true,
        });
      }
    } catch (e) {
      _drop('تعذر الاتصال');
    }
  }

  void _startPulse() {
    _pulseTimer?.cancel();
    _micWatchdog?.cancel();
    // نبضة كل ثانيتين: الاتصال الميت (بلا أي رد ٦٫٥ ثانية) ينكشف بسرعة
    // ويرجع تلقائياً — السيرفر يحجز مكانك (والمايك) ١٠ ثواني بس، فلازم
    // نرجع قبلها (v6.58.91؛ قبل: ١٢ ثانية).
    _pulseTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (status != LinkStatus.online) {
        return;
      }
      final gap = DateTime.now().difference(_lastInbound);
      if (gap > Duration(seconds: _background ? 45 : 20)) {
        _drop('إعادة اتصال…');
        return;
      }
      _send('ping', {'background': _background});
    });
  }

  void _startMicWatchdog() {
    _micWatchdog?.cancel();
    _micWatchdog = Timer.periodic(
      const Duration(seconds: 2),
      (_) {
        if (status != LinkStatus.online) {
          return;
        }
        if (!joined) {
          return;
        }
        if (_allowedToSend && _localStream == null && _openingRtcMic == null &&
            !micNeedsSettings && !_micReleasedByMute) {
          unawaited(openMicrophone().then((ok) async {
            if (ok && _allowedToSend) {
              await _applyLocalAudio();
            }
          }));
        }
        unawaited(_syncPeers());
      },
    );
  }

  void ensureAlive() {
    if (status != LinkStatus.online) {
      reconnectNow();
      return;
    }
    final gap = DateTime.now().difference(_lastInbound);
    if (gap > const Duration(seconds: 3)) {
      _send('ping', {'background': _background});
      // Give the probe a chance to return after Android resumes timers.
      final before = _lastInbound;
      _netProbe?.cancel();
      _netProbe = Timer(const Duration(seconds: 5), () {
        if (!_disposed && status == LinkStatus.online && _lastInbound == before) reconnectNow();
      });
    }
  }

  void _closeVoicePeers() {
    for (final id in _peers.keys.toList()) { unawaited(_closePeer(id)); }
  }

  void _drop(String reason) {
    _closeVoicePeers();
    _subscription?.cancel();
    _subscription = null;
    // نسد السوكت القديم صراحةً (إذا بعده عايش) حتى السيرفر ما يبقي نسخة ثانية.
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _pulseTimer?.cancel();
    _micWatchdog?.cancel();
    if (_wantJoin) {
      _resumeJoin = true;
    }
    status = LinkStatus.offline;
    _syncWindowsDirectAudio();
    statusDetail = reason;
    notifyListeners();
    _retryTimer?.cancel();
    if (_closedByServer || _disposed) return;
    _retryCount += 1;
    // محاولات سريعة أول ١٠ ثواني (مهلة السيرفر) حتى ترجع لمكانك ومايكك
    // أول ما يرجع النت، وبعدها أبطأ (البطارية).
    final delay = switch (_retryCount) {
      1 => 0,
      2 => 700,
      3 || 4 || 5 || 6 => 1000,
      7 || 8 || 9 => 2000,
      _ => 4000,
    };
    _retryTimer = Timer(Duration(milliseconds: delay), connect);
  }

  void reconnectNow() {
    if (_closedByServer || _disposed) return;
    _closeVoicePeers();
    if (_wantJoin) {
      _resumeJoin = true;
    }
    _retryTimer?.cancel();
    _pulseTimer?.cancel();
    _micWatchdog?.cancel();
    _retryCount = 0;
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    status = LinkStatus.offline;
    _syncWindowsDirectAudio();
    notifyListeners();
    connect();
  }

  /// حقول الدخول المشتركة (الدخول الأول وإعادة الاتصال).
  Map<String, dynamic> _deviceJoinFields() => <String, dynamic>{
    'silenceFrames': false,
    'audioSeq': false,
    // صور وبصمات العام تجي رابط وتنسحب بطلب منفصل (ما تسد سوكت الصوت).
    'chatMediaRef': true,
  };

  void _send(String type, [Map<String, dynamic> data = const {}]) {
    final channel = _channel;
    if (channel == null || status != LinkStatus.online) {
      return;
    }
    try {
      channel.sink.add(jsonEncode({'type': type, ...data}));
    } catch (e) {
      _note('WebSocket send failed for $type: $e');
      _drop('إعادة اتصال…');
    }
  }

  void _onRaw(dynamic raw) {
    _retryCount = 0;
    if (raw is! String) {
      return;
    }
    Map<String, dynamic> message;
    try {
      message = Map<String, dynamic>.from(jsonDecode(raw.toString()) as Map);
    } catch (_) {
      return;
    }
    _lastInbound = DateTime.now();
    final type = (message['type'] ?? '').toString();
    switch (type) {
      case 'pong':
        break;
      case 'welcome':
        _setIce(message['iceServers']);
        break;
      case 'session':
        final tk = message['token']?.toString() ?? '';
        if (tk.isNotEmpty) {
          _sessionToken = tk;
        }
        return;
      case 'joined':
        _shareRepair = message['shareRepair'] == true;
        gatePending = false;
        _finishGateWait(true);
        _applyJoined(message);
        unawaited(_applySavedSpeakerDevice());
        break;
      /* ── بوابة الدخول ── */
      case 'gate.wait':
        gatePending = true;
        gateMessage = (message['message'] ?? 'يرجى الانتظار للموافقة')
            .toString();
        _finishJoinWait(false);
        notifyListeners();
        break;
      case 'gate.approved':
        gatePending = false;
        // الموافقة وصلت: نعيد طلب الدخول بنفس الاسم ثم نكمل الانتظار.
        if (name.isNotEmpty) {
          join(name, _myAvatar);
        }
        _finishGateWait(true);
        notifyListeners();
        break;
      case 'gate.request':
        final gateDevice = (message['deviceId'] ?? '').toString();
        if (gateDevice.isNotEmpty &&
            !gateRequests.any((request) => request.$1 == gateDevice)) {
          gateRequests.add((gateDevice, (message['name'] ?? 'زائر').toString()));
          notifyListeners();
        }
        break;
      case 'gate.closed':
        final closedDevice = (message['deviceId'] ?? '').toString();
        gateRequests.removeWhere((request) => request.$1 == closedDevice);
        notifyListeners();
        break;
      case 'royal.entry':
        if (joined && _royalEntryEvents && message['room'] == roomId) {
          final entryName = (message['name'] ?? '').toString().trim();
          if (entryName.isNotEmpty) {
            royalEntryName = entryName;
            royalEntryRevision++;
            notifyListeners();
          }
        }
        break;
      case 'roster':
        _applyRoster(message['members'], trackDmLeaves: true);
        break;
      case 'speaking':
        _applySpeaking(message['changes']);
        break;
      case 'toast':
        moderationNotice = (message['message'] ?? '').toString();
        moderationNoticeIsError = false;
        notifyListeners();
        break;
      case 'support.stops':
        final dev = (message['deviceId'] ?? '').toString();
        if (dev.isNotEmpty) {
          globalStopsByDevice[dev] = (
            dm: message['dm'] == true,
            camera: message['camera'] == true,
            all: message['all'] == true,
          );
          notifyListeners();
        }
        break;
      case 'mic.resume':
        // رجع الاتصال بعد انقطاع: السيرفر حجزلي مكاني على المايك، فنكمل
        // الصوت تلقائياً بلا ما أنزل وأصعد. إذا ضاع المكان نسكّر المايك.
        if (message['lost'] == true) {
          if (micOn) {
            unawaited(_forceMicOff());
          }
        } else {
          unawaited(_resumeMicAfterReconnect());
        }
        break;
      case 'mic.forceOff':
        // السيرفر نزّلنا من المايك (تغيّر إعداد التحدث أو صار بوقت).
        unawaited(_forceMicOff());
        moderationNotice = (message['message'] ?? 'نزلت من المايك').toString();
        moderationNoticeIsError = true;
        notifyListeners();
        break;
      case 'chat.cleared':
        chat = <ChatMessage>[];
        chatRevision++;
        welcomeCleared = true;
        notifyListeners();
        break;
      case 'ephemeral.image':
        final ephemeralId = (message['id'] ?? '').toString();
        final waiter = _ephemeralWaits[ephemeralId];
        if (waiter != null && !waiter.isCompleted) {
          waiter.complete(Map<String, dynamic>.from(message));
        }
        break;
      case 'dm.check.result':
      case 'registered.profile.data':
      case 'registered.profile.gallery.updated':
      case 'registered.profile.error':
        _completeRegisteredProfileRequest(message);
        break;
      case 'registered.profile.views.updated':
        final user = (message['user'] ?? '').toString().trim().toLowerCase();
        final count = (message['viewCount'] as num?)?.toInt();
        if (user.isNotEmpty && count != null && count >= 0) {
          registeredProfileViewCounts[user] = count;
          notifyListeners();
        }
        break;
      case 'chat':
        final messageJson = message['message'];
        if (messageJson is Map) {
          final chatMessage = ChatMessage.fromJson(
            Map<String, dynamic>.from(messageJson),
          );
          if (chatMessage.from == selfId &&
              chatMessage.mediaRef.isNotEmpty &&
              _recentSentImages.isNotEmpty) {
            _adoptSentImage(chatMessage.mediaRef, messageJson['mediaBytes']);
          }
          _absorbChat(chatMessage);
          // أحد ذكر اسمي بالعام (@اسمي): الهاتف يرج.
          final mine = name.trim();
          if (mine.isNotEmpty &&
              !chatMessage.system &&
              (chatMessage.from ?? '') != myDeviceId &&
              (chatMessage.mentions.contains(mine) ||
                  chatMessage.text.contains('@$mine'))) {
            // «الغاء تنبيهات تذكير الاسم» بالإعدادات يوقفها.
            unawaited(
              SharedPreferences.getInstance().then((prefs) {
                if (prefs.getBool('ui.muteName') != true) {
                  RoohKeepAlive.vibrate();
                }
              }),
            );
            unawaited(
              RoohAlertSounds.play(RoohAlert.mention, talking: _alertTalking, muted: () => deafened || selfVoiceMuted),
            );
          }
          // «تنبيهات الدخول والخروج» (إذا مفعّلة بالإعدادات).
          // انضم ← add.mp3 ، غادر ← leave.mp3.
          if (chatMessage.system && chatMessage.tone.isEmpty) {
            final joinedLine = chatMessage.text.contains('انضم الى الغرفة');
            final leftLine = chatMessage.text.contains('غادر الغرفة');
            if (joinedLine || leftLine) {
              unawaited(
                RoohAlertSounds.play(
                  joinedLine ? RoohAlert.join : RoohAlert.leave,
                  talking: _alertTalking, muted: () => deafened || selfVoiceMuted,
                ),
              );
            }
          }
        }
        break;
      case 'peer.left':
        final departedConnection = (message['id'] ?? '').toString();
        _closePeer(departedConnection);
        final departedDevice = (message['deviceId'] ?? '').toString();
        if (departedDevice.isNotEmpty) {
          unawaited(camera.onPeerLeft(departedDevice));
        }
        break;
      case 'mic.state':
        final wasAllowed =
            micMode == 'timed' &&
            hasTimedMicPermission(
              selfDeviceId: myDeviceId,
              holderId: micHolder,
              sharedIds: micShared,
            );
        final shapeBefore = _micShapeKey();
        micMode = (message['mode'] ?? 'open').toString();
        micSeconds = (message['seconds'] as num?)?.toInt() ?? 120;
        micHolder = (message['holder'] ?? '').toString();
        micHolderName = (message['holderName'] ?? '').toString();
        micShared = ((message['shared'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        micQueue = ((message['queue'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        micQueueNames = ((message['queueNames'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        micLeft = (message['left'] as num?)?.toInt() ?? 0;
        micUnlimited = message['unlimited'] == true;
        _checkMicSounds();

        // ✅ نحدّث الوقت الحي من السيرفر — حتى لو دخل متأخر يعرف كم باقي
        micLeftLive = micLeft;
        micClock.value = micLeftLive;

        _syncTimedMicAuthorization(wasAllowed: wasAllowed);
        _syncWindowsDirectAudio();

        // السيرفر يبث حالة المايك كل ثانية وصاحب الدور يحچي: إذا ما تغيّر غير
        // الوقت، العدّاد (micClock) يكفي — بلا إعادة بناء الغرفة كلها.
        if (_micShapeKey() != shapeBefore) {
          notifyListeners();
        }
        break;
      case 'mic.queued':
        notifyListeners();
        break;
      case 'room.style':
        roomPhoto = (message['photo'] ?? '').toString();
        roomNote = (message['note'] ?? '').toString();
        if (message['welcome'] != null) {
          roomWelcome = message['welcome'].toString();
        }
        if (message['cameraAllowed'] != null) {
          cameraAllowed = message['cameraAllowed'] != false;
        }
        notifyListeners();
        break;
      case 'room.settings':
        _applyRoomSettings(message['settings']);
        if (message['cameraAllowed'] != null) {
          cameraAllowed = message['cameraAllowed'] != false;
        }
        if (message['welcome'] != null) {
          roomWelcome = message['welcome'].toString();
        }
        notifyListeners();
        break;
      case 'signal':
        _note('signal in kind=${message['kind']}');
        unawaited(_onSignal(message).catchError((Object e) { _note('RTC signal: $e'); }));
        break;
      case 'error':
        error = message['message']?.toString();
        final code = (message['code'] ?? '').toString();
        if (isTerminalJoinErrorCode(code)) {
          joinError = error;
          joinErrorCode = code;
          gatePending = false;
          _finishGateWait(false);
          _finishJoinWait(false);
          _wantJoin = false;
          joined = false;
          _closeVoicePeers();
          notifyListeners();
          break;
        }
        if (code == 'registered_only' || code == 'bad_attachment') {
          moderationNotice = error;
          moderationNoticeIsError = true;
        }
        notifyListeners();
        break;
      case 'perms':
      case 'role.changed':
        myRank = (message['rank'] as num?)?.toInt() ?? myRank;
        _applyMyRoomPermissions(message['permissions']);
        canModerate = message['canModerate'] == true;
        canManageMods = message['canManageMods'] == true;
        isAppOwner = message['isAppOwner'] == true;
        isSupport = myRank == 8;
        notifyListeners();
        break;
      case 'denied':
        if ((message['action'] ?? '').toString() == 'login') {
          joinError = (message['text'] ?? 'خطأ بكلمة المرور').toString();
          joinErrorCode = 'bad_login';
          _finishJoinWait(false);
          _wantJoin = false;
          joined = false;
          _closeVoicePeers();
          members = const [];
          _membersById.clear();
          notifyListeners();
          break;
        }
        if ((message['action'] ?? '').toString() == 'account.list') {
          accountsList = [];
          accountsScope = 'room';
        }
        // السيرفر رفض رسالة خاص: نشيل نفس الرسالة اللي انرفضت (برقمها)،
        // والنافذة تطلع بصفحة الخاص نفسها إذا مفتوحة.
        if ((message['action'] ?? '').toString() == 'dm') {
          final ref = (message['clientRef'] ?? '').toString();
          if (ref.isEmpty) {
            _removePendingDm();
          } else {
            _removePendingDm(localId: ref);
          }
          final deniedText = (message['text'] ?? '').toString().trim();
          final peer = (message['to'] ?? '').toString();
          final open = dmOpenWith;
          if (open != null && (peer.isEmpty || peer == open)) {
            dmNotice = deniedText.isEmpty
                ? 'المستخدم لا يستقبل الرسائل الخاصة'
                : deniedText;
            dmNoticePeer = open;
            dmNoticeSeq += 1;
            notifyListeners();
            break;
          }
          if (message['code'] == 'dm_closed') { _notify(); break; }
        }
        moderationNotice = (message['text'] ?? 'صلاحيتك غير كافية').toString();
        moderationNoticeIsError = true;
        // تجاوز عدد الحسابات (ماسترية/ممبر…): تطلع نافذة منبثقة مثل
        // «الغرفة ممتلئة» مو إشعار صغير يروح.
        moderationNoticeAsDialog = (message['action'] ?? '')
            .toString()
            .startsWith('account.');
        notifyListeners();
        break;
      case 'member.warning':
        pendingWarning = (
          byName: (message['byName'] ?? '').toString(),
          text: (message['text'] ?? '').toString(),
        );
        notifyListeners();
        break;
      case 'photo.meta':
        final rid = (message['requestId'] ?? '').toString();
        final waiter = _photoWaiters.remove(rid);
        if (waiter != null && !waiter.isCompleted) {
          waiter.complete(Map<String, dynamic>.from(message));
        }
        break;
      case 'account.password.result':
      case 'registered.password.result':
        final waiter = _passwordWaiter;
        if (waiter != null && !waiter.isCompleted) {
          waiter.complete(Map<String, dynamic>.from(message));
        }
        break;
      case 'kicked':
        kickedReason = (message['message'] ?? 'انطردت من الغرفة').toString();
        _endModeratedSession();
        break;
      case 'banned':
        bannedReason = (message['message'] ?? 'أنت محظور').toString();
        joinErrorCode = message['scope'] == 'server'
            ? 'server_banned'
            : 'room_banned';
        _finishJoinWait(false);
        _endModeratedSession();
        break;
      case 'music.play':
        _songSession = message['session']?.toString() ?? '';
        unawaited(_syncPeers());
        final musicId = (message['id'] ?? '').toString();
        final ownerDevice = (message['byDevice'] ?? '').toString();
        RoomMusic.i.start(
          id: musicId,
          url: (message['url'] ?? '').toString(),
          title: (message['title'] ?? '').toString(),
          by: (message['by'] ?? '').toString(),
          at: (message['at'] ?? 0) as int,
          byDevice: ownerDevice,
          volume: (message['volume'] as num?)?.toDouble(),
          onNaturalEnd: ownerDevice == myDeviceId
              ? () => musicStop(musicId)
              : null,
        );
        notifyListeners();
        break;
      case 'tamra.play':
        // «الطمرة بدون هذا الشريط اصلاً»: نسمعها بس، ما نفتح RoomMusic.
        // «خلي الطمرة تطلع يمي هم، لا تخلي السيرفر يرسلها، يسمعوها من
        // عندي»: صاحبها يشغّلها من ملفه بجهازه (مو من السيرفر)، والباقين
        // من السيرفر مثل قبل.
        if ((message['byDevice'] ?? '').toString() == myDeviceId) {
          _tamraSession = '';
          unawaited(_syncPeers());
          unawaited(_playOwnTamra((message['session'] ?? '').toString()));
          break;
        }
        _tamraSession = (message['session'] ?? '').toString();
        unawaited(_syncPeers());
        break;
      case 'tamra.stop':
        final endedTamra = (message['session'] ?? '').toString();
        if (endedTamra.isEmpty || endedTamra == _ownTamraSession ||
            (message['byDevice'] ?? '').toString() == myDeviceId) {
          unawaited(_stopOwnTamra());
        }
        if (endedTamra.isEmpty || endedTamra == _tamraSession) {
          _tamraSession = '';
          unawaited(_syncPeers());
        }
        break;
      case 'music.duration':
        if (_songSession == message['session']) {
          RoomMusic.i.setDuration((message['durationMs'] as num?)?.toInt() ?? 0);
        }
        break;
      case 'share.volume':
        final shareOwner = (message['id'] ?? '').toString();
        final level = (message['volume'] as num?)?.toDouble();
        if (shareOwner.isNotEmpty && level != null) {
          _setRemoteShareVolume(shareOwner, level);
        }
        break;
      case 'music.volume':
        final volume = (message['volume'] as num?)?.toDouble();
        if (volume != null) {
          unawaited(RoomMusic.i.setVolume(volume));
          for (final key in ['@music:$_songSession', '@music:$_tamraSession']) {
            for (final t in _peers[key]?.remoteAudioTracks ?? <MediaStreamTrack>{}) {
              unawaited(Helper.setVolume(volume,t).catchError((Object _) {}));
            }
          }
          notifyListeners();
        }
        break;
      case 'music.stop':
        final stoppedId = (message['id'] ?? '').toString();
        if (stoppedId.isEmpty || stoppedId == RoomMusic.i.currentId) {
          _songSession = '';
          unawaited(_syncPeers());
          RoomMusic.i.stop();
          notifyListeners();
        }
        break;
      case 'room.moved':
        roomCountry = (message['country'] ?? roomCountry).toString();
        notifyListeners();
        break;
      case 'room.renamed':
        roomName = (message['name'] ?? roomName).toString();
        notifyListeners();
        break;
      case 'camera.allow':
        cameraAllowed = message['allow'] != false;
        if (!cameraAllowed) {
          unawaited(camera.stop());
        }
        notifyListeners();
        break;
      case 'camera.off':
        unawaited(camera.stop());
        camera.lastError = (message['reason'] ?? '').toString();
        notifyListeners();
        break;
      case 'camera.watch':
        camera.onWatchRequest(
          (message['fromDevice'] ?? '').toString(),
          (message['fromName'] ?? '').toString(),
          (message['room'] ?? '').toString(),
        );
        notifyListeners();
        break;
      case 'camera.approved':
        unawaited(camera.onApproved((message['fromDevice'] ?? '').toString()));
        notifyListeners();
        break;
      case 'camera.denied':
        unawaited(
          camera.onRemoteDenied(
            (message['fromDevice'] ?? '').toString(),
            reason: (message['reason'] ?? '').toString(),
            message: (message['message'] ?? '').toString(),
          ),
        );
        break;
      case 'camera.unwatch':
        unawaited(
          camera.onViewerLeft((message['fromDevice'] ?? '').toString()),
        );
        notifyListeners();
        break;
      case 'camera.signal':
        final d = message['data'];
        unawaited(
          camera.onSignal(
            (message['fromDevice'] ?? '').toString(),
            d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{},
          ),
        );
        break;
      case 'dm':
        _applyDm(message);
        break;
      case 'dm.cleared':
        /* السيرفر محى السجل — نأكد إنه ما رجع. */
        final withDevice = (message['with'] ?? '').toString();
        if (!_openDmTabs.contains(withDevice) && dmOpenWith != withDevice && (dmUnread[withDevice] ?? 0) == 0) {
          dms.remove(withDevice);
          dmUnread.remove(withDevice);
        }
        notifyListeners();
        break;
      case 'camera.closed':
        /* ═══════════ تم غلق الكامرة ═══════════
         *
         * المستخدم: «خلي لمن اسد كامرة يظهر عندهم تم غلق الكامرة».
         */
        camera.onRemoteClosed(
          (message['deviceId'] ?? '').toString(),
          (message['message'] ?? 'تم غلق الكامرة').toString(),
        );
        break;
      case 'dm.history':
        _applyDmHistory(message);
        break;
      case 'roomlog':
        _applyRoomLog(message);
        break;
      case 'member.info':
        _applyModeratorMemberInfo(message);
        break;
      case 'bans':
        _applyBans(message);
        break;
      case 'stoppedList':
        _applyStopped(message);
        break;
      case 'accounts':
        _applyAccounts(message);
        break;
      case 'loggedIn':
        final displayName = message['displayName'] ?? message['user'];
        if (displayName is String && displayName.isNotEmpty) name = displayName;
        accountUser = (message['user'] ?? '').toString();
        moderationNotice =
            '🔑 دخلت بحساب ${message['user']} — ${message['rankName'] ?? ''}';
        moderationNoticeIsError = false;
        notifyListeners();
        break;
      case 'loggedOut':
        accountUser = null;
        notifyListeners();
        break;
      case 'stopped':
        stopped = true;
        stoppedReason = (message['reason'] ?? '').toString();
        stopScopes = _parseStopScopes(message['scopes']);
        // نافذة «تم ايقافك من قبل…» مثل المرجع بدل إشعار صغير.
        pendingStopNotice = (
          byName: (message['byName'] ?? '').toString(),
          minutes: (message['minutes'] as num?)?.toInt() ?? 0,
          scopes: stopScopes.toList(),
        );
        if (stoppedTalk) {
          unawaited(_forceMicOff());
        }
        notifyListeners();
        break;
      case 'unstopped':
        /* «من شخص يوقفني ويفك الايقاف يظهر العلامة المنبثقة تم الغاء ايقافك
         * وتحته يمكنك التحدث الان أو يمكنك فتح الكامرا … كلمن حسب مالته». */
        final liftedScopes = ((message['scopes'] as List?) ?? const [])
            .map((scope) => scope.toString())
            .toSet();
        if (liftedScopes.isEmpty) liftedScopes.addAll(stopScopes);
        stopped = false;
        stopScopes = <String>{};
        stoppedReason = '';
        final serverNotice = (message['message'] ?? '').toString();
        moderationNotice = serverNotice.startsWith('تم الغاء ايقافك')
            ? serverNotice
            : unstopNoticeText(liftedScopes);
        moderationNoticeIsError = false;
        moderationNoticeAsDialog = true;
        notifyListeners();
        break;
      case 'bans.changed':
        bannedCount = (message['count'] as num?)?.toInt() ?? bannedCount;
        notifyListeners();
        break;
    }
  }

  int myRank = 1;
  Map<String, bool> myRoomPermissions = <String, bool>{};

  bool _disposed = false;

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }

  /// 6.59.84: ترتيب «نزل من المايك» يتحدّث ويا كل تحديث (أغلب التحديثات
  /// تنادي notifyListeners مباشرة — بالهاتف جان ما يتحدّث أبد).
  @override
  void notifyListeners() {
    if (!_disposed) _trackMicHistory();
    super.notifyListeners();
  }

  /* 6.59.81 ترتيب قائمة الأعضاء: اللي صعد المايك ونزل يبقى تحت المايك
   * (الأحدث نزولاً أول) — مو يرجع لمكانه القديم. نتابعها هنا (مو بالقائمة)
   * حتى لو القائمة مسدودة وقت الصعود والنزول. */
  final Set<String> _micWasOnDevices = <String>{};
  final Map<String, int> micLeftAt = <String, int>{};
  int _micLeftSeq = 0;

  void _trackMicHistory() {
    if (members.isEmpty) {
      _micWasOnDevices.clear();
      micLeftAt.clear();
      return;
    }
    final present = <String>{};
    for (final member in members) {
      final device = member.deviceId;
      if (device.isEmpty) continue;
      present.add(device);
      final on = memberIsCurrentlyOnMic(
        mode: micMode,
        deviceId: device,
        muted: device == myDeviceId ? !micOn : member.muted,
        stopped: member.stopped,
        speaking: member.speaking,
        holderId: micHolder,
        sharedIds: micShared,
      );
      if (on) {
        _micWasOnDevices.add(device);
        micLeftAt.remove(device);
      } else if (_micWasOnDevices.remove(device)) {
        micLeftAt[device] = ++_micLeftSeq;
      }
    }
    _micWasOnDevices.removeWhere((device) => !present.contains(device));
    micLeftAt.removeWhere((device, _) => !present.contains(device));
  }

  @visibleForTesting
  String? get debugSessionToken => _sessionToken;
  @visibleForTesting
  void debugSetSessionToken(String t) => _sessionToken = t;

  bool canModerate = false;
  bool canManageMods = false;
  bool isAppOwner = false;
  bool roomPermission(String key, {required bool legacyFallback}) {
    // الدعم الفني وصاحب البرنامج: كل الصلاحيات دائماً (نفس قاعدة السيرفر)،
    // حتى لو خريطة الصلاحيات ما وصلت أو وصلت ناقصة.
    if (myRank >= 8 || isSupport || isAppOwner) {
      return true;
    }
    return myRoomPermissions.containsKey(key)
        ? myRoomPermissions[key] == true
        : legacyFallback;
  }
  bool get canManageRoomSettings => roomPermission(
    'settings',
    legacyFallback:
        myRank >= 4,
  );

  String myDeviceId = '';
  int bannedCount = 0;

  String? moderationNotice;
  bool moderationNoticeIsError = false;
  bool moderationNoticeAsDialog = false;

  String? kickedReason;
  String? joinError;
  String? joinErrorCode;

  bool _closedByServer = false;

  bool isSupport = false;

  String get selfDeviceId => myDeviceId;

  /// اسمي أنا — حتى رسائلي بالخاص تنكتب باسمي مو «أنت».
  String get myName => name;

  final Map<String, List<Map<String, dynamic>>> dms =
      <String, List<Map<String, dynamic>>>{};
  final Map<String, Member> dmContacts = <String, Member>{};

  final Map<String, int> dmUnread = <String, int>{};

  String? dmOpenWith;
  String? bannedReason;

  List<Map<String, dynamic>> roomLog = [];
  String roomLogRoomName = '';
  bool roomLogLoading = false;

  final Map<String, Completer<Map<String, String>>>
  _pendingModeratorMemberInfo = {};

  List<Map<String, dynamic>> banList = [];
  bool banListLoading = false;

  bool stopped = false;
  ({String byName, int minutes, List<String> scopes})? pendingStopNotice;

  /// أنواع الإيقاف الحالية (chat/talk/dm/camera). فاضية مع stopped = كلي.
  Set<String> stopScopes = <String>{};
  bool _stoppedFor(String scope) =>
      stopped && (stopScopes.isEmpty || stopScopes.contains(scope));
  bool get stoppedChat => _stoppedFor('chat');
  bool get stoppedTalk => _stoppedFor('talk');
  bool get stoppedDm => _stoppedFor('dm');
  bool get stoppedCamera => _stoppedFor('camera');

  static Set<String> _parseStopScopes(Object? raw) => raw is List
      ? raw
            .map((e) => e.toString())
            .where((e) => const {'chat', 'talk', 'dm', 'camera'}.contains(e))
            .toSet()
      : <String>{};
  String stoppedReason = '';
  List<Map<String, dynamic>> stoppedList = [];

  String? accountUser;

  /// حرف «p» من المرجع (xpvt.png): يطلع **بس** إذا رتبة موقفة خاص
  /// هذا الشخص (إيقاف «الرسائل الخاصة» أو إيقاف كلي). إذا الشخص سكّر
  /// خاصه من إعداداته ما يطلع شي.
  bool dmClosedFor(Member m) => m.dmStopped;

  /// هل إعداد «التحدث» بالغرفة يسمحلي أصعد المايك؟ نفس قاعدة السيرفر
  /// (policyAllows) — إذا لا، زر المايك يصير رمادي وما ينضغط.
  bool get canTalkByPolicy {
    final policy = (roomSettings['talkPolicy'] ?? 'everyone').toString();
    if (policy == 'everyone') {
      return true;
    }
    if (policy == 'none') {
      return false;
    }
    if (policy == 'moderators') {
      return myRank >= 2;
    }
    if (myRank >= 2) {
      return true;
    }
    if ((accountUser ?? '').trim().isNotEmpty) {
      return true;
    }
    for (final m in members) {
      if (m.deviceId == myDeviceId) {
        return m.registered;
      }
    }
    return false;
  }

  List<Map<String, dynamic>> accountsList = [];
  String accountsScope = 'all';

  (String, String)? _pendingLogin;
  (String, String, String)? _pendingRegisteredLogin;

  void queueLogin(String user, String pass, {bool allowEmptyPass = false}) {
    final u = user.trim();
    if (u.isEmpty || (pass.isEmpty && !allowEmptyPass)) {
      return;
    }
    _sessionToken = null;
    _pendingRegisteredLogin = null;
    _pendingLogin = (u, pass);
  }

  void queueRegisteredLogin(String user, String pass, [String roomPass = '']) {
    final u = user.trim();
    if (u.isEmpty || pass.isEmpty) {
      return;
    }
    _sessionToken = null;
    _pendingLogin = null;
    _pendingRegisteredLogin = (u, pass, roomPass);
  }

  void clearPendingLogin() {
    _pendingLogin = null;
    _pendingRegisteredLogin = null;
    _sessionToken = null;
  }

  String? _pendingOwnerCode;

  void queueOwnerClaim(String? code) {
    _pendingOwnerCode = (code == null || code.trim().isEmpty)
        ? null
        : code.trim();
  }

  bool get hasPendingOwnerClaim => _pendingOwnerCode != null;
  bool get hasPendingLogin => _pendingLogin != null;

  void updateAccount({
    required String user,
    String? pass,
    String? displayName,
    String? rank,
    bool? deviceLockEnabled,
    Map<String, bool>? permissions,
  }) {
    _send('account.update', {
      'user': user,
      if (pass case final passValue? when passValue.isNotEmpty)
        'pass': passValue,
      'displayName': ?displayName,
      'rank': ?rank,
      'deviceLockEnabled': ?deviceLockEnabled,
      'permissions': ?permissions,
    });
  }

  String get myRankName => switch (myRank) {
    9 => 'صاحب البرنامج',
    8 => 'دعم فني',
    7 => 'ROOT',
    6 => 'صاحب الروم',
    5 => 'ماستر بنت',
    4 => 'ماستر',
    3 => 'سوبر أدمن',
    2 => 'أدمن',
    _ => 'عضو',
  };

  static String rankBadge(int rank) => '';

  static int rankColor(int rank, {bool support = false}) {
    if (support) {
      return 0xFF10B981;
    }
    return switch (rank) {
      7 => 0xFFFF8C00,
      6 => 0xFFFFD700,
      5 => 0xFF10B981,
      4 => 0xFFFF9800,
      3 => 0xFFEF4444,
      2 => 0xFF22C55E,
      _ => 0xFF1F2937,
    };
  }

  Future<void> _forceMicOff() async {
    if (!micOn) {
      return;
    }
    try {
      await toggleMic();
    } catch (_) {}
  }

  Future<void> _resumeMicAfterReconnect() async {
    if (!joined) {
      return;
    }
    if (!micOn) {
      final ok = await openMicrophone();
      if (!ok) {
        _send('mic', {'muted': true});
        return;
      }
      micOn = true;
      notifyListeners();
    }
    try {
      await _applyLocalAudio();
    } catch (e) {
      _note('resumeMic applyLocalAudio ERROR: $e');
    }
    notifyListeners();
  }

  bool _autoTakingMic = false;

  /// آخر مرة طفّيت المايك بيدي — ما نرجّع نشغّله تلقائياً بهاي اللحظة
  /// (لحد ما يوصل رد السيرفر إني نزلت).
  int _userMicOffAt = 0;

  /// صاعد بالمايك حسب السيرفر (صاحب الدور أو مشترك) — للزر يبين مضغوط حتى
  /// لو صعدت بالدور.
  bool get onMicByServer =>
      micMode == 'timed' &&
      myDeviceId.isNotEmpty &&
      (micHolder == myDeviceId ||
          micShared.contains(myDeviceId) ||
          // بالدور: الزر يبين مضغوط نفس ما أكون صاعد.
          micQueue.contains(myDeviceId));

  /// ضغطت المايك والمايك بعده دينفتح (الطلب راح للسيرفر سلفاً).
  bool _micPressPending = false;

  Future<void> _autoTakeMic() async {
    if (micOn || _autoTakingMic || _micPressPending) {
      return;
    }
    if (stoppedTalk) {
      return;
    }
    _autoTakingMic = true;
    try {
      await _autoTakeMicImpl();
    } finally {
      _autoTakingMic = false;
    }
  }

  Future<void> _autoTakeMicImpl() async {
    final ok = await openMicrophone();
    if (!ok) {
      _windowsBroadcastRequested = false;
      _syncWindowsDirectAudio();
      _note('autoTakeMic: mic open failed');
      return;
    }
    _beginMicTurn();
    _send('mic', {'muted': false});
    try {
      await _applyLocalAudio();
    } catch (e) {
      _note('autoTakeMic applyLocalAudio ERROR: $e');
    }
    notifyListeners();
  }

  void _syncTimedMicAuthorization({required bool wasAllowed}) {
    if (micMode != 'timed') {
      return;
    }
    // صعدت بالدور (أو أحد صعّدني) والمايك عندي مطفي: يشتغل فوراً — حتى لو
    // جانت عندي صلاحية من قبل (مثلاً رجعت من انقطاع).
    if (shouldAutoStartTimedMic(
          selfDeviceId: myDeviceId,
          holderId: micHolder,
          sharedIds: micShared,
          wasAllowed: false,
          micOn: micOn,
          stopped: stopped,
        ) &&
        !_autoTakingMic &&
        DateTime.now().millisecondsSinceEpoch - _userMicOffAt > 4000) {
      unawaited(_autoTakeMic());
      return;
    }
    if (shouldForceOffTimedMic(
      selfDeviceId: myDeviceId,
      holderId: micHolder,
      sharedIds: micShared,
      micOn: micOn,
    )) {
      unawaited(_forceMicOff());
    }
  }

  void loginWithAccount(String user, String pass) {
    queueLogin(user, pass);
    _send('login', {'user': user, 'pass': pass});
  }

  void logoutAccount() {
    _send('logout', {'user': accountUser ?? ''});
    clearPendingLogin();
    unawaited(clearSavedAccount());
    accountUser = null;
    notifyListeners();
  }

  void createAccount({
    required String user,
    required String pass,
    required String rank,
    String? roomId,
    String displayName = '',
    bool deviceLockEnabled = false,
    Map<String, bool>? permissions,
  }) {
    _send('account.create', {
      'user': user,
      'pass': pass,
      'rank': rank,
      'roomId': roomId,
      'displayName': displayName,
      'deviceLockEnabled': deviceLockEnabled,
      'permissions': ?permissions,
    });
  }

  void requestAccounts() {
    accountsList = [];
    accountsScope = 'room';
    notifyListeners();
    _send('account.list', {});
  }

  void removeAccount(String user) => _send('account.remove', {'user': user});
  void freeAccount(String user) => _send('account.free', {'user': user});

  /// scope: all (كلي) | chat (الرسائل العامة) | talk (التحدث) |
  /// dm (الرسائل الخاصة) | camera (الكاميرا).
  void stopMember(
    String targetDevice, {
    String reason = '',
    int minutes = 0,
    String scope = 'all',
  }) {
    _send('stop', {
      'targetDevice': targetDevice,
      'reason': reason,
      'scope': scope,
      if (minutes > 0) 'minutes': minutes,
    });
  }

  void unstopMember(String targetDevice) {
    _send('unstop', {'targetDevice': targetDevice});
  }

  void requestStopped() => _send('stops', {});

  void _applyStopped(Map<String, dynamic> message) {
    final list = message['list'];
    stoppedList = list is List
        ? list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : [];
    final mine = stoppedList.any((s) => s['deviceId'] == myDeviceId);
    if (mine && !stopped) {
      stopped = true;
    }
    notifyListeners();
  }

  void rememberDmContact(Member member) {
    if (member.deviceId.isEmpty || member.deviceId == selfDeviceId) {
      return;
    }
    dmContacts[member.deviceId] = member;
  }

  void sendDm(String toDevice, String text) {
    final t = text.trim();
    if (t.isEmpty || toDevice.isEmpty) {
      return;
    }
    final target = members.where((m) => m.deviceId == toDevice).firstOrNull;
    if (target != null) {
      rememberDmContact(target);
    }
    final localId = _addPendingDm(toDevice, <String, dynamic>{'text': t});
    // رقم الرسالة يرجع ويا نسخة السيرفر (أو الرفض) — نفس الرسالة بالضبط.
    _send('dm', {'to': toDevice, 'text': t, 'clientRef': ?localId});
  }

  /* ═══ رفض رسالة خاص بنافذة بصفحة الخاص (v6.58.91) ═══
   * «اذا شخص غالق خاصة … لمن ارسلة تظهر علامة منبثقة المستخدم لا يستقبل
   * الرسائل الخاصة». الرسالة اللي انرفضت تنشال، والمربع يبقى يكتب ويرسل
   * (ما يعلك ولا يضل يحمّل). صفحة الخاص تطلّع النافذة لمن يتغيّر الرقم. */
  String dmNotice = '';
  String dmNoticePeer = '';
  int dmNoticeSeq = 0;

  // تبقى الرسالة خارج سجل الخاص إلى أن يؤكّدها السيرفر.
  int _dmLocalSeq = 0;
  final Map<String, Timer> _dmPendingTimers = <String, Timer>{};

  final _pendingDmById = <String, Map<String, dynamic>>{};

  String? _addPendingDm(String toDevice, Map<String, dynamic> body, {bool armTimer = true}) {
    if (!joined || status != LinkStatus.online || wipeDms || dmPeersLeft.contains(toDevice)) {
      return null;
    }
    final id = 'dm-local-${++_dmLocalSeq}';
    _pendingDmById[id] = {...body, 'to': toDevice};
    if (armTimer) {
      _armPendingDm(id);
    }
    return id;
  }

  /// مهلة الرسالة المعلّقة: إذا ما رجعت نسخة السيرفر خلال ٢٠ ثانية تنشال.
  /// (الصورة: المهلة تبدي بعد ما يخلص رفعها، مو من لحظة الاختيار.)
  void _armPendingDm(String localId) {
    _dmPendingTimers.remove(localId)?.cancel();
    _dmPendingTimers[localId] = Timer(const Duration(seconds: 20), () {
      _dmPendingTimers.remove(localId);
      if (_removePendingDm(localId: localId)) {
        moderationNotice = 'ما وصلت الرسالة الخاصة — تأكد من النت وحاول مرة ثانية';
        moderationNoticeIsError = true;
        _notify();
      }
    });
  }

  /// يشيل رسالة خاص معلّقة (بمعرّفها، أو آخر وحدة إذا ما انطى معرّف).
  bool _removePendingDm({String? localId}) {
    final id = localId ?? _pendingDmById.keys.lastOrNull;
    if (id == null) {
      return false;
    }
    _dmPendingTimers.remove(id)?.cancel();
    return _pendingDmById.remove(id) != null;
  }

  /// السيرفر يدعم الصورة المؤقتة بالخاص (v6.58.90).
  bool serverDmEphemeral = false;

  /// صورة بالخاص (نفس صورة العام: للأسماء المسجلة، أقل من 400KB).
  /// تنرفع بطلب لحاله (الصوت ما يوكف) وبعدين رسالة صغيرة بالسوكت.
  /// [ephemeralSeconds] > 0 = صورة مؤقتة: تنفتح مرة وحدة وتتدمر (الصورة
  /// نفسها ما تنحفظ حتى عند المرسل).
  Future<bool> sendDmImage(
    String toDevice, {
    required String media,
    required String mime,
    int ephemeralSeconds = 0,
  }) async {
    if (toDevice.isEmpty || media.isEmpty || !joined) {
      return false;
    }
    final ephemeral = ephemeralSeconds > 0;
    if (ephemeral && !serverDmEphemeral) {
      return false;
    }
    final target = members.where((m) => m.deviceId == toDevice).firstOrNull;
    if (target != null) {
      rememberDmContact(target);
    }
    final separate = canUploadSeparately;
    final localId = _addPendingDm(
      toDevice,
      ephemeral
          ? <String, dynamic>{
              'kind': 'ephemeral',
              'ephemeralSeconds': ephemeralSeconds,
              'mime': mime,
              'text': '📷 صورة مؤقتة',
            }
          : <String, dynamic>{
              'kind': 'image',
              'media': media,
              'mime': mime,
              'text': '',
            },
      armTimer: !separate,
    );
    final ephemeralFields = ephemeral
        ? <String, dynamic>{
            'ephemeral': true,
            'ephemeralSeconds': ephemeralSeconds,
          }
        : const <String, dynamic>{};
    if (separate) {
      List<int> bytes;
      try {
        bytes = base64Decode(media);
      } catch (_) {
        bytes = const <int>[];
      }
      final uploadId = await _uploadMedia(bytes, mime);
      if (uploadId == null) {
        if (localId != null && _removePendingDm(localId: localId)) {
          _notify();
        }
        return false;
      }
      if (localId != null) {
        _armPendingDm(localId);
      }
      _send('dm', {
        'to': toDevice,
        'kind': 'image',
        'uploadId': uploadId,
        'mime': mime,
        'text': '',
        ...ephemeralFields,
        'clientRef': ?localId,
      });
      return true;
    }
    _send('dm', {
      'to': toDevice,
      'kind': 'image',
      'media': media,
      'mime': mime,
      'text': '',
      ...ephemeralFields,
      'clientRef': ?localId,
    });
    return true;
  }

  /* ═══════════ «هذا المستخدم غادر الغرفة» بالخاص ═══════════
   * لمن صاحب المحادثة يطلع من الغرفة (بعد مهلة الـ30 ثانية إذا النت
   * انقطع): ينضاف سطر «هذا المستخدم غادر الغرفة» ومربع الكتابة يصير رمادي.
   * ولمن يرجع ويطبلك خاص من جديد: صفحة خاص جديدة (القديمة تنمسح). */
  final Set<String> dmPeersLeft = <String>{};
  final Map<String, int> _dmResetAt = <String, int>{};

  /// صاحب المحادثة موجود بالغرفة هسه؟ (إذا اتصالي أنا مقطوع نعتبره موجود
  /// حتى ما يتسكر المربع بالغلط.)
  /* «من داحجي وية شخص خاص ويغادر الغرفة مربع الكتابة يصير رمادي ويكتب
   * المستخدم غادر»: يطلع من الغرفة، أو يسد التطبيق/يطيح نته (السيرفر يخليه
   * بالقائمة «منقطع» 30 ثانية) — مربع الكتابة يصير رمادي فوراً. إذا رجع
   * خلال المهلة يرجع المربع طبيعي. */
  bool dmPeerPresent(String deviceId) {
    if (!joined || status != LinkStatus.online) {
      return !dmPeersLeft.contains(deviceId);
    }
    return memberByDevice(deviceId)?.offline == false;
  }

  void _trackDmPeerPresence(Set<String> previous) {
    if (!joined || wipeDms) {
      return;
    }
    final present = {for (final m in members) m.deviceId};
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final entry in dms.entries) {
      final peer = entry.key;
      if (peer.isEmpty || peer == selfDeviceId) {
        continue;
      }
      if ((entry.value.isEmpty && !_openDmTabs.contains(peer)) || dmPeersLeft.contains(peer)) {
        continue;
      }
      if (!previous.contains(peer) || present.contains(peer)) {
        continue;
      }
      _historyRequests.remove(peer);
      _loadedDmHistory.remove(peer);
      dmPeersLeft.add(peer);
      entry.value.add(<String, dynamic>{
        'system': 'left',
        'from': '',
        'text': 'هذا المستخدم غادر الغرفة',
        'at': now,
        'local': true,
      });
    }
  }

  /// ينسى إنه غادر (حذف المحادثة).
  void forgetDmPeerLeft(String deviceId) {
    dmPeersLeft.remove(deviceId);
    _dmResetAt.remove(deviceId);
  }

  /// يمحو سجل المحادثة من السيرفر — حتى ما ترجع بعد الحذف.
  final dmReadingPositions = <String, (Map<String, dynamic>, double)>{};
  bool _liveChatOnly = false;
  final _historyRequests = <String, DateTime>{};
  final _loadedDmHistory = <String>{};
  final _openDmTabs = <String>{};

  void clearDm(String withDevice) {
    if (withDevice.isEmpty) {
      return;
    }
    dmReadingPositions.remove(withDevice);
    _historyRequests.remove(withDevice);
    _loadedDmHistory.remove(withDevice);
    _openDmTabs.remove(withDevice);
    _send('dm.tab', {'with': withDevice, 'open': false});
    _send('dm.clear', {'with': withDevice});
  }

  void requestDmHistory(String withDevice) {
    if (_liveChatOnly) return;
    final now = DateTime.now();
    final previous = _historyRequests[withDevice];
    if (previous != null && now.difference(previous) < const Duration(seconds: 8)) {
      return;
    }
    _historyRequests[withDevice] = now;
    _send('dm.history', {'with': withDevice});
  }

  Future<Map<String,dynamic>> checkDm(String peer) =>
      _requestRegisteredProfile('dm.check', {'with':peer});

  bool canReadDepartedDm(String deviceId) =>
      dms.containsKey(deviceId) && !dmPeerPresent(deviceId);

  void openDm(String deviceId, {bool readOnly = false}) {
    /* ⚠️ **ما نفتح خاص مع نفسنا.**
     *
     * المستخدم: «اكو خطأ صاير، وين اكو واحد يطب لنفسه خاص؟»
     *
     * السبب: ما كان عندنا أي حماية — لو وصل `deviceId` يساوي جهازنا،
     * نفتح محادثة بيننا وبين نفسنا. صار ممكن من قائمة المحادثات
     * (صندوق الرسائل) اللي تعرض كل الأجهزة، بضمنها جهازنا.
     */
    if (deviceId.isEmpty || deviceId == selfDeviceId) {
      return;
    }
    _openDmTabs.add(deviceId);
    dms.putIfAbsent(deviceId, () => <Map<String, dynamic>>[]);
    if (!readOnly) _send('dm.tab', {'with': deviceId, 'open': true});
    dmOpenWith = deviceId;
    dmUnread[deviceId] = 0;
    if (!readOnly && !_loadedDmHistory.contains(deviceId)) requestDmHistory(deviceId);
    _dmUiUpdates.run(notifyListeners);
  }

  void closeDm() {
    dmOpenWith = null;
    _dmUiUpdates.run(notifyListeners);
  }

  int get dmUnreadTotal => dmUnread.values.fold(0, (a, b) => a + b);

  void _applyDm(Map<String, dynamic> message) {
    if (wipeDms) {
      return;
    }
    final from = (message['from'] ?? '').toString();
    final to = (message['to'] ?? '').toString();
    final mine = selfDeviceId;
    final other = from == mine ? to : from;
    if (other.isEmpty) {
      return;
    }
    if (dmPeersLeft.contains(other)) {
      // رجع للغرفة وانفتح خاص من جديد: صفحة جديدة (القديمة وسطر «غادر» تنشال).
      dmPeersLeft.remove(other);
      dms[other] = <Map<String, dynamic>>[];
      _dmResetAt[other] = (message['at'] as num?)?.toInt() ?? 0;
    }
    final list = dms.putIfAbsent(other, () => <Map<String, dynamic>>[]);
    if (from == mine) {
      final ref = message['clientRef']?.toString();
      final pending = ref == null ? null : _pendingDmById[ref];
      if (pending != null && pending['to'] == other) {
        _removePendingDm(localId: ref);
        message = Map<String, dynamic>.from(message)..remove('clientRef');
        if (message['kind'] == 'image' && (message['media'] ?? '') == '' && pending['media'] != null) {
          message['media'] = pending['media'];
        }
      }
    }
    if (list.any((e) => e['from'] == message['from'] &&
        e['at'] == message['at'] && e['text'] == message['text'])) {
      return;
    }
    list.add(Map<String, dynamic>.from(message));
    while (list.length > 300) {
      list.removeAt(0);
    }
    if (from != mine && dmOpenWith != other) {
      dmUnread[other] = (dmUnread[other] ?? 0) + 1;
    }
    if (from != mine) {
      unawaited(
        RoohAlertSounds.play(RoohAlert.privateMessage, talking: _alertTalking, muted: () => deafened || selfVoiceMuted),
      );
    }
    _scheduleChatUpdate(privateMessage: true);
  }

  /// أنا على المايك هسه (للخيار «الغاء التنبيهات الصوتية اثناء التحدث»).
  bool get _alertTalking => onMic || (micMode == 'timed' && (iHoldMic || iShareMic));

  void _applyDmHistory(Map<String, dynamic> message) {
    if (wipeDms) {
      return;
    }
    final withDev = (message['with'] ?? '').toString();
    final list = message['list'];
    if (!_openDmTabs.contains(withDev) || list is! List) {
      return;
    }
    // غادر: نبقي المحادثة مثل ما هي ويا سطر «غادر» (ما نبدّلها بالسجل).
    if (dmPeersLeft.contains(withDev)) {
      return;
    }
    _historyRequests.remove(withDev);
    _loadedDmHistory.add(withDev);
    final resetAt = _dmResetAt[withDev] ?? 0;
    final history = list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => ((e['at'] as num?)?.toInt() ?? 0) >= resetAt)
        .toList();
    final current = dms[withDev] ?? const <Map<String, dynamic>>[];
    final isActive = dmOpenWith == withDev || (dmUnread[withDev] ?? 0) > 0;
    final next = _mergeDmMessages(history, current, keepLocal: isActive);
    // نفس الرسائل بنفس الترتيب: ما نبدّل شي (الصفحة ما تنبني من جديد).
    if (_sameDmMessages(next, current)) {
      return;
    }
    dms[withDev] = next;
    notifyListeners();
  }

  String _dmMessageKey(Map<String, dynamic> message) =>
      '${message['from']}|${message['at']}|${message['text']}';

  /* ═══ «الخاص … ماريد اي تعليك او صفحة تتحدث من كيفة» (v6.58.91) ═══
   * لمن ينفتح الخاص يوصل سجله من السيرفر. قبل: كل رسائل السجل تاخذ مكان
   * اللي بالصفحة (نسخ جديدة)، فالمحادثة كلها تنبني وتنرسم من جديد (ترمش
   * كأنها تتحدث لحالها)، والترتيب بالوقت يحرّك رسائل من مكانها. هسه:
   * الرسالة الموجودة تبقى نفسها (نفس الرسمة)، الناقصة بس تنضاف، ترتيب
   * السيرفر يبقى، والمعلّقة (بعدها تنرسل) تبقى آخر شي. */
  List<Map<String, dynamic>> _mergeDmMessages(
    List<Map<String, dynamic>> history,
    List<Map<String, dynamic>> current, {
    bool keepLocal = true,
  }) {
    final byKey = <String, Map<String, dynamic>>{};
    for (final message in current) {
      if (message['pending'] == true) {
        continue;
      }
      byKey.putIfAbsent(_dmMessageKey(message), () => message);
    }
    final used = <Map<String, dynamic>>{};
    final seenKeys = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final entry in history) {
      final key = _dmMessageKey(entry);
      if (!seenKeys.add(key)) {
        continue;
      }
      final existing = byKey[key];
      if (existing != null) {
        used.add(existing);
      }
      if (existing != null && !_dmEntryChanged(existing, entry)) {
        result.add(existing);
        continue;
      }
      // صورتي عندي أصلاً: نبقيها بدل ما نسحبها من السيرفر مرة ثانية.
      final localMedia = (existing?['media'] ?? '').toString();
      if (localMedia.isNotEmpty &&
          (entry['kind'] ?? '').toString() == 'image' &&
          (entry['media'] ?? '').toString().isEmpty) {
        entry['media'] = localMedia;
      }
      result.add(entry);
    }
    if (keepLocal) {
      final pending = <Map<String, dynamic>>[];
      for (final message in current) {
        if (used.contains(message)) {
          continue;
        }
        if (message['pending'] == true) {
          pending.add(message);
          continue;
        }
        if (!seenKeys.add(_dmMessageKey(message))) {
          continue;
        }
        // وصلت بعد السجل (أو سطر محلي): بمكانها بالوقت.
        final at = (message['at'] as num?)?.toInt() ?? 0;
        var index = result.length;
        while (index > 0 &&
            ((result[index - 1]['at'] as num?)?.toInt() ?? 0) > at) {
          index -= 1;
        }
        result.insert(index, message);
      }
      result.addAll(pending);
    }
    if (result.length > 300) {
      result.removeRange(0, result.length - 300);
    }
    return result;
  }

  /// نسخة السيرفر بيها شي يبين غير اللي بالصفحة؟ (الصورة المؤقتة انفتحت،
  /// صورة ما جان عندها رابط…). غير هذا نبقي نفس الرسالة.
  static bool _dmEntryChanged(
    Map<String, dynamic> local,
    Map<String, dynamic> server,
  ) {
    if ((server['expired'] == true) != (local['expired'] == true)) {
      return true;
    }
    if ((server['kind'] ?? '').toString() != (local['kind'] ?? '').toString()) {
      return true;
    }
    final localHasImage =
        (local['media'] ?? '').toString().isNotEmpty ||
        (local['mediaRef'] ?? '').toString().isNotEmpty;
    return !localHasImage && (server['mediaRef'] ?? '').toString().isNotEmpty;
  }

  static bool _sameDmMessages(
    List<Map<String, dynamic>> a,
    List<Map<String, dynamic>> b,
  ) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) {
        return false;
      }
    }
    return true;
  }

  void _applyAccounts(Map<String, dynamic> message) {
    final list = message['list'];
    final counts = message['accountCounts'];
    accountsList = list is List
        ? list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : [];
    accountsScope = (message['scope'] ?? 'all').toString();
    if (counts is Map) {
      roomSettings = <String, dynamic>{
        ...roomSettings,
        'accountCounts': Map<String, dynamic>.from(counts),
      };
    }
    notifyListeners();
  }

  void clearModerationNotice() {
    moderationNotice = null;
    notifyListeners();
  }

  void _endModeratedSession() {
    _wantJoin = false;
    _closedByServer = true;
    _resumeJoin = false;
    _retryTimer?.cancel();
    _netProbe?.cancel();
    final oldChannel = _channel;
    _channel = null;
    _subscription?.cancel();
    _subscription = null;
    oldChannel?.sink.close();
    _pulseTimer?.cancel();
    _micWatchdog?.cancel();
    status = LinkStatus.offline;
    joined = false;
    statusDetail = bannedReason ?? kickedReason ?? '';
    resetRoomState();
    unawaited(shareCapture.stop());
    unawaited(closeMicrophone());
    unawaited(camera.dispose());
    unawaited(RoohKeepAlive.setAudioRoute(false));
    _closeVoicePeers();
    members = const [];
    _membersById.clear();
    notifyListeners();
  }

  void clearKickBan() {
    kickedReason = null;
    bannedReason = null;
    notifyListeners();
  }

  void kick(String targetDevice, {String reason = ''}) {
    _send('kick', {'targetDevice': targetDevice, 'reason': reason});
  }

  void ban(String targetDevice, {String reason = ''}) {
    _send('ban', {'targetDevice': targetDevice, 'reason': reason});
  }

  /// «حظر رقم الاي بي»: يحظر الجهاز وأي جهاز يدخل من نفس الـIP.
  /// [ipFingerprint] من سجل الغرفة للعضو اللي طلع.
  void banIp(String targetDevice, {String ipFingerprint = '', String reason = ''}) {
    _send('ban', {
      'targetDevice': targetDevice,
      'ip': true,
      if (ipFingerprint.isNotEmpty) 'ipFingerprint': ipFingerprint,
      'reason': reason,
    });
  }

  /// «ارسال تحذير» من خيارات المشرف.
  void warnMember(String targetDevice, String text) {
    _send('member.warn', {'targetDevice': targetDevice, 'text': text});
  }

  /// تحذير وصلني من مشرف — شاشة الغرفة تعرضه بنافذة وتصفّره.
  ({String byName, String text})? pendingWarning;

  Completer<Map<String, dynamic>>? _passwordWaiter;

  /// «تغيير كلمة المرور» لحساب الغرفة اللي داخل بيه.
  Future<Map<String, dynamic>> changeOwnPassword(
    String current,
    String next,
  ) async {
    final waiter = Completer<Map<String, dynamic>>();
    _passwordWaiter = waiter;
    _send('account.password', {'current': current, 'next': next});
    try {
      return await waiter.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () => {'ok': false, 'message': 'ماكو رد من السيرفر'},
      );
    } finally {
      if (identical(_passwordWaiter, waiter)) {
        _passwordWaiter = null;
      }
    }
  }

  /// «تغيير كلمة المرور» بنافذة «أنا» (v6.59.61): كلمة مرور الاسم المسجل.
  /// [code] = كلمة مرور الغرفة — بس إذا الاسم داخل برتبة بهذي الغرفة.
  Future<Map<String, dynamic>> changeRegisteredPassword(
    String current,
    String code,
    String next,
  ) async {
    final waiter = Completer<Map<String, dynamic>>();
    _passwordWaiter = waiter;
    _send('registered.password', {
      'current': current,
      'code': code,
      'next': next,
    });
    try {
      return await waiter.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () => {
          'ok': false,
          'message': 'ماكو رد من السيرفر — حدّث السيرفر (6.59.61)',
        },
      );
    } finally {
      if (identical(_passwordWaiter, waiter)) {
        _passwordWaiter = null;
      }
    }
  }

  /// حظر الدعم الفني بمعرّف التثبيت الحالي؛ لا ينشئ بصمات عتاد جديدة.
  void banServer(String targetDevice, {String reason = ''}) {
    _send('ban', {
      'targetDevice': targetDevice,
      'scope': 'server',
      'reason': reason,
    });
  }

  void reportMember(String targetDevice, String reason) {
    _send('member.report', {'targetDevice': targetDevice, 'reason': reason});
  }

  /// تبليغ عن الغرفة نفسها — يوصل لتبويب «التبليغات» بلوحة الدعم الفني.
  void reportRoom(String reason) {
    _send('room.report', {'reason': reason});
  }

  void unban(String deviceId) {
    _send('unban', {'deviceId': deviceId});
  }

  void setModerator(String targetDevice, bool isMod) {
    _send('role', {
      'targetDevice': targetDevice,
      'role': isMod ? 'mod' : 'member',
    });
  }

  void setRoomOwner(String targetDevice) {
    _send('setOwner', {'targetDevice': targetDevice});
  }

  void clearModeratorReports() {
    _send('roomlog.clearReports', {});
  }

  /// حذف «سجل الدخول والخروج» — للماستر الرئيسي والدعم الفني (السيرفر يتحقق).
  void clearPresenceLog() {
    _send('roomlog.clearPresence', {});
  }

  void requestRoomLog() {
    roomLogLoading = true;
    notifyListeners();
    _send('roomlog', {});
  }

  Future<Map<String, String>> requestModeratorMemberInfo(String deviceId) {
    final target = deviceId.trim();
    if (target.isEmpty) {
      return Future<Map<String, String>>.value({'error': 'العضو غير محدد'});
    }
    final previous = _pendingModeratorMemberInfo.remove(target);
    if (previous != null && !previous.isCompleted) {
      previous.complete({'error': 'تم استبدال طلب معلومات المستخدم'});
    }
    final completer = Completer<Map<String, String>>();
    _pendingModeratorMemberInfo[target] = completer;
    _send('member.info.get', {'targetDeviceId': target});
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        if (identical(_pendingModeratorMemberInfo[target], completer)) {
          _pendingModeratorMemberInfo.remove(target);
        }
        return {'error': 'ما وصل رد من الخادم'};
      },
    );
  }

  void _applyModeratorMemberInfo(Map<String, dynamic> message) {
    final target = (message['targetDeviceId'] ?? '').toString();
    if (target.isEmpty) {
      return;
    }
    final result = <String, String>{
      'name': (message['name'] ?? '').toString(),
      'rankName': (message['rankName'] ?? '').toString(),
      'registered': (message['registered'] == true).toString(),
      'country': (message['country'] ?? '').toString(),
      'platform': (message['platform'] ?? '').toString(),
      'model': (message['model'] ?? '').toString(),
      'ipFingerprint': (message['ipFingerprint'] ?? '').toString(),
      'connectionId': (message['connectionId'] ?? '').toString(),
      'memberCountry': (message['memberCountry'] ?? '').toString(),
      'minutes': (message['minutes'] ?? '').toString(),
      'error': (message['error'] ?? '').toString(),
    };
    final pending = _pendingModeratorMemberInfo.remove(target);
    if (pending != null && !pending.isCompleted) {
      pending.complete(result);
    }
  }

  void requestBans() {
    banListLoading = true;
    notifyListeners();
    _send('bans', {});
  }

  void claimAppOwner(String user, String code) {
    _send('claimOwner', {'user': user, 'code': code});
  }

  void _applyRoomLog(Map<String, dynamic> message) {
    final raw = message['entries'];
    roomLog = raw is List
        ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : [];
    roomLogRoomName = (message['roomName'] ?? '').toString();
    roomLogLoading = false;
    notifyListeners();
  }

  void _applyBans(Map<String, dynamic> message) {
    final raw = message['list'];
    banList = raw is List
        ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : [];
    bannedCount = banList.length;
    banListLoading = false;
    notifyListeners();
  }

  void _setIce(Object? raw) {
    if (raw is! List) {
      return;
    }
    final parsed = <Map<String, dynamic>>[];
    for (final entry in raw) {
      if (entry is Map) {
        parsed.add(Map<String, dynamic>.from(entry));
      }
    }
    if (parsed.isNotEmpty) {
      iceServers = parsed;
    }
  }

  void _applyJoined(Map<String, dynamic> message) {
    // رجع بعد ما طار (نت/التطبيق انقتل): نعلمه «تم اعادة الاتصال بالغرفة».
    seenStories..clear()..addAll((message['seenStories'] as List? ?? []).whereType<String>());
    _liveChatOnly = message['liveChatOnly'] == true;
    _royalEntryEvents = message['royalEntryEvents'] == true;
    final wasReconnect = _resumeJoin;
    _resumeJoin = false;
    // مفتاح الرفع بطلب منفصل (الصوت ما يوكف وقت رفع صورة). سيرفر قديم = فاضي.
    _uploadKey = (message['uploadKey'] ?? '').toString();
    // الصورة المؤقتة بالخاص — بس إذا السيرفر يدعمها (القديم يدزها عادية).
    serverDmEphemeral = message['dmEphemeral'] == true;
    _setIce(message['iceServers']);
    final self = message['self'];
    if (self is Map) {
      selfId = (self['id'] ?? '').toString();
      name = (self['name'] ?? '').toString();
      final av = (self['avatar'] ?? '').toString();
      // الايقونة اللي ثبتها السيرفر (المختارة برا، أو ايقونة الملف) هي
      // ايقونتي — حتى رسالتي المحلية وإعادة الاتصال يطلعن بنفسها.
      if (av.isNotEmpty) {
        selfAvatar = av;
        _myAvatar = av;
      }
    }
    joined = true;
    unawaited(Future<void>.delayed(const Duration(seconds: 2), _syncTamraAfterJoin));
    _historyRequests.clear();
    _loadedDmHistory.clear();
    if (dmOpenWith != null) requestDmHistory(dmOpenWith!);
    for (final peer in _openDmTabs) {
      _send('dm.tab', {'with': peer, 'open': true});
    }
    // تأكيد لون الخط والحالة عند السيرفر بعد كل دخول — إذا الدخول انرسل
    // قبل ما يتحمّل اللون، السيرفر جان يثبّت الأسود.
    _send('profile.update', {
      'status': profileStatus,
      'textColor': profileTextColor,
      'textSize': profileTextSize,
      'textBold': profileTextBold,
      'textItalic': profileTextItalic,
    });
    joinErrorCode = null;
    _finishJoinWait(true);
    myRank = (message['myRank'] as num?)?.toInt() ?? 1;
    _applyMyRoomPermissions(message['permissions']);
    roomPhoto = (message['roomPhoto'] ?? '').toString();
    roomNote = (message['roomNote'] ?? '').toString();
    roomWelcome = (message['roomWelcome'] ?? '').toString();
    cameraAllowed = message['cameraAllowed'] != false;
    _applyRoomSettings(message['settings']);
    final roomMusicVolume = (message['musicVolume'] as num?)?.toDouble();
    final joinedMusic = message['music'];
    _songSession = joinedMusic is Map ? joinedMusic['session']?.toString() ?? '' : '';
    _tamraSession = (message['tamraSession'] ?? '').toString();
    if (roomMusicVolume != null) {
      unawaited(RoomMusic.i.setVolume(roomMusicVolume));
    }
    if (joinedMusic is Map) {
      final trackId = (joinedMusic['id'] ?? '').toString();
      if (trackId.isNotEmpty) {
        final rawAt = joinedMusic['at'];
        unawaited(
          RoomMusic.i.start(
            id: trackId,
            durationMs: (joinedMusic['durationMs'] as num?)?.toInt() ?? 0,
            url: (joinedMusic['url'] ?? '').toString(),
            title: (joinedMusic['title'] ?? '').toString(),
            by: (joinedMusic['by'] ?? '').toString(),
            at: rawAt is num ? rawAt.toInt() : 0,
            byDevice: (joinedMusic['byDevice'] ?? '').toString(),
            volume:
                (joinedMusic['volume'] as num?)?.toDouble() ?? roomMusicVolume,
          ),
        );
      }
    } else if (RoomMusic.i.currentId != null) {
      unawaited(RoomMusic.i.stop());
    }
    final mic = message['mic'];
    if (mic is Map) {
      micMode = (mic['mode'] ?? 'open').toString();
      micSeconds = (mic['seconds'] as num?)?.toInt() ?? 120;
      micHolder = (mic['holder'] ?? '').toString();
      micHolderName = (mic['holderName'] ?? '').toString();
      micShared = ((mic['shared'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      micQueue = ((mic['queue'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      micQueueNames = ((mic['queueNames'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      micLeft = (mic['left'] as num?)?.toInt() ?? 0;
      micUnlimited = mic['unlimited'] == true;
      // ✅ نضبط الوقت الحي عند الدخول
      micLeftLive = micLeft;
      micClock.value = micLeftLive;
    }
    canModerate = message['canModerate'] == true;
    canManageMods = message['canManageMods'] == true;
    isAppOwner = message['isAppOwner'] == true;
    isSupport = message['isSupport'] == true || myRank == 8;
    bannedCount = (message['bannedCount'] as num?)?.toInt() ?? 0;
    stopped = message['stopped'] == true;
    stopScopes = stopped ? _parseStopScopes(message['stopScopes']) : <String>{};
    stoppedReason = (message['stoppedReason'] ?? '').toString();
    _syncTimedMicAuthorization(wasAllowed: false);
    final acc = message['account']?.toString() ?? '';
    accountUser = acc.isEmpty ? null : acc;
    if (_pendingOwnerCode != null) {
      final code = _pendingOwnerCode!;
      _pendingOwnerCode = null;
      _send('claimOwner', {'user': 'owner', 'code': code});
    }
    kickedReason = null;
    bannedReason = null;
    roomLog = [];
    for (final pending in _pendingModeratorMemberInfo.values) {
      if (!pending.isCompleted) {
        pending.complete({'error': 'انتهت جلسة الغرفة'});
      }
    }
    _pendingModeratorMemberInfo.clear();
    banList = [];
    stoppedList = [];
    unawaited(RoohKeepAlive.setAudioRoute(true));
    final history = ((message['chat'] as List?) ?? const [])
        .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final stillPending = chat.where((m) => m.pending).toList();
    // رسائل كتبتها والنت مقطوع: تنرسل هسه بعد ما رجع الاتصال.
    if (wasReconnect) {
      for (final m in stillPending) {
        if (m.kind == 'text' && m.text.trim().isNotEmpty) {
          _send('chat', {'text': m.text, 'mentions': m.mentions});
        }
      }
    }
    chatRevision++;
    chat = [
      if (_liveChatOnly && wasReconnect) ...chat.where((m) => !m.pending),
      ...history,
      ...stillPending,
      if (wasReconnect)
        ChatMessage(
          id: 'reconnect-${DateTime.now().millisecondsSinceEpoch}',
          text: 'تم اعادة الاتصال بالغرفة',
          system: true,
          tone: 'reconnect',
          at: DateTime.now(),
        ),
    ];
    _applyRoster(message['members'], announceSelf: !wasReconnect);
  }

  /// ايقافات الدعم الفني بكامل البرنامج اللي نعرفها (لعرض «الغاء…»).
  final Map<String, ({bool dm, bool camera, bool all})> globalStopsByDevice = {};

  /// خيارات الدعم الفني: scope = dm | camera | all.
  void supportStop(String targetDevice, String scope, {bool on = true}) {
    if (targetDevice.isEmpty) {
      return;
    }
    _send('support.stop', {'targetDevice': targetDevice, 'scope': scope, 'on': on});
  }

  final Map<String, Completer<Map<String, dynamic>>> _photoWaiters = {};
  int _photoSeq = 0;

  /// تاريخ صورة الملف وتعليقاتها (وإضافة تعليق إذا comment مو فاضي).
  Future<Map<String, dynamic>> photoMeta(String path, {String comment = ''}) {
    _photoSeq += 1;
    final rid = 'photo-$_photoSeq-${DateTime.now().millisecondsSinceEpoch}';
    final waiter = Completer<Map<String, dynamic>>();
    _photoWaiters[rid] = waiter;
    _send(comment.trim().isEmpty ? 'photo.meta' : 'photo.comment', {
      'requestId': rid,
      'path': path,
      if (comment.trim().isNotEmpty) 'text': comment.trim(),
    });
    return waiter.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _photoWaiters.remove(rid);
        return <String, dynamic>{'error': 'ما وصل رد من السيرفر', 'comments': []};
      },
    );
  }

  /// حذف تعليق من صورة الملف (صاحب التعليق، صاحب الصورة، أو الدعم الفني).
  Future<Map<String, dynamic>> deletePhotoComment(
    String path, {
    required int at,
    String by = '',
  }) {
    _photoSeq += 1;
    final rid = 'photo-$_photoSeq-${DateTime.now().millisecondsSinceEpoch}';
    final waiter = Completer<Map<String, dynamic>>();
    _photoWaiters[rid] = waiter;
    _send('photo.comment.delete', {
      'requestId': rid,
      'path': path,
      'at': at,
      if (by.isNotEmpty) 'by': by,
    });
    return waiter.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _photoWaiters.remove(rid);
        return <String, dynamic>{'error': 'ما وصل رد من السيرفر', 'comments': []};
      },
    );
  }

  /// «رسالة عامة» من المشرف — للكل أو للمشرفين فقط.
  void sendBroadcast(String text, {bool moderatorsOnly = false}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _send('chat.broadcast', {
      'text': trimmed,
      if (moderatorsOnly) 'moderatorsOnly': true,
    });
  }

  /// إعداد «الرسائل الخاصة» يتطبّق بالسيرفر — يوصله فوراً لما يتغيّر.
  void _sendDmMode() {
    if (!joined) {
      return;
    }
    _send('dm.mode', {'mode': dmAcceptMode.value});
  }

  void _applySpeaking(Object? raw) {
    if (raw is! List) {
      return;
    }
    var changed = false;
    for (final entry in raw) {
      if (entry is! Map) {
        continue;
      }
      final id = (entry['id'] ?? '').toString();
      final on = entry['on'] == true;
      final member = _membersById[id];
      if (member != null && member.speaking != on) {
        member.speaking = on;
        changed = true;
      }
    }
    // «تعليك … داحسة نفس ديتحدث»: هذا الحدث يجي مع كل نفس بالكلام. قبل جان
    // يعيد بناء البرنامج كله (الغرفة، العام، الأعضاء، الخاص). هسه يبلّغ بس
    // اللي يحتاجه.
    if (changed) {
      speakingChanges.value++;
    }
  }

  /* ═══ صوت صعود/نزول المايك ═══
   * talk.mp3 لما أحد يصعد المايك، bump.mp3 لما ينزل. نقارن اللي على المايك
   * قبل وبعد كل تحديث (القائمة أو حالة المايك). أول تحديث بعد الدخول بس
   * يحفظ الحالة (بلا صوت). */
  Set<String> _onMicDevices = <String>{};
  bool _micSoundsPrimed = false;

  void _checkMicSounds() {
    if (!joined) {
      _onMicDevices = <String>{};
      _micSoundsPrimed = false;
      return;
    }
    final now = <String>{
      for (final m in members)
        if (m.deviceId.isNotEmpty &&
            memberIsCurrentlyOnMic(
              mode: micMode,
              deviceId: m.deviceId,
              muted: m.deviceId == myDeviceId ? !micOn : m.muted,
              stopped: m.stopped,
              speaking: m.speaking,
              holderId: micHolder,
              sharedIds: micShared,
            ))
          m.deviceId,
    };
    if (_micSoundsPrimed) {
      final upDevices = now.difference(_onMicDevices);
      // صعدت المايك: «مشاركة صوت الهاتف» تشتغل وحدها إذا الخيار مفعّل.
      if (!usesWindowsDirectAudio && upDevices.contains(myDeviceId)) {
        unawaited(_autoShareOnMicUp());
      }
      final up = upDevices.isNotEmpty;
      final down = _onMicDevices.difference(now).isNotEmpty;
      // «الطمرة»: السيرفر نفسه يشغّلها بالغرفة لمن صاحبها يصعد (يسمعها
      // الكل مثل الأغنية) — فهنا ما نشغّل talk.mp3 فوكها.
      final tamraUp = up &&
          members.any((m) => upDevices.contains(m.deviceId) && m.tamra.isNotEmpty);
      if ((up && !tamraUp) || down) {
        unawaited(
          RoohAlertSounds.play(
            up ? RoohAlert.micUp : RoohAlert.micDown,
            talking: _alertTalking, muted: () => deafened || selfVoiceMuted,
          ),
        );
      }
    }
    _onMicDevices = now;
    _micSoundsPrimed = true;
  }

  void _applyRoster(Object? raw, {bool trackDmLeaves = false, bool announceSelf = false}) {
    final previous = {for (final m in members) m.deviceId};
    final rawList = (raw as List?) ?? const [];
    members = rawList
        .map((e) => Member.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    for (final e in rawList) {
      if (e is! Map) continue;
      final memberId = (e['id'] ?? '').toString();
      final level = (e['shareVolume'] as num?)?.toDouble();
      if (memberId.isNotEmpty && level != null) _setRemoteShareVolume(memberId, level);
    }
    _membersById = {for (final m in members) m.id: m};
    if (joined && !_royalEntryEvents) {
      final arrivals = members.where((member) => member.royalEntry && !member.offline &&
          member.deviceId.isNotEmpty &&
          (trackDmLeaves ? !previous.contains(member.deviceId) :
              announceSelf && member.deviceId == myDeviceId));
      if (arrivals.isNotEmpty) {
        royalEntryName = arrivals.first.name;
        royalEntryRevision++;
      }
    }
    if (trackDmLeaves) {
      _trackDmPeerPresence(previous);
    }
    _checkMicSounds();
    notifyListeners();
    unawaited(_syncPeers());

  }

  /* «اختار الايقونة من برا الغرفة (مربع الدخول) وما تطلع بالروم»: للملف
   * الملكي/العادي السيرفر جان ياخذ ايقونة الملف المحفوظة دائماً ويهمل اللي
   * اختارها بمربع الدخول. هسه لمن يختار ايقونة بمربع الدخول نعلّم الدخول
   * (avatarPicked) فالسيرفر يعتمدها ويحفظها للملف. دخول عادي/إعادة اتصال
   * بلا اختيار: ايقونة الملف المحفوظة تبقى. */
  bool _avatarPickedForJoin = false;

  /// ايقونتي مثل ما يشوفها الكل: من قائمة الأعضاء (السيرفر)، وبعدها اللي
  /// ثبتها السيرفر بالدخول، وآخر شي اللي اخترتها.
  String _effectiveSelfAvatar(Member? me) {
    final fromRoster = me?.avatar.trim() ?? '';
    if (fromRoster.isNotEmpty) {
      return fromRoster;
    }
    if (selfAvatar.isNotEmpty) {
      return selfAvatar;
    }
    return _myAvatar;
  }

  void join(String displayName, [String avatar = '']) {
    final trimmed = displayName.trim();
    if (trimmed.length < 2) {
      return;
    }
    final avatarPicked = _avatarPickedForJoin && avatar.isNotEmpty;
    _avatarPickedForJoin = false;
    name = trimmed;
    selfAvatar = avatar;
    _myAvatar = avatar;
    _wantJoin = true;
    var pending = _pendingLogin;
    var registeredPending = _pendingRegisteredLogin;
    if (pending != null &&
        pending.$1.trim().toLowerCase() != trimmed.toLowerCase()) {
      clearPendingLogin();
      unawaited(clearSavedAccount());
      pending = null;
      registeredPending = null;
    }
    if (registeredPending != null &&
        registeredPending.$1.trim().toLowerCase() != trimmed.toLowerCase()) {
      clearPendingLogin();
      unawaited(clearSavedAccount());
      registeredPending = null;
    }
    if (status != LinkStatus.online || _channel == null) {
      connect();
      return;
    }
    _send('join', {
      'name': trimmed,
      'avatar': avatar,
      if (avatarPicked) 'avatarPicked': true,
      if (pending != null) 'loginUser': pending.$1,
      if (pending != null) 'loginPass': pending.$2,
      if (pending != null) 'memberLogin': true,
      'instance': appInstanceId,
      if (registeredPending != null) 'registeredUser': registeredPending.$1,
      if (registeredPending != null) 'registeredPass': registeredPending.$2,
      if (registeredPending != null && registeredPending.$3.isNotEmpty)
        'permissionPass': registeredPending.$3,
      if (_resumeJoin) 'resume': true,
      'sfu': true,
      'relay': false,
      ..._deviceJoinFields(),
      'speakingEvents': true,
      'dmMode': dmAcceptMode.value,
      'room': roomId,
      'country': roomCountry,
      'roomName': roomName,
      'deviceId': DeviceId.id,
      'platform': DeviceId.platform,
      'status': profileStatus,
      'textColor': profileTextColor,
      'textSize': profileTextSize,
      'textBold': profileTextBold,
      'textItalic': profileTextItalic,
    });
  }

  String profileStatus = '';
  int profileTextColor = 0xFF111827;

  double profileTextSize = 18;
  bool profileTextBold = false;
  bool profileTextItalic = false;

  void updatePublicProfile({
    String? status,
    int? textColor,
    double? textSize,
    bool? textBold,
    bool? textItalic,
  }) {
    if (status != null) {
      profileStatus = status;
    }
    if (textColor != null) {
      profileTextColor = textColor;
    }
    if (textSize != null) {
      profileTextSize = textSize.clamp(12, 24).toDouble();
    }
    if (textBold != null) {
      profileTextBold = textBold;
    }
    if (textItalic != null) {
      profileTextItalic = textItalic;
    }
    if (joined) {
      _send('profile.update', {
        'status': profileStatus,
        'textColor': profileTextColor,
        'textSize': profileTextSize,
        'textBold': profileTextBold,
        'textItalic': profileTextItalic,
      });
    }
  }

  /// «تغيير الايقونة» من اسمي بقائمة الأعضاء — تتغيّر فوراً عند الكل.
  void changeAvatar(String avatar) {
    selfAvatar = avatar;
    _myAvatar = avatar;
    // تتغيّر بقائمة الأعضاء عندي فوراً، بلا انتظار رد السيرفر.
    for (final m in members) {
      if (m.deviceId == selfDeviceId || m.id == selfId) {
        m.avatar = avatar;
      }
    }
    members = List<Member>.of(members);
    if (joined) {
      _send('profile.update', {
        'status': profileStatus,
        'textColor': profileTextColor,
        'textSize': profileTextSize,
        'textBold': profileTextBold,
        'textItalic': profileTextItalic,
        'avatar': avatar,
      });
    }
    notifyListeners();
  }

  void updateRegisteredProfile({
    String? avatar,
    int? background,
    int? bgStrength,
    List<int>? profileImageBytes,
    bool removeProfileImage = false,
    String? city,
    String? work,
    String? realName,
    String? interests,
    String? gender,
    String? birthday,
    String? country,
    String? bio,
    String? statusText,
    String? statusColor,
    String? socialStatus,
    Map<String, String>? social,
  }) {
    if (profileImageBytes != null &&
        (profileImageBytes.isEmpty ||
            profileImageBytes.length > registeredProfileImageMaxBytes)) {
      return;
    }
    if (profileImageBytes != null && removeProfileImage) {
      return;
    }
    if (avatar != null) {
      selfAvatar = avatar;
      _myAvatar = avatar;
    }
    if (!joined) {
      return;
    }
    final update = <String, Object>{};
    if (avatar != null) {
      update['avatar'] = avatar;
    }
    if (background != null) {
      update['background'] = background;
    }
    if (bgStrength != null) update['bgStrength'] = bgStrength.clamp(10, 100);
    if (city != null) {
      update['city'] = city;
    }
    if (work != null) {
      update['work'] = work;
    }
    if (realName != null) {
      update['realName'] = realName;
    }
    if (interests != null) {
      update['interests'] = interests;
    }
    if (gender != null) {
      update['gender'] = gender;
    }
    if (birthday != null) {
      update['birthday'] = birthday;
    }
    if (country != null) {
      update['country'] = country;
    }
    if (bio != null) {
      update['bio'] = bio;
    }
    if (statusColor != null) update['statusColor'] = statusColor;
    if (statusText != null) {
      update['statusText'] = statusText;
    }
    if (socialStatus != null) {
      update['socialStatus'] = socialStatus;
    }
    if (social != null) {
      update['social'] = social;
    }
    if (removeProfileImage) {
      update['removeProfileImage'] = true;
    }
    if (profileImageBytes != null && canUploadSeparately) {
      // الحقول توصل هسه، والصورة تنرفع بطلب لحاله وبعدين رقمها بالسوكت.
      if (update.isNotEmpty) {
        _send('registered.profile.update', update);
      }
      unawaited(_sendProfileImage(profileImageBytes));
      return;
    }
    if (profileImageBytes != null) {
      update['profileImageBase64'] = base64Encode(profileImageBytes);
    }
    _send('registered.profile.update', update);
  }

  Future<void> _sendProfileImage(List<int> bytes) async {
    final uploadId = await _uploadMedia(bytes, imageMimeOf(bytes));
    if (uploadId == null || !joined) {
      moderationNotice = 'تعذر رفع صورة الملف — تأكد من النت وجرّب مرة ثانية';
      moderationNoticeIsError = true;
      _notify();
      return;
    }
    _send('registered.profile.update', <String, Object>{
      'profileImageUploadId': uploadId,
    });
  }

  int _registeredProfileRequestSequence = 0;
  final Map<String, Completer<Map<String, dynamic>>>
  _pendingRegisteredProfileRequests =
      <String, Completer<Map<String, dynamic>>>{};

  Future<Map<String, dynamic>> _requestRegisteredProfile(
    String type,
    Map<String, dynamic> payload,
  ) async {
    if (!joined || status != LinkStatus.online) {
      return <String, dynamic>{
        'ok': false,
        'message': noServerConnectionMessage,
      };
    }
    final requestId =
        '${DateTime.now().microsecondsSinceEpoch}-'
        '${++_registeredProfileRequestSequence}';
    final completer = Completer<Map<String, dynamic>>();
    _pendingRegisteredProfileRequests[requestId] = completer;
    _send(type, <String, dynamic>{'requestId': requestId, ...payload});
    try {
      return await completer.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () => <String, dynamic>{
          'ok': false,
          'message': 'انتهت مهلة الاتصال؛ حاول مرة ثانية',
        },
      );
    } finally {
      _pendingRegisteredProfileRequests.remove(requestId);
    }
  }

  void _completeRegisteredProfileRequest(Map<String, dynamic> message) {
    final requestId = (message['requestId'] ?? '').toString();
    final completer = _pendingRegisteredProfileRequests.remove(requestId);
    if (completer == null || completer.isCompleted) {
      return;
    }
    completer.complete(Map<String, dynamic>.from(message));
  }

  final Set<String> seenStories={};
  Future<Map<String,dynamic>> profileMedia(String targetId,String action,{String? id,List<int>? bytes}) async {
    final upload=bytes==null?null:await _uploadMedia(bytes,action=='story'?'video/mp4':imageMimeOf(bytes));
    if(bytes!=null && upload==null)return {'ok':false,'message':'تعذر رفع الملف'};
    final res=await _requestRegisteredProfile('registered.media',{'targetId':targetId,'action':action,'storyId':id,'uploadId':upload});
    if(res['ok']==true && res['stories'] is List){
      for(final story in res['stories']) {
        if(story['seen']==true) seenStories.add(story['id'] as String);
      }
      notifyListeners();
    }
    return res;
  }
  Future<Map<String, dynamic>> fetchRegisteredProfile(String targetId) =>
      _requestRegisteredProfile('registered.profile.view', <String, dynamic>{
        'targetId': targetId,
      });

  Future<Map<String, dynamic>> addRegisteredProfilePhoto(
    List<int> bytes,
  ) async {
    if (bytes.isEmpty || bytes.length > registeredProfileImageMaxBytes) {
      return <String, dynamic>{
        'ok': false,
        'message': 'حجم الصورة أكبر من الحد المسموح',
      };
    }
    if (canUploadSeparately) {
      // تنرفع بطلب لحاله (الصوت ما يوكف)، والسوكت ياخذ رقمها بس.
      final uploadId = await _uploadMedia(bytes, imageMimeOf(bytes));
      if (uploadId == null) {
        return <String, dynamic>{
          'ok': false,
          'message': 'تعذر رفع الصورة — تأكد من النت وجرّب مرة ثانية',
        };
      }
      return _requestRegisteredProfile(
        'registered.profile.gallery.add',
        <String, dynamic>{'imageUploadId': uploadId},
      );
    }
    return _requestRegisteredProfile(
      'registered.profile.gallery.add',
      <String, dynamic>{'imageBase64': base64Encode(bytes)},
    );
  }

  Future<Map<String, dynamic>> removeRegisteredProfilePhoto(String imagePath) {
    final safePath = normalizeRegisteredProfileImagePath(imagePath);
    if (safePath.isEmpty) {
      return Future<Map<String, dynamic>>.value(<String, dynamic>{
        'ok': false,
        'message': 'مسار الصورة غير صالح',
      });
    }
    return _requestRegisteredProfile(
      'registered.profile.gallery.remove',
      <String, dynamic>{'imagePath': safePath},
    );
  }

  String? _sessionToken;
  String roomId = 'main';
  String roomName = '';
  String roomCountry = '';

  List<Map<String, dynamic>> countries = [];
  List<Map<String, dynamic>> rooms = [];
  bool loadingList = false;
  String? listError;
  final Map<String, List<Map<String, dynamic>>> _roomListsMemory = {};
  int _listLoadGeneration = 0;
  static const int _maxPersistedRoomCount = 500;
  static const int _maxPersistedRoomJsonLength = 500000;

  String get httpBase {
    var base = _serverUrl;
    if (base.startsWith('wss://')) {
      base = 'https://${base.substring(6)}';
    } else if (base.startsWith('ws://')) {
      base = 'http://${base.substring(5)}';
    }
    final i = base.indexOf('/', base.indexOf('://') + 3);
    return i > 0 ? base.substring(0, i) : base;
  }

  Future<dynamic> _getJson(String path) async {
    final r = await http
        .get(Uri.parse('$httpBase$path'))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) {
      throw Exception('http ${r.statusCode}');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /* ═══ رفع الملفات بطلب منفصل — «ماريد الصوت يوكف ولا لحظة» ═══
   * قبل: الصورة (والغلاف وصور الملف) تنرفع بنفس سوكت الصوت، فإطارات المايك
   * توكف وراها لحد ما ترتفع. هسه الملف ينرفع بطلب HTTP لحاله وياخذ رقم،
   * والسوكت ياخذ رسالة صغيرة بيها الرقم بس — الصوت يكمل بلا ولا لحظة وكفة. */
  String _uploadKey = '';

  /// السيرفر يدعم الرفع المنفصل؟ (السيرفر القديم: نرجع للطريقة القديمة.)
  bool get canUploadSeparately => _uploadKey.isNotEmpty && selfId.isNotEmpty;

  /// Headers for private profile media. Refreshed on every reconnect.
  Map<String, String> get privateMediaHeaders =>
      _uploadKey.isNotEmpty && selfId.isNotEmpty
          ? <String, String>{'x-rooh-conn': selfId, 'x-rooh-key': _uploadKey}
          : const <String, String>{};

  /// يرفع الملف ويرجّع رقمه، أو null إذا فشل.
  Future<String?> _uploadMedia(List<int> bytes, String mime) async {
    if (bytes.isEmpty) {
      return null;
    }
    for (var attempt = 0; attempt < 3; attempt++) {
      // بعد إعادة اتصال المفتاح يتجدد: كل محاولة تاخذ الحالي.
      final key = _uploadKey;
      final connection = selfId;
      if (key.isEmpty || connection.isEmpty) {
        return null;
      }
      try {
        final response = await _pacedUpload(
          Uri.parse('$httpBase/api/upload'),
          <String, String>{
            'content-type': mime,
            'x-rooh-conn': connection,
            'x-rooh-key': key,
          },
          bytes,
        ).timeout(const Duration(seconds: 120));
        if (response.status == 200) {
          final data = jsonDecode(response.body);
          final id = data is Map ? (data['uploadId'] ?? '').toString() : '';
          return id.isEmpty ? null : id;
        }
        // ملف مرفوض: ما نعيد. مفتاح قديم (انقطع ورجع وسط الرفع): نعيد
        // بالمفتاح الجديد إذا تغيّر.
        if (response.status == 403 &&
            (key != _uploadKey || connection != selfId)) {
          continue;
        }
        if (response.status >= 400 && response.status < 500) {
          return null;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 800));
    }
    return null;
  }

  /// سرعة الرفع ~١٢٨ كيلو/ثانية (~١ ميغابت). الرفع بأقصى سرعة يملي خط
  /// الهاتف (المودم يكدّس كل اللي ينطيه)، وإطارات المايك تنتظر وراه بنفس
  /// الخط = صوتي يوكف عند الكل لحد ما تخلص الصورة. بهالسرعة يبقى مكان
  /// للصوت حتى بنت متوسط، والصورة العادية (١٥٠–٣٠٠ كيلو) تنرفع بثانية–ثنتين.
  static const int uploadPaceBytesPerSecond = 128 * 1024;
  static const int _uploadChunkBytes = 4 * 1024;

  Future<({int status, String body})> _pacedUpload(
    Uri url,
    Map<String, String> headers,
    List<int> bytes,
  ) async {
    if (kIsWeb) {
      final response=await http.post(url, headers:headers, body:Uint8List.fromList(bytes));
      return (status:response.statusCode,body:response.body);
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..idleTimeout = const Duration(seconds: 3);
    try {
      // postUrl يرجع بعد ما ينفتح الاتصال: العدّ يبدي من هنا (بلا دفعة أولى).
      final request = await client.postUrl(url);
      unawaited(request.done.then<void>((_) {}, onError: (_) {}));
      request.bufferOutput = false;
      request.contentLength = bytes.length;
      headers.forEach(request.headers.set);
      final clock = Stopwatch()..start();
      var offset = 0;
      while (offset < bytes.length) {
        final end = offset + _uploadChunkBytes < bytes.length
            ? offset + _uploadChunkBytes
            : bytes.length;
        request.add(bytes.sublist(offset, end));
        offset = end;
        if (offset >= bytes.length) {
          break;
        }
        final waitMs =
            offset * 1000 ~/ uploadPaceBytesPerSecond -
            clock.elapsedMilliseconds;
        if (waitMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: waitMs));
        }
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      return (status: response.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }

  /// صوري بالعام اللي توّها انرفعت: لمن ترجع من السيرفر كرابط ما نسحبها
  /// مرة ثانية (نفس البايتات عندي).
  final List<Uint8List> _recentSentImages = <Uint8List>[];

  void _adoptSentImage(String ref, Object? size) {
    final key = ref.trim();
    final length = size is num ? size.toInt() : -1;
    if (key.isEmpty || length <= 0) {
      return;
    }
    final at = _recentSentImages.indexWhere((b) => b.length == length);
    if (at < 0) {
      return;
    }
    _chatMediaLoads[key] = Future<Uint8List?>.value(
      _recentSentImages.removeAt(at),
    );
  }

  /// نوع الصورة من أول بايتاتها (للرفع).
  static String imageMimeOf(List<int> bytes, {String fallback = 'image/jpeg'}) {
    if (bytes.length >= 6 &&
        String.fromCharCodes(bytes.take(6)) == 'GIF87a' ||
        bytes.length >= 6 &&
        String.fromCharCodes(bytes.take(6)) == 'GIF89a') {
      return 'image/gif';
    }
    if (bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50 &&
        bytes[2] == 0x4E && bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length > 11 && bytes[8] == 0x57 && bytes[9] == 0x45 &&
        bytes[10] == 0x42 && bytes[11] == 0x50) {
      return 'image/webp';
    }
    if (bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return 'image/jpeg';
    }
    return fallback;
  }

  /* ═══ صور وبصمات العام بطلب منفصل ═══
   * السيرفر الجديد يبعث بالعام رابط (mediaRef) بدل الملف نفسه: الصورة (لحد
   * ٥٠٠ كيلو) جانت تسد سوكت الصوت عند كل الغرفة = قطعة كل ما أحد ينزل صورة.
   * هسه تنسحب بطلب HTTP لحاله والصوت يكمل. */
  final Map<String, Future<Uint8List?>> _chatMediaLoads =
      <String, Future<Uint8List?>>{};

  Future<Uint8List?> fetchChatMedia(String ref) {
    final key = ref.trim();
    if (!key.startsWith('/api/chat-media/') &&
        !key.startsWith('/api/dm-media/')) {
      return Future<Uint8List?>.value(null);
    }
    final running = _chatMediaLoads[key];
    if (running != null) {
      return running;
    }
    final future = _downloadChatMedia(key);
    _chatMediaLoads[key] = future;
    while (_chatMediaLoads.length > 24) {
      _chatMediaLoads.remove(_chatMediaLoads.keys.first);
    }
    return future;
  }

  Future<Uint8List?> _downloadChatMedia(String ref) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        // تنزيل صور الخاص والعام مرتبط باتصال الغرفة الحالي، مثل الرفع.
        // السيرفر يرفض الرابط إذا انتهى الاتصال أو تغيّر مفتاحه.
        final connection = selfId;
        final key = _uploadKey;
        if (connection.isEmpty || key.isEmpty) return null;
        final response = await http
            .get(
              Uri.parse('$httpBase$ref'),
              headers: <String, String>{
                'x-rooh-conn': connection,
                'x-rooh-key': key,
              },
            )
            .timeout(const Duration(seconds: 20));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
        // انتهت (أكثر من ١٠ دقايق) — ما نعيد.
        if (response.statusCode == 404) {
          break;
        }
      } catch (_) {}
      await Future<void>.delayed(Duration(milliseconds: 700 * (attempt + 1)));
    }
    _chatMediaLoads.remove(ref);
    return null;
  }

  Future<void> loadCountries() async {
    final generation = ++_listLoadGeneration;
    loadingList = true;
    listError = null;
    notifyListeners();
    try {
      final data = await _getJson('/api/countries');
      if (generation != _listLoadGeneration) {
        return;
      }
      countries = List<Map<String, dynamic>>.from(
        (data['countries'] as List).map((e) => Map<String, dynamic>.from(e)),
      );
    } catch (e) {
      if (generation != _listLoadGeneration) {
        return;
      }
      listError = noServerConnectionMessage;
    }
    if (generation != _listLoadGeneration) {
      return;
    }
    loadingList = false;
    notifyListeners();
  }

  Future<void> loadRooms(String country) async {
    final normalizedCountry = country.trim().toUpperCase();
    if (normalizedCountry.isEmpty) {
      rooms = [];
      listError = 'ما گدرنا نحدد الدولة';
      loadingList = false;
      notifyListeners();
      return;
    }
    final generation = ++_listLoadGeneration;
    final cacheKey = roomListCacheKey(httpBase, normalizedCountry);
    loadingList = true;
    listError = null;
    final memoryCache = _roomListsMemory[cacheKey];
    rooms = memoryCache == null
        ? []
        : memoryCache.map((room) => Map<String, dynamic>.from(room)).toList();
    notifyListeners();
    try {
      if (memoryCache == null) {
        final saved = await _readRoomListCache(cacheKey);
        if (generation != _listLoadGeneration) {
          return;
        }
        if (saved != null) {
          _rememberRoomList(cacheKey, saved);
          rooms = saved.map((room) => Map<String, dynamic>.from(room)).toList();
          notifyListeners();
        }
      }

      final data = await _getJson(
        '/api/rooms?country=${Uri.encodeQueryComponent(normalizedCountry)}',
      );
      final freshRooms = List<Map<String, dynamic>>.from(
        (data['rooms'] as List).map((e) => Map<String, dynamic>.from(e)),
      );
      _rememberRoomList(cacheKey, freshRooms);
      unawaited(_writeRoomListCache(cacheKey, freshRooms));
      if (generation != _listLoadGeneration) {
        return;
      }
      rooms = freshRooms;
    } catch (e) {
      if (generation != _listLoadGeneration) {
        return;
      }
      listError = noServerConnectionMessage;
    }
    if (generation != _listLoadGeneration) {
      return;
    }
    loadingList = false;
    notifyListeners();
  }

  void _rememberRoomList(String key, List<Map<String, dynamic>> value) {
    _roomListsMemory.remove(key);
    _roomListsMemory[key] = value
        .map((room) => Map<String, dynamic>.from(room))
        .toList();
    while (_roomListsMemory.length > 12) {
      _roomListsMemory.remove(_roomListsMemory.keys.first);
    }
  }

  Future<List<Map<String, dynamic>>?> _readRoomListCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.length > _maxPersistedRoomJsonLength) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['rooms'] is! List) {
        return null;
      }
      final savedAt = (decoded['savedAt'] as num?)?.toInt() ?? 0;
      if (!roomListCacheIsFresh(
        savedAt,
        DateTime.now().millisecondsSinceEpoch,
      )) {
        return null;
      }
      final rawRooms = decoded['rooms'] as List;
      if (rawRooms.length > _maxPersistedRoomCount) {
        return null;
      }
      return rawRooms
          .map((room) => Map<String, dynamic>.from(room as Map))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeRoomListCache(
    String key,
    List<Map<String, dynamic>> value,
  ) async {
    if (value.length > _maxPersistedRoomCount) {
      return;
    }
    try {
      final encoded = jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'rooms': value,
      });
      if (encoded.length > _maxPersistedRoomJsonLength) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, encoded);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> createRoom(
    String country,
    String name,
    String owner,
  ) async {
    try {
      final r = await http
          .post(
            Uri.parse('$httpBase/api/rooms'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({
              'country': country,
              'name': name,
              'owner': owner,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) {
        return null;
      }
      final data = jsonDecode(utf8.decode(r.bodyBytes));
      return Map<String, dynamic>.from(data['room']);
    } catch (_) {
      return null;
    }
  }

  void joinRoom(
    Map<String, dynamic> room,
    String displayName,
    String avatar, {
    bool resuming = false,
    bool avatarPicked = false,
  }) {
    final leaving = _leavingRoom;
    if (leaving != null) {
      final attempt = ++_entryAttempt;
      unawaited(leaving.then((_) {
        if (!_disposed && attempt == _entryAttempt) {
          joinRoom(room, displayName, avatar, resuming: resuming, avatarPicked: avatarPicked);
        }
      }));
      return;
    }
    if (resuming && _closedByServer) return;
    _avatarPickedForJoin = avatarPicked && !resuming;
    wipeDms = false;
    gatePending = false;
    joinError = null;
    joinErrorCode = null;
    _closedByServer = false;
    _resumeJoin = resuming;
    if (!resuming) profileStatus = '';
    accountsList = [];
    accountsScope = 'room';
    final nextRoomId = (room['id'] ?? 'main').toString();
    if (nextRoomId != roomId || !resuming) {
      welcomeCleared = false;
      dmReadingPositions.clear();
      _historyRequests.clear();
      _loadedDmHistory.clear();
      _openDmTabs.clear();
    }
    roomId = nextRoomId;
    roomName = (room['name'] ?? '').toString();
    roomCountry = (room['country'] ?? '').toString();
    notifyListeners();
    join(displayName, avatar);
  }

  /// يشيل أنصاف الإيموجي المكسورة (تطلع «?» عند الكل) ويخلي الباقي.
  static String cleanChatText(String text) => text.replaceAll(
    RegExp(r'[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]'),
    '',
  );

  void sendChat(String text, {List<String> mentions = const <String>[]}) {
    final trimmed = cleanChatText(text).trim();
    if (trimmed.isEmpty) {
      return;
    }
    if (stoppedChat) {
      moderationNotice = stoppedReason.isEmpty
          ? 'أنت موقوف — ما تكدر تحجي بالدردشة حالياً'
          : 'أنت موقوف — $stoppedReason';
      moderationNoticeIsError = true;
      notifyListeners();
      return;
    }
    _localSeq += 1;
    // الرسالة تطلع فوراً بنفس لوني وعلامتي (مو أسود وبعدين يتغيّر لما
    // يرد السيرفر).
    Member? me;
    for (final m in members) {
      if (m.id == selfId) {
        me = m;
        break;
      }
    }
    final local = ChatMessage(
      id: 'local-$_localSeq',
      text: trimmed,
      from: selfId,
      name: name,
      // نفس الايقونة اللي يشوفها الكل (اللي ثبتها السيرفر)، مو آخر وحدة
      // اخترتها بالغرفة — قبل جانت تطلع القديمة لحظة وبعدين تتبدّل.
      avatar: _effectiveSelfAvatar(me),
      at: DateTime.now(),
      pending: true,
      mentions: mentions,
      textColor: profileTextColor,
      textSize: profileTextSize,
      textBold: profileTextBold,
      textItalic: profileTextItalic,
      verified: me?.registered ?? false,
      profileType: me?.registeredProfileType ?? '',
    );
    chat.add(local);
    chatRevision++;
    _scheduleChatUpdate();
    _send('chat', {'text': trimmed, 'mentions': mentions});
  }

  /// بعد «مسح النص» الصفحة تبقى فاضية — حتى رسالة الترحيب ما ترجع.
  bool welcomeCleared = false;

  void clearRoomChat() {
    chat = <ChatMessage>[];
    chatRevision++;
    welcomeCleared = true;
    notifyListeners();
  }

  /// «مسح النص للجميع» — للمشرف.
  void clearRoomChatForAll() => _send('chat.clearAll', {});

  /// صورة بالعام (والمؤقتة). السيرفر الجديد: الصورة تنرفع بطلب لحاله
  /// والسوكت ياخذ رقمها بس — صوتي ما يوكف ولا لحظة وقت الرفع.
  Future<bool> sendImageChat({
    required String media,
    required String mime,
    int ephemeralSeconds = 0,
  }) async {
    if (stoppedChat || accountUser == null || !joined || media.isEmpty) {
      moderationNotice = stoppedChat
          ? 'أنت موقوف — ما تكدر ترسل بالدردشة'
          : 'إرسال الصور متاح للحسابات المسجلة فقط';
      moderationNoticeIsError = true;
      notifyListeners();
      return false;
    }
    final fields = <String, dynamic>{
      'kind': 'image',
      'mime': mime,
      'text': '',
      if (ephemeralSeconds > 0) 'ephemeral': true,
      if (ephemeralSeconds > 0) 'ephemeralSeconds': ephemeralSeconds,
    };
    if (canUploadSeparately) {
      List<int> bytes;
      try {
        bytes = base64Decode(media);
      } catch (_) {
        bytes = const <int>[];
      }
      final uploadId = await _uploadMedia(bytes, mime);
      if (uploadId == null || !joined) {
        moderationNotice = 'تعذر رفع الصورة — تأكد من النت وجرّب مرة ثانية';
        moderationNoticeIsError = true;
        notifyListeners();
        return false;
      }
      if (ephemeralSeconds <= 0) {
        _recentSentImages.add(
          bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        );
        while (_recentSentImages.length > 3) {
          _recentSentImages.removeAt(0);
        }
      }
      _send('chat', {...fields, 'uploadId': uploadId});
      return true;
    }
    _send('chat', {...fields, 'media': media});
    return true;
  }

  /* ═══ الصورة المؤقتة (تدمير ذاتي) ═══
   * الصورة ما توصل ويا العام — نطلبها من السيرفر لمن ينضغط عليها، وهو
   * يرجّعها مرة وحدة بس لكل جهاز. [ephemeralState]: id ← opened / expired
   * حتى الفقاعة تبين «انفتحت» أو «انتهت». */
  final ValueNotifier<Map<String, String>> ephemeralState =
      ValueNotifier<Map<String, String>>(const <String, String>{});
  final Map<String, Completer<Map<String, dynamic>>> _ephemeralWaits = {};

  void markEphemeral(String messageId, String state) {
    if (messageId.isEmpty || ephemeralState.value[messageId] == state) {
      return;
    }
    ephemeralState.value = <String, String>{
      ...ephemeralState.value,
      messageId: state,
    };
  }

  /// يطلب الصورة: {media, mime, seconds} أو {error, message}.
  Future<Map<String, dynamic>> openEphemeral(String messageId) async {
    if (!joined || messageId.isEmpty) {
      return const <String, dynamic>{
        'error': 'offline',
        'message': 'لازم تكون داخل الغرفة',
      };
    }
    final running = _ephemeralWaits[messageId];
    if (running != null) {
      return running.future;
    }
    final completer = Completer<Map<String, dynamic>>();
    _ephemeralWaits[messageId] = completer;
    _send('ephemeral.open', {'id': messageId});
    try {
      var reply = await completer.future.timeout(
        const Duration(seconds: 20),
      );
      final link = (reply['url'] ?? '').toString();
      if ((reply['error'] ?? '').toString().isEmpty &&
          (reply['media'] ?? '').toString().isEmpty &&
          link.startsWith('/api/ephemeral-media/')) {
        // السيرفر الجديد يرجّع رابط مرة وحدة (دقيقة) بدل الصورة نفسها،
        // حتى ما تعبر الصورة بسوكت الصوت. نسحبها بطلب لحاله.
        final bytes = await _downloadEphemeral(link);
        if (bytes == null) {
          markEphemeral(messageId, 'opened');
          return const <String, dynamic>{
            'error': 'timeout',
            'message': 'ما وصلت الصورة — تأكد من النت',
          };
        }
        reply = <String, dynamic>{...reply, 'bytes': bytes};
      }
      final error = (reply['error'] ?? '').toString();
      if (error == 'opened' || error == 'own') {
        markEphemeral(messageId, 'opened');
      } else if (error == 'expired') {
        markEphemeral(messageId, 'expired');
      } else if (error.isEmpty) {
        markEphemeral(messageId, 'opened');
      }
      return reply;
    } on TimeoutException {
      return const <String, dynamic>{
        'error': 'timeout',
        'message': 'ما وصلت الصورة — جرّب مرة ثانية',
      };
    } finally {
      _ephemeralWaits.remove(messageId);
    }
  }

  /// رابط الصورة المؤقتة ينفتح مرة وحدة بس: ما نخزنه ولا نعيد بعد ما يرد.
  Future<Uint8List?> _downloadEphemeral(String link) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await http
            .get(Uri.parse('$httpBase$link'))
            .timeout(const Duration(seconds: 25));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
        return null;
      } on TimeoutException {
        return null;
      } catch (_) {
        // ما وصل للسيرفر أصلاً (النت تبدّل): نجرب مرة ثانية.
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    }
    return null;
  }

  void _absorbChat(ChatMessage incoming) {
    if (incoming.from == selfId && incoming.from != null) {
      final at = chat.indexWhere((m) => m.pending && m.text == incoming.text);
      if (at != -1) {
        chat[at] = incoming;
        chatRevision++;
        _scheduleChatUpdate();
        return;
      }
    }
    chat.add(incoming);
    chatRevision++;
    _scheduleChatUpdate();
  }

  Future<void>? _leavingRoom;
  int _entryAttempt = 0;

  void leave() {
    _entryAttempt++;
    if (_leavingRoom != null) return;
    _wantJoin = false;
    _resumeJoin = false;
    profileStatus = '';
    _send('leave');
    joined = false;

    dmReadingPositions.clear();
    _historyRequests.clear();
    _loadedDmHistory.clear();
    _openDmTabs.clear();
    wipeDms = true;
    for (final timer in _dmPendingTimers.values) { timer.cancel(); }
    _dmPendingTimers.clear();
    _pendingDmById.clear();
    dms.clear();
    dmUnread.clear();
    dmPeersLeft.clear();
    _dmResetAt.clear();
    dmContacts.clear();
    dmOpenWith = null;
    resetRoomState();
    notifyListeners();
    _pendingLogin = null;
    _pendingRegisteredLogin = null;
    _sessionToken = null;
    // «صاعد على المايك وأضغط رجوع ← موافق — الصفحة تعلك»: سد المايك وغلق
    // اتصالات الصوت (WebRTC) يشتغل على خيط أندرويد الرئيسي ويوكف حركة
    // الشاشة لحظتها. هسه المايك ينكتم فوراً (رخيص) والتنظيف الثقيل يبدي
    // بعد ما تخلص حركة الرجوع لقائمة الغرف. الدخول الجاي ينتظره تلقائياً.
    for (final track in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      try {
        track.enabled = false;
      } catch (_) {}
    }
    _leavingRoom = Future<void>.delayed(const Duration(milliseconds: 420))
        .then((_) => _teardown())
        .catchError((Object error) {
      _note('Room cleanup: $error');
    }).whenComplete(() { _leavingRoom = null; });
  }

  void resetRoomState() {
    _onMicDevices = <String>{};
    _micSoundsPrimed = false;
    _songSession = '';
    _tamraSession = '';
    unawaited(_stopOwnTamra());
    gateRequests.clear();
    deafened = false;
    handRaised = false;
    stopped = false;
    stopScopes = <String>{};
    stoppedReason = '';
    micOn = false;
    _windowsBroadcastRequested = false;
    _syncWindowsDirectAudio();
    selfVoiceMuted = false;
    myRank = 1;
    myRoomPermissions = <String, bool>{};
    micLeftLive = 0;
    micClock.value = 0;
    accountsList = [];
    accountsScope = 'room';
    isAppOwner = false;
    canModerate = false;
    canManageMods = false;
    unawaited(RoomMusic.i.stop());
  }

  Future<bool>? _openingRtcMic;
  int _captureGeneration = 0;

  Future<bool> openMicrophone() {
    final ending = _endingMicTurn;
    if (ending != null) {
      return ending.then((_) => openMicrophone());
    }
    final pending = _openingRtcMic;
    if (pending != null) {
      return pending;
    }
    final opening = _openRtcMicrophone(_captureGeneration);
    _openingRtcMic = opening;
    return opening.whenComplete(() {
      if (identical(_openingRtcMic, opening)) {
        _openingRtcMic = null;
      }
    });
  }


  /* «ربطت سماعة وانا على المايك، المايكرفون ما يتحول الا انزل واصعد»:
   * لمن تنربط/تنفك سماعة نعيد فتح المايك (على السماعة الجديدة، وإلغاء
   * الصدى حسب وجودها) ونبدّل الصوت المرسل بلا ما ننزل من الدور. */
  bool _restartingMic = false;
  bool _restartMicAgain = false;

  Future<void> _restartMicForRoute() async {
    if (_disposed || !joined || !micOn) return;
    if (_restartingMic) {
      _restartMicAgain = true;
      return;
    }
    _restartingMic = true;
    try {
      do {
        _restartMicAgain = false;
        final old = _localStream;
        if (old == null || selfVoiceMuted) return;
        _captureGeneration++;
        _localStream = null;
        for (final track in old.getTracks()) {
          try { await track.stop(); } catch (_) {}
        }
        try { await old.dispose(); } catch (_) {}
        final ok = await openMicrophone();
        if (ok && _allowedToSend) await _applyLocalAudio();
        _note('mic reopened after headset change: $ok');
      } while (_restartMicAgain && !_disposed && micOn);
    } finally {
      _restartingMic = false;
    }
  }

  /* «يدعم الكرتف (كرت كرتيف) بصورة عامة»: «الافتراضي» بنوع المايك والسماعات
   * صار الجهاز الافتراضي بإعدادات صوت ويندوز — مثل لقانا وباقي البرامج — مو
   * جهاز «الاتصالات» اللي WebRTC ياخذه وحده. فإذا كرت الكرتيف هو الافتراضي
   * بويندوز، البرنامج يشتغل عليه بلا ما تختاره. إذا ما لكينا جهاز بنفس الاسم
   * يرجع فاضي ويبقى مثل قبل. */
  Future<String> _windowsDefaultDeviceId(String kind) async {
    try {
      final names = await const MethodChannel('rooh/windows_playback_capture')
          .invokeMapMethod<String, dynamic>('defaultDevices');
      final name = (names?[kind == 'audioinput' ? 'input' : 'output'] ?? '')
          .toString()
          .trim();
      if (name.isEmpty) return '';
      final devices = await navigator.mediaDevices.enumerateDevices();
      for (final device in devices) {
        if (device.kind == kind && device.label.trim() == name) {
          return device.deviceId;
        }
      }
    } catch (_) {}
    return '';
  }

  /// الحاسبة («نوع السماعات» بنافذة «أنا»): السماعة المختارة تتطبق كل دخول.
  Future<void> _applySavedSpeakerDevice() async {
    if (kIsWeb || !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString('ui.speakerDeviceId') ?? '';
      if (id.isEmpty && Platform.isWindows) {
        id = await _windowsDefaultDeviceId('audiooutput');
      }
      if (id.isEmpty) return;
      await const MethodChannel('FlutterWebRTC.Method').invokeMethod<void>(
        'selectAudioOutput',
        <String, dynamic>{'deviceId': id},
      );
    } catch (_) {}
  }

  Future<bool> _openRtcMicrophone(int generation) async {
    if (_localStream != null) {
      return true;
    }

    _note('openMicrophone: requesting');

    /* 6.59.26: «من اسوي مشاركة صوت الاغنية يطلع مرتين — خذ طريقة ربط الصوت
     * كامل من سورس 6.59.15»: نفس إعداد المايك الأصلي بالضبط. */
    // الحاسبة (نافذة «أنا»، «نوع المايك»): الجهاز المختار بس إذا انختار —
    // غير هيج نفس الإعداد الأصلي بالضبط.
    var chosenMic = '';
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      try {
        final prefs = await SharedPreferences.getInstance();
        chosenMic = prefs.getString('ui.micDeviceId') ?? '';
      } catch (_) {}
      // «الافتراضي» = المايك الافتراضي بويندوز (مثل كرت الكرتيف).
      if (chosenMic.isEmpty && Platform.isWindows) {
        chosenMic = await _windowsDefaultDeviceId('audioinput');
      }
      if (_disposed || generation != _captureGeneration) return false;
      if (chosenMic.isNotEmpty) {
        try {
          await const MethodChannel('FlutterWebRTC.Method').invokeMethod<void>(
            'selectAudioInput',
            <String, dynamic>{'deviceId': chosenMic},
          );
        } catch (_) {}
      }
    }
    /* 6.59.75 «اثنين صاعدين مشترك بلا سماعة — الصوت يرجع صدى يمي ويمه ويم
     * المستمعين»: المايك جان ينفتح بلا إلغاء صدى، فصوت الثاني يطلع من
     * سماعة هاتفي، والمايك مالي يلتقطه ويرجّعه للغرفة. هسه بالهاتف إذا
     * ماكو سماعة (سلكية/بلوتوث) ينفتح المايك بإلغاء الصدى (AEC)؛ وإذا أكو
     * سماعة يبقى صافي مثل قبل. ربط أو فصل السماعة يعيد فتح المايك
     * (onHeadsetChanged) فيتبدّل لحاله. */
    // Windows microphone is a speech path, not the device-music path.
    var echoGuard = usesWindowsDirectAudio;
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        echoGuard = !(await RoohKeepAlive.headsetConnected()
            .timeout(const Duration(seconds: 2)));
      } catch (_) {
        echoGuard = true;
      }
      if (_disposed || generation != _captureGeneration) return false;
    }
    _note('openMicrophone: echoGuard=$echoGuard');
    _micEchoGuard = echoGuard;
    // Windows mic gain is independent from the unprocessed system-audio capture.
    final windowsMicGain = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    final attempts = <Map<String, dynamic>>[
      {
        'audio': <String, dynamic>{
          'echoCancellation': echoGuard,
          // بلا سماعة: كاتم الضوضاء يشيل بقايا الصدى اللي يفلت من الإلغاء.
          'noiseSuppression': echoGuard,
          'autoGainControl': windowsMicGain,
          'channelCount': 1,
          'sampleRate': {'ideal': 48000},
          if (chosenMic.isNotEmpty) 'deviceId': chosenMic,
          if (chosenMic.isNotEmpty || echoGuard || windowsMicGain)
            'optional': [
              if (chosenMic.isNotEmpty) {'sourceId': chosenMic},
              if (echoGuard) {'googEchoCancellation': true},
              if (echoGuard) {'googEchoCancellation2': true},
              if (echoGuard) {'googDAEchoCancellation': true},
              if (echoGuard) {'googNoiseSuppression': true},
              if (windowsMicGain) {'googAutoGainControl': true},
              if (windowsMicGain) {'googAutoGainControl2': true},
            ],
        },
        'video': false,
      },
    ];

    Object? lastError;
    // إعداد WebRTC (هواتف الكامرة السودة) قبل أول استعمال.
    await CameraQuirks.init();
    if (_disposed || generation != _captureGeneration) return false;
    RoohKeepAlive.micActive = true;
    await RoohKeepAlive.setAudioRoute(joined);
    for (var round = 0; round < 2; round += 1) {
      for (final constraints in attempts) {
        try {
          final stream = await navigator.mediaDevices.getUserMedia(constraints);
          if (_disposed || generation != _captureGeneration) {
            for (final track in stream.getTracks()) { await track.stop(); }
            await stream.dispose();
            return false;
          }
          _localStream = stream;
          break;
        } catch (e) {
          lastError = e;
          _note('getUserMedia rejected: $e');
        }
      }
      if (_localStream != null) {
        break;
      }
      if (kIsWeb) {
        break;
      }
      final granted = await _askSystemPermission();
      if (!granted) {
        break;
      }
    }

    if (_localStream == null) {
      RoohKeepAlive.micActive = false;
      await RoohKeepAlive.setAudioRoute(joined);
      micError = _describe(lastError);
      micNeedsSettings =
          lastError != null &&
          (lastError.toString().toLowerCase().contains('denied') ||
              lastError.toString().toLowerCase().contains('permission'));
      microphoneReady = false;
      notifyListeners();
      return false;
    }

    final openedStream = _localStream!;
    RoohKeepAlive.micActive = true;
    await RoohKeepAlive.setAudioRoute(true);
    if (!identical(openedStream, _localStream)) {
      return false;
    }
    for (final track in openedStream.getAudioTracks()) {
      track.onEnded = () {
        if (!identical(_localStream, openedStream)) {
          return;
        }
        _localStream = null;
        microphoneReady = false;
        unawaited(openedStream.dispose());
      };
      track.enabled = !(selfVoiceMuted || _tamraHoldsMic);
    }
    microphoneReady = true;
    micError = null;
    micNeedsSettings = false;
    notifyListeners();
    return true;
  }

  bool micGranted = false;
  bool notifGranted = false;
  bool permissionsAsked = false;

  Future<void> requestStartupPermissions() async {
    if (kIsWeb) {
      return;
    }
    permissionsAsked = true;
    notifyListeners();

    try {
      final mic = await Permission.microphone.request().timeout(
        const Duration(seconds: 25),
      );
      micGranted = mic.isGranted;
      if (!micGranted) {
        final blocked = mic.isPermanentlyDenied || mic.isRestricted;
        micError = blocked
            ? 'إذن المايك مرفوض — افتح إعدادات التطبيق وسمّح المايك'
            : 'إذن المايك مطلوب حتى تكدر تتكلم بالغرفة';
        micNeedsSettings = blocked;
      } else {
        micError = null;
        micNeedsSettings = false;
      }
    } catch (e) {
      _note('mic permission: $e');
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try { await Permission.bluetoothConnect.request(); } catch (_) {}
    }
    try {
      final n = await Permission.notification.request().timeout(
        const Duration(seconds: 12),
      );
      notifGranted = n.isGranted;
    } catch (_) {}

    notifyListeners();
  }

  Future<void> refreshPermissions() async {
    if (kIsWeb) {
      return;
    }
    try {
      micGranted = await Permission.microphone.isGranted;
      notifGranted = await Permission.notification.isGranted;
      if (micGranted) {
        micError = null;
        micNeedsSettings = false;
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<bool> _askSystemPermission() async {
    try {
      try {
        if (!await Permission.notification.isGranted) {
          await Permission.notification.request().timeout(
            const Duration(seconds: 8),
          );
        }
      } catch (_) {}
      final asked = await Permission.microphone.request().timeout(
        const Duration(seconds: 20),
      );
      if (asked.isGranted) {
        return true;
      }
      if (asked.isPermanentlyDenied || asked.isRestricted) {
        micError = 'إذن المايك مرفوض — افتح إعدادات التطبيق وسمّح المايك';
        micNeedsSettings = true;
      }
      return false;
    } catch (e) {
      _note('permission request skipped: $e');
      return false;
    }
  }

  void noteExternalError(String message) {
    micError = message;
    microphoneReady = false;
    notifyListeners();
  }

  Future<void> openSystemSettings() async {
    try {
      await openAppSettings();
    } catch (e) {
      _note('openAppSettings failed: $e');
    }
  }

  String _describe(Object? error) {
    final text = error?.toString().toLowerCase() ?? '';
    if (text.contains('permission') ||
        text.contains('denied') ||
        text.contains('notallowed')) {
      return 'إذن المايك مرفوض — فعّله من إعدادات التطبيق';
    }
    if (text.contains('in use') || text.contains('busy')) {
      return 'المايك مستعمل من برنامج ثاني — سكّره وحاول مرة ثانية';
    }
    if (text.contains('notfound') || text.contains('no device')) {
      return 'ما لگينا مايك بهذا الجهاز';
    }
    return 'تعذر تشغيل المايك';
  }

  Future<void> closeMicrophone() async {
    _captureGeneration++;
    _micReleasedByMute = false;
    final stream = _localStream;
    _localStream = null;
    RoohKeepAlive.micActive = false;
    await RoohKeepAlive.setAudioRoute(joined);
    microphoneReady = false;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
    }
  }

  bool handRaised = false;

  void toggleHand() {
    handRaised = !handRaised;
    notifyListeners();
    _send('hand', {'raised': handRaised});
  }

  void _beginMicTurn() {
    if (micOn) return;
    micOn = true;
    setSelfVoiceMuted(false);
    // «من اسوي ميوت (كتم) واصعد مايك دينفك تلقائي — المفروض ما يفتح
    // تلقائي» (v6.59.61): الكتم يبقى مثل ما هو لحد ما المستخدم يفكه بنفسه.
  }

  Future<void>? _endingMicTurn;

  Future<void> _releaseMicTurn() async {
    try {
      await shareCapture.stop();
    } finally {
      await closeMicrophone();
    }
  }

  Future<void> toggleMic() async {
    if (stoppedTalk && !micOn) {
      moderationNotice = stoppedReason.isEmpty
          ? 'أنت موقوف — ما تكدر تصعد مايك حالياً'
          : 'أنت موقوف — $stoppedReason';
      moderationNoticeIsError = true;
      notifyListeners();
      return;
    }

    if (!micOn && !canTalkByPolicy) {
      moderationNotice = 'المايك مسكّر لحسابك بهذي الغرفة';
      moderationNoticeIsError = true;
      notifyListeners();
      return;
    }

    if (micOn) {
      _userMicOffAt = DateTime.now().millisecondsSinceEpoch;
      micOn = false;
      _windowsBroadcastRequested = false;
      _syncWindowsDirectAudio();
      selfVoiceMuted = false;
      _send('mic', {'muted': true});
      final ending = _releaseMicTurn();
      _endingMicTurn = ending;
      notifyListeners();
      try {
        await ending;
      } finally {
        _endingMicTurn = null;
      }
      await _applyLocalAudio();
      notifyListeners();
      return;
    }

    if (micMode == 'timed' && micHolder.isNotEmpty && micHolder != myDeviceId) {
      // اني بالدور وضغطت المايك مرة ثانية: أنزل من الدور (قبل كان الزر
      // يبقى كأنه مضغوط وما أكدر أنزل).
      if (micQueue.contains(myDeviceId)) {
        _windowsBroadcastRequested = false;
        _syncWindowsDirectAudio();
        _send('mic', {'muted': true});
        micQueue = micQueue.where((id) => id != myDeviceId).toList();
        notifyListeners();
        return;
      }
      if (usesWindowsDirectAudio) _windowsBroadcastRequested = true;
      _send('mic', {'muted': false});
      // بلا رسالة «المايك مشغول»: زر المايك يبين مضغوط وأنا بالدور.
      if (!micQueue.contains(myDeviceId)) {
        micQueue = [...micQueue, myDeviceId];
      }
      notifyListeners();
      return;
    }

    /* «تأخير من اضغط زر المايك — محد صاعد بس اني، يطول لين يصعد»: قبل جان
     * يفتح المايك بالهاتف أول (ثانية تقريباً بأندرويد) وبعدين يطلب من
     * السيرفر. هسه الطلب يروح للسيرفر بنفس لحظة الضغط والمايك ينفتح بنفس
     * الوقت — الزر ينضغط أول ما يرد السيرفر. إذا المايك ما انفتح ننزل. */
    _micPressPending = true;
    if (usesWindowsDirectAudio) _windowsBroadcastRequested = true;
    _send('mic', {'muted': false});
    final bool ok;
    try {
      ok = await openMicrophone();
    } finally {
      _micPressPending = false;
    }
    if (!ok) {
      _windowsBroadcastRequested = false;
      _syncWindowsDirectAudio();
      _note('mic open failed: $micError');
      _send('mic', {'muted': true});
      notifyListeners();
      return;
    }
    _beginMicTurn();
    try {
      await _applyLocalAudio();
    } catch (e, st) {
      _note('applyLocalAudio ERROR: $e | ${st.toString().split('\n').first}');
    }
    notifyListeners();
  }

  /// سبب فشل مشاركة الصوت (المتصفح يكول شنو صار).
  String? get phoneAudioError {
    final e = shareCapture.error;
    return e.trim().isEmpty ? null : e;
  }

  Completer<bool>? _firstNativeShareSend;
  bool _shareRepair = false;
  bool _receivedNativeFrame = false;

  /* ═══ «الطمرة» (صوت صعودي للمايك) ═══
   * الملف يتخزن بالجهاز (مجلد البرنامج)، وينرفع للسيرفر لمن أكون داخل غرفة
   * (هسه، أو بأول دخول إذا اخترته وأنا برا). إيقافه يمسحه من السيرفر. */
  static const String tamraOnKey = 'ui.tamra.on';
  static const String tamraFileKey = 'ui.tamra.file';
  static const String tamraNameKey = 'ui.tamra.name';
  static const String tamraSyncedKey = 'ui.tamra.synced';
  static const int tamraMaxBytes = 2500000;

  static String tamraMime(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    return switch (ext) {
      'mp3' => 'audio/mpeg',
      'm4a' || 'mp4' => 'audio/mp4',
      'aac' => 'audio/aac',
      'ogg' || 'opus' => 'audio/ogg',
      'wav' => 'audio/wav',
      _ => 'application/octet-stream',
    };
  }

  /// يرفع الطمرة. يرجّع null إذا نجح، أو سبب الفشل.
  Future<String?> uploadTamra(List<int> bytes, String fileName) async {
    final key = _uploadKey;
    final connection = selfId;
    if (!joined || key.isEmpty || connection.isEmpty) return 'offline';
    try {
      final response = await http
          .post(
            Uri.parse('$httpBase/api/tamra'),
            headers: {
              'content-type': tamraMime(fileName),
              'x-rooh-conn': connection,
              'x-rooh-key': key,
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 90));
      if (response.statusCode == 200) return null;
      try {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (data is Map && data['error'] != null) return data['error'].toString();
      } catch (_) {}
      return 'تعذّر رفع الطمرة (${response.statusCode})';
    } catch (_) {
      return 'تعذّر الاتصال بالسيرفر';
    }
  }

  Future<bool> clearTamraOnServer() async {
    final key = _uploadKey;
    final connection = selfId;
    if (!joined || key.isEmpty || connection.isEmpty) return false;
    try {
      final response = await http
          .post(
            Uri.parse('$httpBase/api/tamra/clear'),
            headers: {'x-rooh-conn': connection, 'x-rooh-key': key},
          )
          .timeout(const Duration(seconds: 20));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// بعد كل دخول: إذا اخترت طمرة وأنا برا ← ترتفع هسه؛ وإذا طفيتها ← تنمسح.
  /* ═══ طمرتي تطلع من جهازي ═══
   * السيرفر ما يرسل لصاحب الطمرة طمرته (6.59.34)، فهنا نشغّلها من الملف
   * المحفوظ بالجهاز (أو من رابطها إذا الملف مو موجود).
   * ومنع الصدى مطفي (مثل 6.59.15)، فلو المايك يبقى مفتوح وهي تطلع من السماعة
   * يلقطها ويرجع يبثها والناس يسمعونها مرتين. لذلك صوتي ما يطلع لحد ما
   * تخلص طمرتي (أو أنزل)، وبعدها يرجع وحده. */
  AudioPlayer? _ownTamraPlayer;
  String _ownTamraSession = '';
  bool _tamraHoldsMic = false;
  bool get ownTamraPlaying => _tamraHoldsMic;

  void _applyMicEnabled() {
    for (final track in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = !(selfVoiceMuted || _tamraHoldsMic);
    }
    _applyShareHold();
  }

  /// «صوت المشاركة هم ما يطلع إلا تخلص الطمرة» (6.59.41): وقت طمرتي صوت
  /// المشاركة ينكتم (أندرويد/ويندوز: المستوى يصير 0 بنعومة؛ غيرها: المقطع
  /// ينطفي)، ولمن تخلص يرجع لنفس مستوى الشريط.
  void _applyShareHold() {
    unawaited(shareCapture.setGain(_tamraHoldsMic ? 0 : _effectiveShareGain(shareVolume.value)));
    for (final track in shareCapture.stream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = !_tamraHoldsMic;
    }
  }

  Timer? _tamraHoldTimer;

  Future<void> _playOwnTamra(String session) async {
    await _stopOwnTamra();
    if (_disposed) return;
    /* «المايك ما يبدي إلا تخلص الطمرة»: صوتي ينكتم من هسه (قبل ما يتحمّل
     * الملف حتى)، ويرجع بس لمن تخلص طمرتي عندي (وبعدها نص ثانية) أو يوكفها
     * السيرفر — وبكل الأحوال بعد دقيقة ونص كحد أقصى. */
    _ownTamraSession = session;
    _tamraHoldsMic = true;
    _applyMicEnabled();
    notifyListeners();
    _tamraHoldTimer?.cancel();
    _tamraHoldTimer = Timer(const Duration(seconds: 92), () {
      if (_ownTamraSession == session) unawaited(_stopOwnTamra());
    });
    final player = AudioPlayer(
      handleInterruptions: false,
      handleAudioSessionActivation: false,
      androidApplyAudioAttributes: false,
    );
    _ownTamraPlayer = player;
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = kIsWeb ? '' : (prefs.getString(tamraFileKey) ?? '');
      final url = members.where((m) => m.deviceId == myDeviceId).firstOrNull?.tamra ?? '';
      if (path.isNotEmpty && await File(path).exists()) {
        await player.setFilePath(path);
      } else if (url.isNotEmpty) {
        await player.setUrl('$httpBase$url');
      } else {
        throw StateError('no tamra');
      }
      await player.setClip(end: const Duration(seconds: 90));
      if (!identical(_ownTamraPlayer, player) || _disposed) return;
      // «إلغاء سماع الكل»: ما تطلع عندي، بس المايك يبقى ينتظرها تخلص.
      await player.setVolume(deafened ? 0 : 1);
      player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed && identical(_ownTamraPlayer, player)) {
          _tamraHoldTimer?.cancel();
          _tamraHoldTimer = Timer(const Duration(milliseconds: 500), () {
            if (_ownTamraSession == session) unawaited(_stopOwnTamra());
          });
        }
      });
      unawaited(player.play().catchError((Object _) {}));
    } catch (_) {
      // ما گدرنا نشغّلها عندي: المايك يبقى ينتظر لحد ما السيرفر يوكفها
      // (tamra.stop) أو الحد الأقصى.
      if (identical(_ownTamraPlayer, player)) {
        _ownTamraPlayer = null;
        try { await player.dispose(); } catch (_) {}
      }
    }
  }

  Future<void> _stopOwnTamra() async {
    final player = _ownTamraPlayer;
    _ownTamraPlayer = null;
    _tamraHoldTimer?.cancel();
    _tamraHoldTimer = null;
    _ownTamraSession = '';
    if (_tamraHoldsMic) {
      _tamraHoldsMic = false;
      if (!_disposed) {
        _applyMicEnabled();
        notifyListeners();
      }
    }
    if (player != null) {
      try { await player.stop(); } catch (_) {}
      try { await player.dispose(); } catch (_) {}
    }
  }

  Future<void> _syncTamraAfterJoin() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final on = prefs.getBool(tamraOnKey) ?? false;
      final synced = prefs.getBool(tamraSyncedKey) ?? false;
      if (on && !synced) {
        final path = prefs.getString(tamraFileKey) ?? '';
        if (path.isEmpty) return;
        final file = File(path);
        if (!await file.exists()) return;
        final bytes = await file.readAsBytes();
        final error = await uploadTamra(bytes, path);
        if (error == null) await prefs.setBool(tamraSyncedKey, true);
      } else if (!on && synced) {
        if (await clearTamraOnServer()) await prefs.setBool(tamraSyncedKey, false);
      }
    } catch (_) {}
  }

  /* ═══ مستوى صوت المشاركة ═══
   * «من اسوي مشاركة يظهر شريط انصّي المشاركة أو أعلّيها ويتنصّى يم الكل»:
   * صاحب المشاركة يحرك الشريط، السيرفر يوزّع المستوى، وكل السامعين يطبقونه
   * على صوت مشاركته (0 = صامت، 1 = عادي، 2 = ضعف). */
  final ValueNotifier<double> shareVolume = ValueNotifier<double>(1.0);
  final Map<String, double> _remoteShareVolumes = <String, double>{};
  Timer? _shareVolumeTimer;
  DateTime _shareVolumeSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _shareVolumeLoaded = false;

  Future<void> _loadShareVolume() async {
    if (_shareVolumeLoaded) return;
    _shareVolumeLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble('rooh.shareVolume');
      if (saved != null) shareVolume.value = saved.clamp(0.0, 1.0).toDouble();
    } catch (_) {}
  }

  /* «الصوت مو واضح — وشة أو عالي جدا — سوّي أعلى شي طبيعي جدا»: 100% هو
   * الصوت الأصلي بالضبط (بلا تكبير = بلا تشويه)، والشريط يمشي على إحساس
   * الأذن (المنتصف ≈ ربع القوة) مو خطي. */
  static double shareGainFor(double level) {
    final x = level.clamp(0.0, 1.0).toDouble();
    return x * x;
  }

  // Windows: the share slider now represents the actual signal amplitude.
  // Keep the existing curve on all other platforms and never boost above unity.
  double _effectiveShareGain(double level) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      return level.clamp(0.0, 1.0).toDouble();
    }
    return shareGainFor(level);
  }

  void setShareVolume(double value, {bool done = false}) {
    final level = (value.clamp(0.0, 1.0) * 100).round() / 100;
    shareVolume.value = level;
    // نرسل بحد أقصى كل 150 مِث وقت السحب، والقيمة الأخيرة دائماً توصل.
    // أندرويد/ويندوز: الصوت نفسه يتغير قبل ما ينرسل (فوري ومضمون عند الكل).
    unawaited(shareCapture.setGain(_tamraHoldsMic ? 0 : _effectiveShareGain(level)));
    final now = DateTime.now();
    _shareVolumeTimer?.cancel();
    if (done || now.difference(_shareVolumeSentAt).inMilliseconds >= 150) {
      _shareVolumeSentAt = now;
      _sendShareVolume(level);
    } else {
      _shareVolumeTimer = Timer(const Duration(milliseconds: 160), () {
        _shareVolumeSentAt = DateTime.now();
        _sendShareVolume(shareVolume.value);
      });
    }
    if (done) {
      unawaited(
        SharedPreferences.getInstance()
            .then((prefs) => prefs.setDouble('rooh.shareVolume', level))
            .catchError((Object _) => false),
      );
    }
  }

  /// السيرفر يوزّع للسامعين: إذا المرسل غيّر الصوت بنفسه (sender) السامع
  /// يشغّله عادي، وإلا السامع يطبّق المستوى (مشاركة الويب/الماك/لينكس).
  void _sendShareVolume(double level) {
    _send('share.volume', {
      'volume': _effectiveShareGain(level),
      'mode': shareCapture.nativeGain ? 'sender' : 'receiver',
    });
  }

  void _setRemoteShareVolume(String memberId, double value) {
    final level = value.clamp(0.0, 2.0).toDouble();
    if (_remoteShareVolumes[memberId] == level) return;
    _remoteShareVolumes[memberId] = level;
    final peer = _peers['share:$memberId'];
    if (peer == null) return;
    for (final track in peer.remoteAudioTracks) {
      unawaited(Helper.setVolume(level, track).catchError((Object _) {}));
    }
  }

  /* «أنا على المايك ومشغّل يوتيوب: صوته يجي بس من أحجي — أريد الناس يسمعونه
   * دائماً» (6.59.40): المايك يلقط اليوتيوب من السماعة، وتنقية الهاتف تشيله
   * لمن تسكت وتخليه يعبر لمن تحجي. الطريقة النظيفة هي «مشاركة صوت الهاتف»
   * (تاخذ الصوت من داخل الجهاز مباشرةً). فهذا الخيار يشغّل المشاركة وحدها
   * أول ما توصل للمايك. */
  static const String autoShareKey = 'ui.autoShareOnMic';

  /* v6.59.60 — الحاسبة: «بلا مشاركة، فوراً ياخذ الصوت من الحاسبة كامل
   * (الاغاني واليوتيوب) لمن ادخل الروم»: بويندوز صوت الحاسبة يطلع ويا المايك
   * تلقائياً (الخيار مفعّل من الأساس، ويتطفى من الاعدادات). الهاتف مثل قبل
   * (مطفي من الأساس). */
  static bool get autoShareDefault => !kIsWeb && Platform.isWindows;

  bool get usesWindowsDirectAudio => !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows;
  final _windowsDirectTurn = WindowsDirectAudioTurn();
  bool _windowsBroadcastRequested = false;
  bool _windowsAutoStarting = false;
  String _windowsAudioStatus = 'idle';

  String get windowsAudioStatus {
    if (!micOn) return 'عند التحدث: بث المايك وصوت الجهاز تلقائياً حسب الإعدادات';
    if (!_windowsBroadcastRequested) return 'المايك فقط (لم تطلب البث بنفسك)';
    return switch (_windowsAudioStatus) {
      'active' => 'بث مباشر: صوت الجهاز والمايك مستقلان',
      'starting' => 'جارٍ ربط صوت الجهاز المباشر…',
      'disabled' => 'صوت الجهاز متوقف في الإعدادات — المايك فقط',
      'failed' => 'تعذّر بث صوت الجهاز — المايك فقط',
      _ => 'في انتظار إذن المايك من السيرفر…',
    };
  }

  bool get _windowsDirectAuthorized => !_disposed &&
      _windowsBroadcastRequested && _allowedToSend && !stoppedTalk &&
      (micMode != 'timed' || hasTimedMicPermission(
        selfDeviceId: myDeviceId,
        holderId: micHolder,
        sharedIds: micShared,
      ));

  void _syncWindowsDirectAudio() {
    if (!usesWindowsDirectAudio) return;
    final allowed = _windowsDirectAuthorized;
    final wasAllowed = _windowsDirectTurn.authorized;
    final turn = _windowsDirectTurn.update(
      allowed: allowed,
      ready: microphoneReady,
      busy: _windowsAutoStarting || _firstNativeShareSend != null,
    );
    if (!allowed) {
      _windowsAudioStatus = 'idle';
      if (wasAllowed || shareCapture.active) unawaited(shareCapture.stop());
      return;
    }
    if (turn == null) return;
    _windowsAutoStarting = true;
    _windowsAudioStatus = 'starting';
    unawaited(_startWindowsDirectAudio(turn).whenComplete(() {
      _windowsAutoStarting = false;
      if (!_disposed) {
        _notify();
        _syncWindowsDirectAudio();
      }
    }));
  }

  Future<void> _startWindowsDirectAudio(int turn) async {
    bool current() => _windowsDirectTurn.isCurrent(turn) &&
        _windowsDirectAuthorized;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!current()) return;
      // Retain the explicit privacy opt-out and the crash-recovery safeguard.
      if (RoomShareCapture.disabledAfterCrash ||
          !(prefs.getBool(autoShareKey) ?? autoShareDefault)) {
        RoomShareCapture.disabledAfterCrash = false;
        _windowsAudioStatus = 'disabled';
        return;
      }
      final started = await _startDeviceAudio(turnIsCurrent: current);
      if (!current()) return;
      _windowsAudioStatus = started ? 'active' : 'failed';
      if (!started && shareCapture.error.isNotEmpty) {
        moderationNotice = shareCapture.error;
        moderationNoticeIsError = true;
        moderationNoticeAsDialog = false;
      }
    } catch (e) {
      if (current()) {
        _windowsAudioStatus = 'failed';
        _note('Windows direct audio: $e');
      }
    }
  }

  Future<void> _autoShareOnMicUp() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (RoomShareCapture.disabledAfterCrash) {
      RoomShareCapture.disabledAfterCrash = false;
      moderationNotice =
          'صوت الحاسبة انطفى لأن البرنامج طاح المرة الفاتت وهو شغّال — '
          'ترجّعه من الاعدادات: «ارسال صوت الحاسبة ويا المايك»';
      moderationNoticeIsError = false;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if ((prefs.getBool(autoShareKey) ?? autoShareDefault) != true) return;
    } catch (_) {
      return;
    }
    // ننتظر المايك يجهز (يفتح وينربط) — أقصى شي 8 ثواني.
    for (var i = 0; i < 40 && !_disposed; i++) {
      if (shareCapture.active) return;
      if (_allowedToSend && microphoneReady) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (_disposed || shareCapture.active || !_allowedToSend || !microphoneReady) return;
    final started = await togglePhoneAudioSharing();
    // الحاسبة: إذا ما گدرنا ناخذ صوتها، نكول السبب (مو نسكت).
    if (!started && !_disposed && !kIsWeb && Platform.isWindows && shareCapture.error.isNotEmpty) {
      moderationNotice = shareCapture.error;
      moderationNoticeIsError = true;
      moderationNoticeAsDialog = false;
      notifyListeners();
    }
  }

  Future<bool> togglePhoneAudioSharing() async {
    if (usesWindowsDirectAudio) return false;
    if (shareCapture.active) {
      await shareCapture.stop();
      return false;
    }
    return _startDeviceAudio();
  }

  Future<bool> _startDeviceAudio({bool Function()? turnIsCurrent}) async {
    bool allowed() => _allowedToSend && microphoneReady &&
        (turnIsCurrent?.call() ?? true);
    if (!allowed() || shareCapture.active) return false;
    final nativeCapture = !kIsWeb && (Platform.isWindows || Platform.isAndroid);
    final pending = nativeCapture ? Completer<bool>() : null;
    if (_firstNativeShareSend != null) {
      return false;
    }
    _firstNativeShareSend = pending;
    _receivedNativeFrame = false;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      await _loadShareVolume();
      await shareCapture.setGain(_tamraHoldsMic ? 0 : _effectiveShareGain(shareVolume.value));
      if (_disposed || !allowed()) {
        _firstNativeShareSend = null;
        return false;
      }
    }
    var started = await shareCapture.start();
    if (pending != null) {
      try {
        if (started) {
          started = await pending.future.timeout(
            const Duration(seconds: 20), onTimeout: () => false,
          );
          if (!started && shareCapture.active) {
            shareCapture.error = _receivedNativeFrame
                ? 'التقطنا الصوت بس قناة WebRTC ما أرسلت للغرفة. تحقق من اتصال سيرفر الصوت.'
                : 'ما وصلت عينات صوت من الجهاز. شغّل الأغنية وتأكد من مصدر المشاركة.';
            await shareCapture.stop();
          }
        }
      } finally {
        _firstNativeShareSend = null;
      }
    }
    if (started && (!allowed() || !shareCapture.active)) {
      await shareCapture.stop();
      return false;
    }
    if (started) {
      await _loadShareVolume();
      if (!allowed()) {
        await shareCapture.stop();
        return false;
      }
      // إذا المشاركة بدت وطمرتي شغّالة (مثل «مشاركة الصوت التلقائية»)، تبقى
      // مكتومة لحد ما تخلص.
      _applyShareHold();
      _sendShareVolume(shareVolume.value);
    }
    notifyListeners();
    return started;
  }

  Map<String, Member> _membersById = {};
  List<Member>? _indexedRoster;
  Map<String, Member> _membersByDevice = {};
  Member? memberByDevice(String? device) {
    if (!identical(_indexedRoster, members)) {
      _indexedRoster = members;
      _membersByDevice = {for (final member in members) member.deviceId: member};
    }
    return _membersByDevice[device];
  }

  Member? memberById(String? id) => _membersById[id];
  Member? _member(String id) => _membersById[id];
  bool get _allowedToSend => joined && status == LinkStatus.online &&
      micOn && _member(selfId)?.rtcTalk == true;
  bool _peerAllowed(_Peer p) => _wanted(p.id);
  bool _wanted(String id) {
    if (_disposed || !joined || status != LinkStatus.online) {
      return false;
    }
    if (id == '@mic') {
      return _allowedToSend;
    }
    if (id == '@share') {
      return _allowedToSend && shareCapture.active && shareCapture.stream == null;
    }
    if (id == '@display') {
      return _allowedToSend && shareCapture.active && shareCapture.stream != null;
    }
    if (id.startsWith('@music:')) {
      return (_songSession.isNotEmpty && id == '@music:$_songSession') ||
          (_tamraSession.isNotEmpty && id == '@music:$_tamraSession');
    }
    final sharing = id.startsWith('share:');
    final m = _member(sharing ? id.substring(6) : id);
    return m != null && m.id != selfId && !m.offline && m.rtcVoice && m.rtcTalk && (!sharing || m.rtcShare);
  }

  Future<void> _syncPeers() async {
    _syncWindowsDirectAudio();
    for (final id in _peers.keys.toList()) {
      if (!_wanted(id)) {
        await _closePeer(id);
      }
    }
    final ids = ['@mic','@share','@display','@music:$_songSession','@music:$_tamraSession', for (final m in members) ...[m.id,'share:${m.id}']];
    await Future.wait(ids.where(_wanted).map((id) async {
      try {
        final p = await _createPeer(id);
        if (identical(_peers[id], p) && _wanted(id)) {
          await _attachMic(p);
        }
      } catch (e) { _note('RTC $id: $e'); }
    }));
  }

  Future<void> _attachMic(_Peer p) async {
    if (p.id == '@display') {
      final t = shareCapture.stream?.getAudioTracks().firstOrNull;
      if (p.sender != null && p.sender!.track?.id != t?.id) {
        await p.sender!.replaceTrack(t);
      }
      return;
    }
    if (p.id != '@mic') {
      return;
    }
    final track = _allowedToSend ? _localStream?.getAudioTracks().firstOrNull : null;
    if (p.sender != null && p.sender!.track?.id != track?.id) {
      await p.sender!.replaceTrack(track);
    }
  }

  void _sendSharedFrame(Uint8List frame) {
    final pending = _firstNativeShareSend;
    if (pending != null && frame.isNotEmpty) {
      _receivedNativeFrame = true;
    }
    final peer = _peers['@share'];
    final ch = peer?.share;
    final queuedBytes = ch?.bufferedAmount ?? 0;
    if (peer != null && queuedBytes >= 2048) {
      peer.shareCongestionWatch
        ..reset()
        ..start();
    }
    if ((usesWindowsDirectAudio && (!_windowsDirectTurn.authorized || !_windowsDirectAuthorized)) ||
        !_allowedToSend || peer == null || ch == null || frame.isEmpty || frame.length > 1292 ||
        ch.state != RTCDataChannelState.RTCDataChannelOpen || queuedBytes > 8192) {
      return;
    }
    var wire = frame;
    if (_shareRepair && frame.length > 16 && frame[0] == 82 && frame[1] == 79 &&
        frame[2] == 80 && frame[3] == 49) {
      final previous = peer.previousShareFrame;
      peer.previousShareFrame = frame;
      // Carry one redundant frame only while the uplink queue has headroom.
      if (previous != null && previous.length + frame.length + 6 <= 1150 &&
          queuedBytes < 2048 && (!peer.shareCongestionWatch.isRunning ||
              peer.shareCongestionWatch.elapsedMilliseconds >= 1500)) {
        wire = Uint8List(6 + previous.length + frame.length);
        wire.setAll(0, [82, 79, 80, 50, previous.length >> 8, previous.length & 255]);
        wire.setAll(6, previous);
        wire.setAll(6 + previous.length, frame);
      }
    }
    final sent = ch.send(RTCDataChannelMessage.fromBinary(wire));
    if (pending != null && !pending.isCompleted) {
      unawaited(sent.then<void>((_) {
        if (!pending.isCompleted) {
          pending.complete(true);
        }
      }, onError: (Object _) {}));
    } else {
      unawaited(sent.catchError((Object _) {}));
    }
  }

  Future<_Peer> _createPeer(String remoteId) async {
    final inFlight = _pending[remoteId];
    if (inFlight != null) {
      return inFlight;
    }
    final existing = _peers[remoteId];
    if (existing != null) {
      return existing;
    }
    final future = _buildPeer(remoteId);
    _pending[remoteId] = future;
    try {
      return await future;
    } catch (_) {
      await _closePeer(remoteId);
      rethrow;
    } finally {
      _pending.remove(remoteId);
    }
  }

  Future<_Peer> _buildPeer(String remoteId) async {
    await CameraQuirks.init();
    final pc = await createPeerConnection({
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    });
    if (!_wanted(remoteId)) {
      await pc.close();
      throw StateError('Peer left the active room');
    }
    final peer = _Peer(id: remoteId, pc: pc, sid: (++_nextSession).toString());
    _peers[remoteId] = peer;

    pc.onTrack = (event) async {
      final track = event.track;
      if (track.kind != 'audio') {
        return;
      }
      peer.remoteAudioTracks.add(track);
      try {
        track.enabled = !deafened && _peerAllowed(peer);
        if (remoteId.startsWith('@music:')) {
          try { await Helper.setVolume(RoomMusic.i.volume, track); } catch (_) {}
        } else if (remoteId.startsWith('share:')) {
          try {
            await Helper.setVolume(_remoteShareVolumes[remoteId.substring(6)] ?? 1.0, track);
          } catch (_) {}
        } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android &&
            !remoteId.startsWith('share:') && !remoteId.startsWith('@')) {
          // Fixed gain for speech, independent of music and capture volume.
          try { await Helper.setVolume(1.35, track); } catch (_) {}
        }
        if (kIsWeb) {
          final renderer = RTCVideoRenderer();
          await renderer.initialize();
          final stream = await createLocalMediaStream('rtc-$remoteId');
          await stream.addTrack(track);
          if (!identical(_peers[remoteId], peer)) {
            await renderer.dispose(); await stream.dispose(); return;
          }
          peer.output = renderer;
          peer.outputStream = stream;
          renderer.srcObject = stream;
          renderer.muted = deafened;
        }
      } catch (_) {}
    };

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null || !identical(_peers[remoteId], peer)) {
        return;
      }
      final msg = {'to':remoteId,'sid':peer.sid,'kind':'ice','payload':{'candidate':candidate.toMap()}};
      if (peer.offered) { _send('signal',msg); } else { peer.early.add(msg); }
    };
    if (remoteId == '@share') {
      peer.share = await pc.createDataChannel('room-share', RTCDataChannelInit()
        ..negotiated = true
        ..id = 2
        ..ordered = !_shareRepair
        ..maxRetransmits = 1);
    } else {
      final tx = await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: (remoteId == '@mic' || remoteId == '@display') ? TransceiverDirection.SendOnly : TransceiverDirection.RecvOnly));
      if (remoteId == '@mic' || remoteId == '@display') { peer.sender = tx.sender; await _attachMic(peer); }
    }
    Future<void> recoverAudio() async {
      if (!identical(_peers[remoteId], peer)) return;
      await _closePeer(remoteId);
      if (_wanted(remoteId)) await _syncPeers();
    }
    pc.onConnectionState = (st) {
      if (!identical(_peers[remoteId], peer)) return;
      if (st == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        peer.timeout?.cancel();
      } else if (st == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        unawaited(recoverAudio());
      } else if (st == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        peer.timeout?.cancel();
        peer.timeout = Timer(const Duration(milliseconds: 900), recoverAudio);
      }
    };
    peer.timeout = Timer(const Duration(seconds: 20), recoverAudio);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    if (identical(_peers[remoteId],peer)) {
      _send('signal',{'to':remoteId,'sid':peer.sid,'kind':'offer','payload':{'sdp':offer.sdp,'type':'offer'}});
      peer.offered = true;
      for (final msg in peer.early) { _send('signal',msg); }
      peer.early.clear();
    }
    return peer;
  }

  Future<void> _closePeer(String remoteId) async {
    final peer = _peers.remove(remoteId);
    if (peer == null) {
      return;
    }
    peer.timeout?.cancel();
    _send('signal',{'to':remoteId,'sid':peer.sid,'kind':'close'});
    try {
      await peer.pc.close();
    } catch (_) {}
    await peer.output?.dispose();
    await peer.outputStream?.dispose();
    peer.remoteAudioTracks.clear();
    unawaited(refreshDiagnostics());
  }

  void _note(String line) {
    _dbg(line);
    try {
      diagSink?.call(line);
    } catch (_) {}
  }

  Future<void> _applyLocalAudio() async {
    await _syncPeers();
    for (final peer in _peers.values.toList()) {
      await _attachMic(peer);
    }
  }

  Future<void> _onSignal(Map<String, dynamic> message) async {
    final from = (message['from'] ?? '').toString();
    final kind = (message['kind'] ?? '').toString();
    final payload = message['payload'];
    final peer = _peers[from];
    if (peer == null || peer.sid != message['sid'] || !_wanted(from) || payload is! Map) {
      return;
    }
    if (kind == 'failed') { await _closePeer(from); return; }
    final data = Map<String,dynamic>.from(payload);
    if (kind == 'answer') {
      try {
        await peer.pc.setRemoteDescription(
          RTCSessionDescription(
            data['sdp']?.toString(),
            data['type']?.toString(),
          ),
        );
        await _flushCandidates(peer);
      } catch (e) {
        debugPrint('setRemote(answer) failed: $e');
      }
      return;
    }

    if (kind == 'ice') {
      final candidateJson = data['candidate'];
      if (candidateJson is! Map) {
        return;
      }
      final candidate = RTCIceCandidate(
        candidateJson['candidate']?.toString(),
        candidateJson['sdpMid']?.toString(),
        candidateJson['sdpMLineIndex'] is int
            ? candidateJson['sdpMLineIndex'] as int
            : 0,
      );
      if (await peer.pc.getRemoteDescription() == null) {
        peer.pending.add(candidate);
        return;
      }
      try {
        await peer.pc.addCandidate(candidate);
      } catch (e) {
        debugPrint('addIce failed: $e');
      }
    }
  }

  Future<void> _flushCandidates(_Peer peer) async {
    for (final candidate in peer.pending) {
      try {
        await peer.pc.addCandidate(candidate);
      } catch (_) {}
    }
    peer.pending.clear();
  }

  // Read WebRTC's actual audio levels. No capture, network traffic or room rebuild.
  // Unsupported reports return zero instead of inventing a signal.
  final Map<String, (double, double)> _meterEnergy = {};
  Future<(double, double)> sampleDesktopAudioLevels() async {
    if (_disposed || !joined) {
      _meterEnergy.clear();
      return (0.0, 0.0);
    }
    var mic = 0.0;
    var speaker = 0.0;
    final ids = <String>{};
    final peers = _peers.entries.toList();
    for (final entry in peers) {
      final local = entry.key == '@mic';
      if (local ? (!_allowedToSend || selfVoiceMuted) : (deafened || entry.key == '@share' || entry.key == '@display')) continue;
      try {
        final reports = await entry.value.pc.getStats();
        if (_disposed || !joined || !identical(_peers[entry.key], entry.value)) continue;
        for (final report in reports) {
          final v = report.values;
          final kind = v['kind'] ?? v['mediaType'];
          if (kind != 'audio') continue;
          if (local ? report.type != 'media-source' && report.type != 'track' : report.type != 'inbound-rtp') continue;
          final key = '${entry.key}:${report.id}';
          ids.add(key);
          double? numeric(Object? val) => val is num ? val.toDouble() : double.tryParse('$val');
          var level = numeric(v['audioLevel']);
          final energy = numeric(v['totalAudioEnergy']);
          final duration = numeric(v['totalSamplesDuration']);
          if (energy != null && duration != null && energy.isFinite && duration.isFinite) {
            final old = _meterEnergy[key];
            _meterEnergy[key] = (energy, duration);
            if (level == null && old != null && duration > old.$2 && energy >= old.$1) {
              level = math.sqrt((energy - old.$1) / (duration - old.$2));
            }
          }
          if (level == null || !level.isFinite) continue;
          final actual = level.clamp(0.0, 1.0).toDouble();
          if (local) { mic = math.max(mic, actual); }
          else { speaker = math.max(speaker, actual); }
        }
      } catch (_) { /* GET stats is optional; audio transport is untouched. */ }
    }
    _meterEnergy.removeWhere((key, _) => !ids.contains(key));
    if (_disposed || !joined) return (0.0, 0.0);
    if (usesWindowsDirectAudio && micOn) {
      final music = await shareCapture.sampleWindowsLevel();
      return (_allowedToSend && !selfVoiceMuted ? mic : 0.0, music);
    }
    return (_allowedToSend && !selfVoiceMuted ? mic : 0.0, deafened ? 0.0 : speaker);
  }

  bool _refreshingStats = false;

  Future<void> refreshDiagnostics() async {
    if (_refreshingStats || _disposed) {
      return;
    }
    _refreshingStats = true;
    try {
      await _refreshStats();
    } catch (_) {
      // Diagnostics must never interfere with a live voice connection.
    } finally {
      _refreshingStats = false;
    }
  }

  int _statsTick = 0;

  Future<void> _refreshStats() async {
    var connected = 0;
    var inBytes = 0;
    var outBytes = 0;
    final detail = <String>[];
    for (final entry in _peers.entries) {
      final peer = entry.value;
      final pcState = await peer.pc.getConnectionState();
      final isConnected =
          pcState == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (isConnected) {
        connected += 1;
      }
      var peerIn = 0;
      var peerOut = 0;
      var pair = '';
      try {
        final reports = await peer.pc.getStats();
        final byId = <String, Map<dynamic, dynamic>>{};
        for (final report in reports) {
          final v = report.values;
          byId[report.id] = v;
          final type = report.type;
          final kind = v['kind']?.toString();
          if (type == 'inbound-rtp' && kind == 'audio') {
            peerIn += (v['bytesReceived'] as num?)?.toInt() ?? 0;
          }
          if (type == 'outbound-rtp' && kind == 'audio') {
            peerOut += (v['bytesSent'] as num?)?.toInt() ?? 0;
          }
          if (type == 'transport') {
            final sel = v['selectedCandidatePairId']?.toString();
            if (sel != null && sel.isNotEmpty) {
              final p = byId[sel];
              if (p != null) {
                final l = byId[p['localCandidateId']?.toString() ?? ''];
                final r = byId[p['remoteCandidateId']?.toString() ?? ''];
                pair =
                    '${l?['candidateType'] ?? '?'}/${r?['candidateType'] ?? '?'}';
              }
            }
          }
        }
      } catch (_) {}
      inBytes += peerIn;
      outBytes += peerOut;
      detail.add(
        '${entry.key}:${pcState?.name ?? '?'} $pair '
        'in=$peerIn out=$peerOut',
      );
    }
    _statsTick += 1;
    if (joined && (_statsTick % 3 == 0)) {
      _note(
        'ST: connected=$connected mic=$micOn '
        'WebRTC[inBytes=$inBytes outBytes=$outBytes] '
        '${detail.isEmpty ? '' : ' | ${detail.join('  ')}'}',
      );
    }
    final changed = connected != connectedPeers ||
        inBytes != inboundBytes ||
        outBytes != outboundBytes;
    if (inBytes != inboundBytes || outBytes != outboundBytes) {
      _note('stats: connected=$connected in=$inBytes out=$outBytes');
    }
    connectedPeers = connected;
    inboundBytes = inBytes;
    outboundBytes = outBytes;
    /* قبل: كل ١٠ ثواني notifyListeners حتى لو ما تغيّر شي — الغرفة والعام
     * والأعضاء كلها تنبني من جديد = الواجهة تنشغل لحظة والصوت يتقطع («ء»
     * كل ١٠ ثواني). هسه بس إذا تغيّر رقم ظاهر. */
    if (changed && !_disposed) {
      notifyListeners();
    }
  }

  Future<void> _teardown() async {
    if (_disposed) {
      return;
    }
    await Future.wait<void>([
      camera.dispose(),
      for (final id in _peers.keys.toList()) _closePeer(id),
      shareCapture.stop(),
      closeMicrophone(),
    ]);
    _notify();
  }

  @override
  void dispose() {
    _echoRecheck?.cancel();
    dmAcceptMode.removeListener(_sendDmMode);
    _dmUiUpdates.dispose();
    publicChatUpdates.dispose();
    final frame = _chatFrame;
    if (frame != null) SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
    // التخلص من شاشة/نشاط Android مو مغادرة صريحة. leave() وحدها ترسل
    // أمر مغادرة؛ عند إغلاق النقل يعتمد الخادم مهلة الاستئناف.
    _wantJoin = false;
    _resumeJoin = false;
    _disposed = true;
    for (final timer in _dmPendingTimers.values) {
      timer.cancel();
    }
    _dmPendingTimers.clear();
    _retryTimer?.cancel();
    _netDelay?.cancel();
    _pulseTimer?.cancel();
    _micWatchdog?.cancel();
    _micTickTimer?.cancel();
    _shareVolumeTimer?.cancel();
    _netSub?.cancel();
    _netProbe?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
    unawaited(shareCapture.stop());
    unawaited(camera.dispose());
    _closeVoicePeers();
    _captureGeneration++;
    _localStream?.dispose();
    unawaited(_stopOwnTamra());
    super.dispose();
  }
}

/// نص نافذة «تم الغاء ايقافك» حسب الإيقاف اللي انلغى.
String unstopNoticeText(Set<String> scopes) {
  const lines = {
    'talk': 'يمكنك التحدث الان',
    'camera': 'يمكنك فتح الكامرا الان',
    'chat': 'يمكنك الكتابة في العام الان',
    'dm': 'يمكنك استخدام الخاص الان',
  };
  final list = scopes.isEmpty ? lines.keys.toSet() : scopes;
  return [
    'تم الغاء ايقافك',
    for (final entry in lines.entries)
      if (list.contains(entry.key)) entry.value,
  ].join('\n');
}

class _Peer {
  final String id;
  RTCRtpSender? sender;
  RTCDataChannel? share;
  Uint8List? previousShareFrame;
  final shareCongestionWatch = Stopwatch();
  RTCVideoRenderer? output;
  MediaStream? outputStream;
  _Peer({required this.id, required this.pc, required this.sid});

  final RTCPeerConnection pc;
  final String sid;
  Timer? timeout;
  bool offered = false;
  final early = <Map<String,dynamic>>[];
  final Set<MediaStreamTrack> remoteAudioTracks = <MediaStreamTrack>{};
  final List<RTCIceCandidate> pending = [];


}

extension _FirstOrNull<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
