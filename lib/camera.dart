/// وحدة الكامرة — WebRTC داخل الغرفة الصوتية.
///
/// **القاعدة الأساسية اللي طلبها المستخدم:**
/// > «من يفتح كامرة الشخص ميكدرون يطبون علية إلا يوافق»
///
/// يعني فتح الكامرة **ما يعني** إن الناس يشوفونك. كل مشاهد لازم يطلب،
/// وصاحب الكامرة يشوف نافذة موافق/إلغاء. ولا موافقة = ولا فيديو.
///
/// **والسيرفر ما يلمس الفيديو.** هو بس يوصّل الإشارات (`offer` /
/// `answer` / `ice`)، والفيديو يمشي مباشر بين الجهازين. هذا يخلّي
/// الحمل على السيرفر صفر تقريباً، والصوت يبقى على مسار PCM الحالي.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import 'camera_quirks.dart';

/// حالة كامرة هذا الجهاز.
enum CameraState {
  /// مسكّرة — لا إرسال ولا استقبال.
  off,

  /// فاتحة ومحضّرة، بس ما سمحنا لحد يشوف.
  ready,

  /// فاتحة وسمحنا لمشاهد واحد أو أكثر.
  live,
}

/// طلب مشاهدة واصل من عضو ثاني.
class CameraRequest {
  CameraRequest({
    required this.deviceId,
    required this.name,
    required this.roomId,
  });

  final String deviceId;
  final String name;
  final String roomId;
}

/// يدير كامرتنا المحلية والاتصالات مع المشاهدين.
///
/// كل مشاهد ياخذ `RTCPeerConnection` خاص بيه — لأن WebRTC اتصال ثنائي،
/// فلو ثلاثة يريدون يشوفونك، يصير عندك ثلاث اتصالات. وكل واحد يقفل
/// لحاله بلا ما يأثر على الباقي.
typedef CameraIceServersProvider = List<Map<String, dynamic>> Function();

class RoomCamera {
  RoomCamera({required this.onSend, this.iceServersProvider});

  /// دالة الإرسال للسيرفر — نمرّرها من `VoiceClient`.
  final void Function(String type, Map<String, dynamic> payload) onSend;
  final CameraIceServersProvider? iceServersProvider;

  // A stream may be displayed by both the floating tile and the full-screen view.
  static final rendererDetachers = <Future<void> Function(MediaStream)>{};
  static final retiredStreams = Expando<bool>('closed camera streams');

  static Future<void> _detachVideo(MediaStream stream) async {
    retiredStreams[stream] = true;
    await Future.wait(rendererDetachers.toList().map((detach) => detach(stream)));
  }

  Future<void> _releaseViewer(RTCPeerConnection? pc, MediaStream? stream) async {
    if (stream != null) {
      await _detachVideo(stream);
    }
    try { await pc?.close(); } catch (_) {}
    try { await stream?.dispose(); } catch (_) {}
  }

  CameraState _state = CameraState.off;
  CameraState get state => _state;
  Future<bool>? _startFuture;
  int _cameraGeneration = 0;

  /// خطأ واضح للمستخدم — بدل ما نطّلع شاشة سودة.
  String? lastError;

  MediaStream? _local;
  MediaStream? get localStream => _local;

  /// اتصالات المشاهدين: deviceId → الاتصال.
  final Map<String, RTCPeerConnection> _peers = {};

  /// الاتصالات اللي نحن بدور **المشاهد** فيها: deviceId → الاتصال.
  final Map<String, RTCPeerConnection> _watching = {};

  /// بثوث المشاهدين — اللي نعرضها.
  final Map<String, MediaStream> _remote = {};
  Map<String, MediaStream> get remoteStreams => Map.unmodifiable(_remote);

  /// حالة آخر كامرات أُغلقت أثناء مشاهدتنا لها، حتى تبقى الرسالة داخل
  /// إطار المشاهدة بدل اختفاء الإطار أو بقاء آخر صورة مجمّدة.
  final Map<String, String> _remoteClosed = {};
  Map<String, String> get remoteClosed => Map.unmodifiable(_remoteClosed);

  /// الأجهزة التي طلبنا مشاهدة كامرتها، حتى نلتقط الإغلاق الذي يحدث
  /// مباشرة بعد الموافقة وقبل وصول أول إطار فيديو.
  final Set<String> _watchRequests = {};

  List<String> get visibleRemoteDevices =>
      <String>{..._remote.keys, ..._remoteClosed.keys}.toList(growable: false);

  /// كل كاميرا إلها نافذة عائمة: اللي نشاهدها، اللي انغلقت، واللي طلبناها
  /// وبعدها تنتظر موافقة صاحبها.
  List<String> get watchWindowDevices => <String>{
    ..._remote.keys,
    ..._remoteClosed.keys,
    ..._watchRequests,
  }.toList(growable: false);

  bool isAwaitingWatchApproval(String deviceId) =>
      _watchRequests.contains(deviceId) &&
      !_remote.containsKey(deviceId) &&
      !_remoteClosed.containsKey(deviceId);

  /// طلبات مشاهدة واصلت وعالقة — نافذة موافق/إلغاء.
  final List<CameraRequest> _pending = [];
  List<CameraRequest> get pendingRequests => List.unmodifiable(_pending);

  /// مين سمحنا له يشوف.
  final Set<String> _allowed = {};
  final Set<String> _activeViewers = {};
  final Map<String, String> _viewerNames = {};
  final Map<String, List<RTCIceCandidate>> _pendingIce = {};
  final Set<String> _remoteDescriptionReady = {};

  static const List<Map<String, dynamic>> _fallbackIceServers = [
    {
      'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
    },
  ];

  @visibleForTesting
  static const List<Map<String, dynamic>> captureProfiles = [
    {
      'audio': false,
      'video': {
        'facingMode': 'user',
        'width': 640,
        'height': 480,
        'frameRate': 24,
      },
    },
    {
      'audio': false,
      'video': {
        'facingMode': 'user',
        'width': 320,
        'height': 240,
        'frameRate': 15,
      },
    },
    {'audio': false, 'video': true},
  ];

  /// هواتف الكامرة السودة (ريلمي/اوبو/MediaTek): أول شي 30 إطار (المعيار
  /// اللي تدعمه كل الكامرات)، وإذا طلعت سودة نجرب 720p وبعدين الصغيرة.
  @visibleForTesting
  static const List<Map<String, dynamic>> quirkyCaptureProfiles = [
    {
      'audio': false,
      'video': {
        'facingMode': 'user',
        'width': 640,
        'height': 480,
        'frameRate': 30,
      },
    },
    {
      'audio': false,
      'video': {
        'facingMode': 'user',
        'width': 1280,
        'height': 720,
        'frameRate': 30,
      },
    },
    {
      'audio': false,
      'video': {
        'facingMode': 'user',
        'width': 320,
        'height': 240,
        'frameRate': 15,
      },
    },
  ];

  /* ═══ كامرة سودة ═══
   * بعض الكامرات (اغلب ريلمي) تفتح بلا أي خطأ بس كل إطاراتها سودة أو ما
   * يوصل ولا إطار. بعد الفتح نصوّر إطار صغير ونقيس أفتح نقطة بيه: إذا
   * كله أسود تماماً (أفتح نقطة ≤ 14 من 255) نجرب الإعداد الجاي. الغرفة
   * المظلمة بيها ضجيج فوق هذا الحد، فما تنحسب سودة. */
  static const int _blackLevel = 14;

  @visibleForTesting
  static bool looksBlack(Uint8List rgba) {
    if (rgba.length < 4) return false;
    for (var i = 0; i + 2 < rgba.length; i += 4) {
      if (rgba[i] > _blackLevel ||
          rgba[i + 1] > _blackLevel ||
          rgba[i + 2] > _blackLevel) {
        return false;
      }
    }
    return true;
  }

  static Future<Uint8List?> _smallRgba(Uint8List encoded) async {
    try {
      final codec = await ui.instantiateImageCodec(encoded, targetWidth: 32);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// true = الكامرة تطلع سودة (أو ما يوصل منها ولا إطار).
  Future<bool> _captureLooksBlack(MediaStream stream) async {
    final tracks = stream.getVideoTracks();
    if (tracks.isEmpty) return false;
    // لحظة حتى الكامرة تضبط الإضاءة بأول فتحها.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    for (var attempt = 0; attempt < 2; attempt++) {
      ByteBuffer frame;
      try {
        frame = await tracks.first.captureFrame().timeout(
          const Duration(milliseconds: 2500),
        );
      } on TimeoutException {
        // ما وصل إطار: نعيد مرة؛ مرتين = كامرة ما تطلّع شي (سودة).
        continue;
      } catch (_) {
        // الجهاز ما يدعم تصوير الإطار — ما نحكم عليه.
        return false;
      }
      final rgba = await _smallRgba(frame.asUint8List());
      if (rgba == null || !looksBlack(rgba)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    // كل اللي وصل أسود، أو ما وصل ولا إطار.
    return true;
  }

  @visibleForTesting
  static bool shouldCreateFallbackRemoteStream({
    required int streamCount,
    required String trackKind,
  }) => streamCount == 0 && trackKind.toLowerCase() == 'video';

  List<Map<String, dynamic>> get _resolvedIceServers {
    try {
      final configured = iceServersProvider?.call();
      if (configured != null && configured.isNotEmpty) return configured;
    } catch (_) {}
    return _fallbackIceServers;
  }

  Map<String, dynamic> get _peerConfiguration => {
    'iceServers': _resolvedIceServers,
    'sdpSemantics': 'unified-plan',
    'iceTransportPolicy': 'all',
    'bundlePolicy': 'max-bundle',
    'rtcpMuxPolicy': 'require',
    'iceCandidatePoolSize': 2,
  };

  @visibleForTesting
  List<Map<String, dynamic>> get debugIceServers =>
      List.unmodifiable(_resolvedIceServers);

  /// عدد محاولات إعادة الاتصال لكل كامرة نشاهدها.
  final Map<String, int> _watchRetries = {};

  /// ═══════════ الكامرة ما تفتح بعد الموافقة ═══════════
  ///
  /// قبل: إذا فشل الاتصال كنّا نستدعي `restartIce()` بس — وهذا ما يسوي
  /// شي بدون تفاوض جديد، فيضل المربع أسود للأبد. هسه المشاهد يبني
  /// اتصال جديد ويرسل `offer` جديد (لحد 3 مرات)، وصاحب الكامرة يبني
  /// اتصال نظيف لكل `offer`.
  void _observePeerConnection(
    RTCPeerConnection pc, {
    String deviceId = '',
    bool viewerSide = false,
  }) {
    if (viewerSide) {
      // Some ICE stacks remain in checking without reporting a failure.
      unawaited(Future<void>.delayed(const Duration(seconds: 18), () async {
        if (identical(_watching[deviceId], pc) &&
            pc.connectionState != RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          await _retryWatch(deviceId, pc);
        }
      }));
    }
    pc.onConnectionState = (state) {
      if (!identical(viewerSide ? _watching[deviceId] : _peers[deviceId], pc)) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        if (viewerSide && deviceId.isNotEmpty) {
          unawaited(_retryWatch(deviceId, pc));
        } else {
          lastError = 'تعذّر اتصال الكامرة؛ تأكد من الانترنيت';
        }
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        if (viewerSide && deviceId.isNotEmpty) _watchRetries.remove(deviceId);
        if (lastError?.startsWith('تعذّر') == true) lastError = null;
        if (deviceId.isNotEmpty) {
          unawaited(
            viewerSide
                ? _watchIncomingVideo(deviceId, pc)
                : _reportOutgoingVideo(deviceId, pc),
          );
        }
      }
      notify();
    };
  }

  /* ═══ «كامرتهم سودة من يفتحون بس من يشاهدوني طبيعي» (v6.58.90) ═══
   *
   * المشاهد (أي هاتف) هو اللي يعرف إذا الصورة وصلت. بعد ما ينربط الاتصال:
   *  • إذا ما انفك ولا إطار (ترميز العتاد عند المرسل ما يطلّع شي، أو يطلّع
   *    شي ما ينفك) — أو
   *  • الإطارات توصل بس كلها سودة —
   * يسكّر الاتصال ويطلب من جديد بترميز ثاني (H264 ثم VP9)، لأن المرسل يرمّز
   * بأول ترميز بالعرض. ثلاث محاولات، وبعدين رسالة واضحة بدل سودة صامتة.
   * كل نتيجة تنكتب بتشخيص لوحة الدعم (الترميز واسم المرمّز وعدد الإطارات). */
  final Map<String, int> _watchLevel = {};
  final Map<String, RTCPeerConnection> _videoChecks = {};
  final Map<String, RTCPeerConnection> _sendReports = {};

  @visibleForTesting
  static ({int frames, int bytes, String implementation, String codec})?
  videoStatsFrom(List<StatsReport> reports, {required bool inbound}) {
    final rtpType = inbound ? 'inbound-rtp' : 'outbound-rtp';
    num? number(Object? value) =>
        value is num ? value : num.tryParse('${value ?? ''}');
    for (final report in reports) {
      if (report.type != rtpType) continue;
      final values = report.values;
      final kind = '${values['kind'] ?? values['mediaType'] ?? ''}';
      if (kind.toLowerCase() != 'video') continue;
      final framesKey = inbound ? 'framesDecoded' : 'framesEncoded';
      // منصة ما تعطي عدد الإطارات = ما نعرف — ما نحكم (ولا نعيد الاتصال).
      if (!values.containsKey(framesKey)) return null;
      final frames = number(values[framesKey]);
      final bytes = number(inbound ? values['bytesReceived'] : values['bytesSent']);
      final implementation =
          '${(inbound ? values['decoderImplementation'] : values['encoderImplementation']) ?? ''}';
      var codec = '';
      final codecId = '${values['codecId'] ?? ''}';
      if (codecId.isNotEmpty) {
        for (final other in reports) {
          if (other.id == codecId) {
            codec = '${other.values['mimeType'] ?? ''}'.replaceFirst(
              RegExp(r'^video/', caseSensitive: false),
              '',
            );
            break;
          }
        }
      }
      return (
        frames: frames?.toInt() ?? 0,
        bytes: bytes?.toInt() ?? 0,
        implementation: implementation,
        codec: codec,
      );
    }
    return null;
  }

  Future<({int frames, int bytes, String implementation, String codec})?>
  _videoStats(RTCPeerConnection pc, {required bool inbound}) async {
    try {
      final reports = await pc.getStats().timeout(const Duration(seconds: 3));
      return videoStatsFrom(reports, inbound: inbound);
    } catch (_) {
      return null;
    }
  }

  /// الإطارات اللي توصلنا من [deviceId] كلها سودة؟ (إذا الجهاز ما يدعم
  /// تصوير إطار المشاهدة نرجّع false — ما نحكم بلا دليل.)
  Future<bool> _remoteLooksBlack(String deviceId) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final tracks =
          _remote[deviceId]?.getVideoTracks() ?? const <MediaStreamTrack>[];
      if (tracks.isEmpty) return false;
      try {
        final frame = await tracks.first.captureFrame().timeout(
          const Duration(milliseconds: 2500),
        );
        final rgba = await _smallRgba(frame.asUint8List());
        if (rgba == null || !looksBlack(rgba)) return false;
      } catch (_) {
        return false;
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    }
    return true;
  }

  Future<void> _watchIncomingVideo(
    String deviceId,
    RTCPeerConnection pc,
  ) async {
    if (identical(_videoChecks[deviceId], pc)) return;
    _videoChecks[deviceId] = pc;
    bool current() => identical(_watching[deviceId], pc);
    await Future<void>.delayed(const Duration(seconds: 5));
    if (!current()) return;
    var stats = await _videoStats(pc, inbound: true);
    if (stats != null && stats.frames == 0) {
      // بعض الهواتف تبطي بأول إطار — مهلة ثانية قبل الحكم.
      await Future<void>.delayed(const Duration(seconds: 4));
      if (!current()) return;
      stats = await _videoStats(pc, inbound: true);
    }
    if (stats == null || !current()) return;
    final level = _watchLevel[deviceId] ?? 0;
    var problem = '';
    if (stats.frames == 0) {
      problem = stats.bytes == 0 ? 'nodata' : 'undecodable';
    } else if (await _remoteLooksBlack(deviceId)) {
      problem = 'black';
    }
    onSend('diag', {
      'text':
          'camera-view: from=$deviceId level=$level codec=${stats.codec} '
          'dec=${stats.implementation} frames=${stats.frames} '
          'bytes=${stats.bytes}${problem.isEmpty ? '' : ' problem=$problem'}',
    });
    if (problem.isEmpty || !current()) return;
    final next = level + 1;
    if (next >= CameraQuirks.watchCodecLadder.length) {
      lastError = problem == 'black'
          ? 'صورة كامرته توصل سودة — يمكن العدسة مغطّاة أو الضوه طافي'
          : 'كامرة هذا الجهاز ما توصل صورتها — خلّيه يسكّرها ويفتحها';
      await _endFailedWatch(deviceId, lastError!);
      return;
    }
    _watchLevel[deviceId] = next;
    _watching.remove(deviceId);
    _remoteDescriptionReady.remove('watch:$deviceId');
    _pendingIce.remove('watch:$deviceId');
    try {
      await pc.close();
    } catch (_) {}
    if (!_watchRequests.contains(deviceId) || _watching.containsKey(deviceId)) {
      return;
    }
    await onApproved(deviceId);
  }

  /// صاحب الكامرة: يكتب بتشخيص لوحة الدعم شنو المرمّز اللي اشتغل لكل مشاهد
  /// (برمجي/عتاد) وكم إطار طلع — حتى نعرف شنو صار بالهاتف من بعيد.
  Future<void> _reportOutgoingVideo(
    String deviceId,
    RTCPeerConnection pc,
  ) async {
    if (identical(_sendReports[deviceId], pc)) return;
    _sendReports[deviceId] = pc;
    await Future<void>.delayed(const Duration(seconds: 5));
    if (!identical(_peers[deviceId], pc)) return;
    final stats = await _videoStats(pc, inbound: false);
    if (stats == null) return;
    onSend('diag', {
      'text':
          'camera-send: to=$deviceId codec=${stats.codec} '
          'enc=${stats.implementation} frames=${stats.frames} '
          'sw=${CameraQuirks.softwareVideo} ${CameraQuirks.chipLabel}',
    });
  }

  Future<void> _retryWatch(String deviceId, RTCPeerConnection failed) async {
    if (!identical(_watching[deviceId], failed)) return;
    final tries = (_watchRetries[deviceId] ?? 0) + 1;
    _watchRetries[deviceId] = tries;
    _watching.remove(deviceId);
    _remoteDescriptionReady.remove('watch:$deviceId');
    _pendingIce.remove('watch:$deviceId');
    try {
      await failed.close();
    } catch (_) {}
    if (!_watchRequests.contains(deviceId)) return;
    if (tries > 3) {
      await _endFailedWatch(deviceId, 'تعذّر ربط الكامرة عبر الشبكة. سكّر نافذة المشاهدة وجرّب مرة ثانية.');

      return;
    }
    await Future<void>.delayed(Duration(milliseconds: 600 * tries));
    if (!_watchRequests.contains(deviceId) || _watching.containsKey(deviceId)) {
      return;
    }
    await onApproved(deviceId);
  }

  Future<void> _endFailedWatch(String deviceId, String message) async {
    final ended = stopWatching(deviceId);
    _remoteClosed[deviceId] = message;
    notify();
    await ended;
  }

  bool get isOn => _state != CameraState.off;
  bool get isLive => _state == CameraState.live;

  Future<bool> _requestCameraPermission() async {
    if (kIsWeb) return true;
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android &&
        platform != TargetPlatform.iOS &&
        platform != TargetPlatform.macOS) {
      return true;
    }
    try {
      var status = await Permission.camera.status;
      if (status.isGranted) return true;
      status = await Permission.camera.request();
      if (status.isGranted) return true;
      lastError = status.isPermanentlyDenied || status.isRestricted
          ? 'إذن الكامرة مرفوض نهائياً؛ فعّله من إعدادات التطبيق.'
          : 'إذن الكامرة مطلوب حتى تشتغل الكامرة.';
      return false;
    } catch (_) {
      // اترك getUserMedia يتعامل مع طلب النظام إذا تعذّر plugin الأذونات.
      return true;
    }
  }

  /// يفتح الكامرة الأمامية ويبدي الإرسال.
  ///
  /// **ما نبثّ لحد.** الكامرة تشتغل محلياً بس، والناس لازم تطلب —
  /// وهذا اللي طلبه المستخدم بالحرف.
  Future<bool> start() async {
    if (_state != CameraState.off) {
      if (_local?.getVideoTracks().isNotEmpty == true) return true;
      await stop();
    }
    final inFlight = _startFuture;
    if (inFlight != null) return inFlight;
    final generation = ++_cameraGeneration;
    final future = _startImpl(generation);
    _startFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_startFuture, future)) _startFuture = null;
    }
  }

  Future<bool> _startImpl(int generation) async {
    try {
      if (!await _requestCameraPermission()) {
        if (generation != _cameraGeneration) return false;
        _state = CameraState.off;
        notify();
        return false;
      }
      if (generation != _cameraGeneration) return false;
      // هواتف الكامرة السودة: إعداد WebRTC لازم يخلص قبل أول استعمال.
      await CameraQuirks.init();
      if (generation != _cameraGeneration) return false;
      Object? failure;
      final quirky = CameraQuirks.softwareVideo;
      final profiles = <Map<String, dynamic>>[
        ...(quirky ? quirkyCaptureProfiles : captureProfiles),
      ];
      var blackSeen = false;
      var acceptedBlack = false;
      var devicesAdded = false;
      var openedFront = true;
      final backIndexes = <int>{};
      for (var index = 0; index < profiles.length; index++) {
        final profile = profiles[index];
        Future<MediaStream>? pendingCapture;
        try {
          pendingCapture = navigator.mediaDevices.getUserMedia(profile);
          final stream = await pendingCapture.timeout(
            const Duration(seconds: 20),
          );
          if (generation != _cameraGeneration) {
            await _disposeStream(stream);
            return false;
          }
          if (stream.getVideoTracks().isEmpty) {
            await _disposeStream(stream);
            throw StateError('No video track was created');
          }
          // هواتف الكامرة السودة: نتأكد الإطار مو أسود قبل ما نعتمدها.
          final black = quirky && await _captureLooksBlack(stream);
          if (generation != _cameraGeneration) {
            await _disposeStream(stream);
            return false;
          }
          if (black) {
            blackSeen = true;
            if (!devicesAdded && index == profiles.length - 1) {
              // كل الإعدادات سودة على العدسة الافتراضية: نجرب باقي
              // الكامرات بالرقم (بعض الهواتف أول «أمامية» عدها مو الصحيحة).
              devicesAdded = true;
              final fallbacks = await _cameraDeviceFallbacks();
              for (final fallback in fallbacks) {
                if (!fallback.front) backIndexes.add(profiles.length);
                profiles.add(fallback.profile);
              }
              // إذا كلها سودة نرجع للأمامية الافتراضية (مو الخلفية).
              if (fallbacks.isNotEmpty) profiles.add(profiles.first);
            }
            final last = index == profiles.length - 1;
            if (!last) {
              await _disposeStream(stream);
              failure = StateError('black camera frames');
              continue;
            }
          }
          acceptedBlack = black;
          final video = profile['video'];
          openedFront = !backIndexes.contains(index);
          onSend('diag', {
            'text':
                'camera: ${CameraQuirks.chipLabel} sw=$quirky '
                'profile=${video is Map ? '${video['deviceId'] ?? 'default'} ${video['width']}x${video['height']}@${video['frameRate']}' : 'default'} '
                'black=$blackSeen accepted_black=$black',
          });
          _local = stream;
          break;
        } catch (e) {
          if (e is TimeoutException && pendingCapture != null) {
            _disposeWhenReady(pendingCapture);
          }
          failure = e;
          if (generation != _cameraGeneration) return false;
        }
      }
      if (_local == null) throw failure ?? StateError('Camera unavailable');
      if (generation != _cameraGeneration) {
        final stale = _local;
        _local = null;
        if (stale != null) await _disposeStream(stale);
        return false;
      }
      _state = CameraState.ready;
      isFrontCamera = openedFront;
      lastError = null;
      onSend('camera.state', {'on': true});
      if (acceptedBlack) {
        // كل الإعدادات طلعت سودة (أو العدسة مغطّاة): نبلّغه بهدوء.
        lastError = 'الكامرة تطلع سودة على هذا الجهاز — جرّب تبديل العدسة';
      } else if (!openedFront) {
        lastError = 'الكامرة الأمامية تطلع سودة بهذا الجهاز — فتحنا الخلفية';
      }
      notify();
      return true;
    } catch (e) {
      if (generation != _cameraGeneration) return false;
      lastError = _humanError(e);
      _state = CameraState.off;
      notify();
      return false;
    }
  }

  /// إعداد فتح كامرة معيّنة بالرقم (flutter_webrtc يقرا `deviceId` أو
  /// `optional.sourceId`).
  @visibleForTesting
  static Map<String, dynamic> cameraDeviceProfile(String deviceId) => {
    'audio': false,
    'video': {
      'deviceId': deviceId,
      'optional': [
        {'sourceId': deviceId},
      ],
      'width': 640,
      'height': 480,
      'frameRate': 30,
    },
  };

  /// باقي كامرات الجهاز بعد ما طلعت الافتراضية سودة: الأمامية الثانية
  /// والثالثة (بعض الهواتف عدها أكثر من «أمامية» وأولها مو الصحيحة)، وآخر
  /// شي الخلفية — أحسن من صورة سودة.
  Future<List<({Map<String, dynamic> profile, bool front})>>
  _cameraDeviceFallbacks() async {
    List<MediaDeviceInfo> devices;
    try {
      devices = await navigator.mediaDevices.enumerateDevices().timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      return const [];
    }
    final front = <String>[];
    final back = <String>[];
    for (final device in devices) {
      if ((device.kind ?? '') != 'videoinput' || device.deviceId.isEmpty) {
        continue;
      }
      if (device.label.toLowerCase().contains('front')) {
        front.add(device.deviceId);
      } else {
        back.add(device.deviceId);
      }
    }
    return [
      // الأمامية الأولى هي نفسها اللي انفتحت بـfacingMode: user.
      for (final id in front.skip(1).take(2))
        (profile: cameraDeviceProfile(id), front: true),
      if (back.isNotEmpty) (profile: cameraDeviceProfile(back.first), front: false),
    ];
  }

  void _disposeWhenReady(Future<MediaStream> request) {
    unawaited(request.then(_disposeStream).catchError((Object _) {}));
  }

  Future<void> _disposeStream(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      try {
        await track.stop();
      } catch (_) {}
    }
    try {
      await stream.dispose();
    } catch (_) {}
  }

  /// تبديل العدسة الأمامية/الخلفية من دون إسقاط جلسات المشاهدة.
  /// العدسة الحالية (الأمامية مرآة مثل أي كامرة أمامية، الخلفية لا).
  bool isFrontCamera = true;
  bool _switching = false;
  bool get switching => _switching;

  /* ═══ تبديل أمامية/خلفية ═══
   * «من كاعد احول الكامرة بين الامام والخلف نفس تعليك بيها»:
   *  • قبل: كل ضغطة تبدي تبديل جديد حتى لو الأول بعده ما خلص، فالضغطات
   *    تتراكم والكامرة تعلّك. هسه وحدة وحدة — الضغط وقت التبديل ينهمل.
   *  • `Helper.switchCamera` يرجّع «صارت أمامية؟» مو «نجح؟»: قبل جان
   *    التبديل للخلفية يحسب فشل ويطلّع خطأ. هسه نجاح = بلا استثناء.
   *  • الصورة المحلية تنعكس بس للأمامية. */
  Future<bool> switchCamera() async {
    final tracks = _local?.getVideoTracks() ?? const <MediaStreamTrack>[];
    if (_state == CameraState.off || tracks.isEmpty || _switching) return false;
    _switching = true;
    notify();
    try {
      final front = await Helper.switchCamera(
        tracks.first,
      ).timeout(const Duration(seconds: 6));
      isFrontCamera = front;
      lastError = null;
      return true;
    } catch (e) {
      lastError = e is TimeoutException
          ? 'تبديل العدسة طوّل — جرّب مرة ثانية'
          : _humanError(e);
      return false;
    } finally {
      _switching = false;
      notify();
    }
  }

  /// يسكّر الكامرة ويقفل كل الاتصالات.
  Future<void> stop() => _stop(announce: true);

  Future<void> _stop({required bool announce}) async {
    _cameraGeneration += 1;
    _state = CameraState.off;
    _allowed.clear();
    _activeViewers.clear();
    _viewerNames.clear();
    _pending.clear();
    _watchTokens.clear();
    _watchRequests.clear();
    _remoteClosed.clear();
    _pendingIce.clear();
    _remoteDescriptionReady.clear();
    _watchLevel.clear();
    _videoChecks.clear();
    _sendReports.clear();

    final peers = {..._peers.values, ..._watching.values};
    final streams = _remote.values.toSet();
    final local = _local;
    _peers.clear();
    _watching.clear();
    _remote.clear();
    _local = null;
    if (announce) onSend('camera.state', {'on': false});
    notify();
    await Future.wait({...streams, ?local}.map(_detachVideo));
    for (final pc in peers) {
      try { await pc.close(); } catch (_) {}
    }
    for (final stream in streams) {
      try { await stream.dispose(); } catch (_) {}
    }
    if (local != null) await _disposeStream(local);
  }

  /// طلبات المشاهدة (الحاسبة، Capture28): 'ask' اسألني، 'accept' قبول
  /// الجميع، 'reject' رفض الجميع.
  String requestMode = 'ask';

  /// وصلنا طلب مشاهدة — نحطه بالقائمة حتى تظهر نافذة موافق/إلغاء.
  void onWatchRequest(String deviceId, String name, String roomId) {
    if (_state == CameraState.off) {
      // الكامرة مسكّرة أصلاً — نرفض بهدوء.
      onSend('camera.deny', {'targetDevice': deviceId});
      return;
    }
    if (name.trim().isNotEmpty) _viewerNames[deviceId] = name.trim();
    if (_allowed.contains(deviceId)) {
      // سمحنا له قبل — نكمل مباشرة.
      onSend('camera.approve', {'targetDevice': deviceId});
      return;
    }
    if (requestMode == 'accept') {
      approve(deviceId);
      return;
    }
    if (requestMode == 'reject') {
      deny(deviceId);
      return;
    }
    if (_pending.any((r) => r.deviceId == deviceId)) return;
    _pending.add(CameraRequest(deviceId: deviceId, name: name, roomId: roomId));
  }

  /// وافقنا — نبلّغ السيرفر وهو يوصّل الطلب للمشاهد.
  void approve(String deviceId) {
    _allowed.add(deviceId);
    _pending.removeWhere((r) => r.deviceId == deviceId);
    _state = CameraState.live;
    onSend('camera.approve', {'targetDevice': deviceId});
    notify();
  }

  /// رفضنا.
  void deny(String deviceId) {
    _pending.removeWhere((r) => r.deviceId == deviceId);
    _viewerNames.remove(deviceId);
    onSend('camera.deny', {
      'targetDevice': deviceId,
      'reason': 'denied',
      'message': 'صاحب الكامرة ما وافق',
    });
    notify();
  }

  /// «تجاهل» يزيل الطلب ويُنهي انتظار المشاهد برسالة واضحة.
  void dismiss(String deviceId) {
    _pending.removeWhere((r) => r.deviceId == deviceId);
    _viewerNames.remove(deviceId);
    onSend('camera.deny', {
      'targetDevice': deviceId,
      'reason': 'ignored',
      'message': 'تم تجاهل طلب مشاهدة الكامرة',
    });
    notify();
  }

  /// إبلاغ الواجهة بتغيير محلي (بلا رسالة سيرفر).
  void notify() => _onNotify?.call();

  void Function()? _onNotify;

  /// تربطها الواجهة حتى تنحدّث لما نغيّر شي محلي.
  set onNotify(void Function()? cb) => _onNotify = cb;

  /// يبدأ طلب مشاهدة ويزيل إشعار إغلاق سابق لنفس الكامرة.
  void requestWatch(String deviceId) {
    if (deviceId.isEmpty) return;
    // طلب جديد = نبدي من الترميز الافتراضي.
    _watchRetries.remove(deviceId);
    _watchLevel.remove(deviceId);
    _videoChecks.remove(deviceId);
    _pendingIce.remove('watch:$deviceId');
    _remoteDescriptionReady.remove('watch:$deviceId');
    _remoteClosed.remove(deviceId);
    _watchTokens[deviceId] = Object();
    _watchRequests.add(deviceId);
    onSend('camera.watch', {'targetDevice': deviceId});
    notify();
  }

  /// صاحب الكامرة رفض الطلب — لا نحتفظ بإطار انتظار قديم.
  Future<void> onRemoteDenied(
    String deviceId, {
    String reason = '',
    String message = '',
  }) async {
    if (deviceId.isNotEmpty) {
      _watchTokens.remove(deviceId);
      _watchRequests.remove(deviceId);
      _pendingIce.remove('watch:$deviceId');
      _remoteDescriptionReady.remove('watch:$deviceId');
      final pc = _watching.remove(deviceId);
      if (pc != null) {
        try {
          await pc.close();
        } catch (_) {}
      }
      final stream = _remote.remove(deviceId);
      if (stream != null) {
        try {
          await stream.dispose();
        } catch (_) {}
      }
      if (reason == 'kicked') {
        // مثل المرجع: صاحب الكامرة يطلّعك → «تم الفصل.» (مو «طردك»).
        _remoteClosed[deviceId] = 'تم الفصل.';
      } else {
        _remoteClosed.remove(deviceId);
      }
    }
    lastError = reason == 'kicked'
        ? null
        : (message.isEmpty ? 'صاحب الكامرة ما وافق' : message);
    notify();
  }

  /// صاحب الكامرة وافق — نبدي التبادل بإرسال `offer`.
  final _watchTokens = <String, Object>{};
  final _offers = <String, Future<void>>{};

  Future<void> onApproved(String deviceId) {
    final existing = _offers[deviceId];
    if (existing != null) return existing;
    final operation = _openViewer(deviceId);
    _offers[deviceId] = operation;
    return operation.whenComplete(() {
      if (identical(_offers[deviceId], operation)) _offers.remove(deviceId);
    });
  }

  Future<void> _openViewer(String deviceId) async {
    if (!_watchRequests.contains(deviceId)) return;
    final token = _watchTokens[deviceId];
    final existing = _watching[deviceId];
    if (existing != null) {
      final st = existing.connectionState;
      final healthy = st == RTCPeerConnectionState.RTCPeerConnectionStateConnected ||
          st == RTCPeerConnectionState.RTCPeerConnectionStateConnecting ||
          st == RTCPeerConnectionState.RTCPeerConnectionStateNew;
      if (healthy && _remote.containsKey(deviceId)) return;
      // اتصال قديم عالق من مشاهدة سابقة — نسكّره ونبدي من جديد.
      _watching.remove(deviceId);
      _remoteDescriptionReady.remove('watch:$deviceId');
      try {
        await existing.close();
      } catch (_) {}
    }
    try {
      await CameraQuirks.init();
      final config = _peerConfiguration;
      final hasTurn = _resolvedIceServers.any((server) {
        final urls = server['urls'];
        return (urls is List ? urls : [urls]).any(
          (url) => RegExp(r'^turns?:', caseSensitive: false).hasMatch('$url'),
        );
      });
      if ((_watchRetries[deviceId] ?? 0) == 1 && hasTurn) {
        config['iceTransportPolicy'] = 'relay';
      }
      final pc = await createPeerConnection(config);
      if (!_watchRequests.contains(deviceId) || !identical(token, _watchTokens[deviceId])) {
        await pc.close();
        return;
      }
      _watching[deviceId] = pc;
      _observePeerConnection(pc, deviceId: deviceId, viewerSide: true);

      pc.onIceCandidate = (c) {
        if (!identical(_watching[deviceId], pc) || c.candidate == null) return;
        onSend('camera.signal', {
          'targetDevice': deviceId,
          'data': {'kind': 'ice', 'forPublisher': true, 'candidate': c.toMap()},
        });
      };
      pc.onTrack = (event) {
        if (identical(_watching[deviceId], pc)) unawaited(_attachRemoteTrack(deviceId, event, pc));
      };

      // المشاهد يستقبل بس — لا يرسل فيديو.
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );

      // محاولة ثانية/ثالثة بعد ما وصلت صورة سودة: نقدّم ترميز ثاني بالعرض
      // (المرسل يرمّز بأول ترميز بيه).
      final ladder = CameraQuirks.watchCodecLadder;
      final level = (_watchLevel[deviceId] ?? 0).clamp(0, ladder.length - 1);
      if (!identical(_watching[deviceId], pc)) return;
      final created = await pc.createOffer();
      final createdSdp = created.sdp;
      final offer = createdSdp == null || level == 0
          ? created
          : RTCSessionDescription(
              CameraQuirks.preferVideoCodec(createdSdp, ladder[level]),
              created.type,
            );
      if (!identical(_watching[deviceId], pc)) return;
      await pc.setLocalDescription(offer);
      if (!identical(_watching[deviceId], pc)) return;
      onSend('camera.signal', {
        'targetDevice': deviceId,
        'data': {
          'kind': 'offer',
          'sdp': offer.sdp,
          'type': offer.type,
          if (level > 0) 'level': level,
        },
      });
    } catch (e) {
      if (_watchRequests.contains(deviceId) && identical(token, _watchTokens[deviceId])) {
        await _endFailedWatch(deviceId, 'تعذّر بدء المشاهدة: $e');
      }
    }
  }

  /// وصلت إشارة من الطرف الثاني.
  Future<void> onSignal(String fromDevice, Map<String, dynamic> data) async {
    final kind = (data['kind'] ?? '').toString();
    try {
      if (kind == 'offer') {
        // نحن صاحب الكامرة — نردّ بـ`answer`.
        if (_state == CameraState.off) return;
        if (!_allowed.contains(fromDevice)) return; // ما سمحنا له — نتجاهل
        _activeViewers.add(fromDevice);
        notify();
        final level = (data['level'] as num?)?.toInt() ?? 0;
        if (level > 0) {
          // المشاهد ما وصلته صورة بالترميز السابق — يطلب ترميز ثاني.
          onSend('diag', {
            'text':
                'camera: viewer $fromDevice retry level=$level '
                'codec=${CameraQuirks.watchCodecLadder[level.clamp(0, CameraQuirks.watchCodecLadder.length - 1)]} '
                'sw=${CameraQuirks.softwareVideo} ${CameraQuirks.chipLabel}',
          });
        }
        // كل offer = اتصال نظيف. إعادة استعمال اتصال قديم (من مشاهدة
        // سابقة أو محاولة فاشلة) كانت تخلي الفيديو ما يوصل.
        final old = _peers.remove(fromDevice);
        _remoteDescriptionReady.remove('send:$fromDevice');
        if (old != null) {
          try {
            await old.close();
          } catch (_) {}
        }
        final pc = await _makePeerForViewer(fromDevice);
        await pc.setRemoteDescription(
          RTCSessionDescription(
            (data['sdp'] ?? '').toString(),
            (data['type'] ?? 'offer').toString(),
          ),
        );
        final local = _local;
        if (local == null || !identical(_peers[fromDevice], pc) || !_allowed.contains(fromDevice)) return;
        for (final track in local.getVideoTracks()) {
          await pc.addTrack(track, local);
        }
        _remoteDescriptionReady.add('send:$fromDevice');
        await _flushPendingIce('send:$fromDevice', pc);
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        onSend('camera.signal', {
          'targetDevice': fromDevice,
          'data': {'kind': 'answer', 'sdp': answer.sdp, 'type': answer.type},
        });
      } else if (kind == 'answer') {
        final pc = _watching[fromDevice];
        if (pc == null) return;
        await pc.setRemoteDescription(
          RTCSessionDescription(
            (data['sdp'] ?? '').toString(),
            (data['type'] ?? 'answer').toString(),
          ),
        );
        _remoteDescriptionReady.add('watch:$fromDevice');
        await _flushPendingIce('watch:$fromDevice', pc);
      } else if (kind == 'ice') {
        final c = data['candidate'];
        if (c is! Map) return;
        final cand = RTCIceCandidate(
          (c['candidate'] ?? '').toString(),
          (c['sdpMid'] ?? '').toString(),
          (c['sdpMLineIndex'] as num?)?.toInt() ?? 0,
        );
        final forPublisher = data['forPublisher'] as bool? ??
            (_peers.containsKey(fromDevice) || !_watchRequests.contains(fromDevice));
        if (forPublisher ? !_allowed.contains(fromDevice) : !_watchRequests.contains(fromDevice)) return;
        final key = forPublisher ? 'send:$fromDevice' : 'watch:$fromDevice';
        final pc = forPublisher ? _peers[fromDevice] : _watching[fromDevice];
        if (pc == null || !_remoteDescriptionReady.contains(key)) {
          if (_allowed.contains(fromDevice) ||
              _watchRequests.contains(fromDevice) ||
              _watching.containsKey(fromDevice)) {
            _pendingIce.putIfAbsent(key, () => []).add(cand);
          }
          return;
        }
        await pc.addCandidate(cand);
      }
    } catch (e) {
      lastError = 'خطأ بإشارة الكامرة: $e';
      notify();
    }
  }

  Future<void> _flushPendingIce(String connectionKey, RTCPeerConnection pc) async {
    final pending = _pendingIce.remove(connectionKey) ?? const <RTCIceCandidate>[];
    for (final candidate in pending) {
      try {
        await pc.addCandidate(candidate);
      } catch (_) {}
    }
  }

  /// يبني اتصال لمشاهد جديد عند صاحب الكامرة.
  Future<RTCPeerConnection> _makePeerForViewer(String deviceId) async {
    await CameraQuirks.init();
    final local = _local;
    if (local == null || local.getVideoTracks().isEmpty) {
      onSend('camera.deny', {'targetDevice':deviceId,'reason':'camera_unavailable',
        'message':'كامرة صاحب البث ما ترسل صورة حالياً'});
      await onViewerLeft(deviceId);
      throw StateError('تعذّر تشغيل مسار الفيديو');
    }
    final pc = await createPeerConnection(_peerConfiguration);
    _peers[deviceId] = pc;
    _observePeerConnection(pc, deviceId: deviceId);

    pc.onIceCandidate = (c) {
      if (!identical(_peers[deviceId], pc) || c.candidate == null) return;
      onSend('camera.signal', {
        'targetDevice': deviceId,
        'data': {'kind': 'ice', 'forPublisher': false, 'candidate': c.toMap()},
      });
    };

    if (!_allowed.contains(deviceId) || !identical(local,_local)) {
      await onViewerLeft(deviceId);
      throw StateError('انتهت جلسة الكامرة');
    }
    return pc;
  }

  Future<void> _attachRemoteTrack(String deviceId, RTCTrackEvent event, RTCPeerConnection pc) async {
    final trackKind = event.track.kind ?? '';
    if (trackKind.toLowerCase() != 'video') return;
    try {
      MediaStream stream;
      if (event.streams.isNotEmpty) {
        stream = event.streams.first;
      } else if (shouldCreateFallbackRemoteStream(
        streamCount: event.streams.length,
        trackKind: trackKind,
      )) {
        stream = await createLocalMediaStream('rooh-remote-$deviceId');
        if (!stream.getTracks().any((track) => track.id == event.track.id)) {
          await stream.addTrack(event.track);
        }
      } else {
        return;
      }
      if (!identical(_watching[deviceId], pc)) return;
      final previous = _remote[deviceId];
      _remote[deviceId] = stream;
      if (previous != null && previous.id != stream.id) {
        try { await previous.dispose(); } catch (_) {}
      }
      _remoteClosed.remove(deviceId);
      lastError = null;
      notify();
    } catch (e) {
      lastError = 'وصل مسار الكامرة لكن تعذّر عرضه: $e';
      notify();
    }
  }

  /// نوقف مشاهد معيّن — نسحب موافقته ونقفل اتصاله.
  ///
  /// مفيد لو سمحت لواحد بعدين غيّرت رأيك.
  Future<void> kickViewer(String deviceId) async {
    _allowed.remove(deviceId);
    _activeViewers.remove(deviceId);
    onSend('camera.deny', {
      'targetDevice': deviceId,
      'reason': 'kicked',
      'message': 'تم الفصل.',
    });
    await onViewerLeft(deviceId);
    notify();
  }

  /// المشاهد أنهى الجلسة؛ نغلق الاتصال ونطلب موافقة جديدة عند رجوعه.
  Future<void> onViewerLeft(String deviceId) async {
    _activeViewers.remove(deviceId);
    _allowed.remove(deviceId);
    _viewerNames.remove(deviceId);
    _pendingIce.remove('send:$deviceId');
    _remoteDescriptionReady.remove('send:$deviceId');
    final pc = _peers.remove(deviceId);
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }
    notify();
  }

  /// ينظف طرفي المشاهدة عند مغادرة العضو الغرفة أو انقطاعه.
  Future<void> onPeerLeft(String deviceId) async {
    await onViewerLeft(deviceId);
    final pc = _watching.remove(deviceId);
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }
    final stream = _remote.remove(deviceId);
    if (stream != null) {
      try {
        await stream.dispose();
      } catch (_) {}
    }
    _watchTokens.remove(deviceId);
    _watchRequests.remove(deviceId);
    _pendingIce.remove('watch:$deviceId');
    _remoteDescriptionReady.remove('watch:$deviceId');
    notify();
  }

  /// عدد المشاهدين المسموح لهم حالياً.
  ///
  /// ⚠️ **الأيقونة كانت تعرض الطلبات بس.**
  ///
  /// المستخدم: «ديكلي ماكو طلبات مشاهدة وديشاهدون؟» — يعني في ناس
  /// تشاهد، بس الأيقونة تگول صفر. لأننا كنّا نعدّ **الطلبات العالقة**
  /// بس، والطلب ينشال من القائمة لما نوافق.
  ///
  /// الحل: نعدّ **الطلبات + المشاهدين الموجودين**. فالمستخدم يشوف
  /// الصورة الكاملة: مين ينتظر ومين يشاهد.
  int get viewerCount => _activeViewers.length;
  int get totalWatchers =>
      viewers.length +
      _pending.where((request) => !viewers.contains(request.deviceId)).length;

  /// قائمة اللي وافقنا لهم أو بدأوا المشاهدة — للعرض داخل الغرفة.
  Set<String> get viewers => Set.unmodifiable({..._allowed, ..._activeViewers});

  bool isActiveViewer(String deviceId) => _activeViewers.contains(deviceId);

  String viewerName(String deviceId, {String fallback = 'عضو'}) {
    final cached = _viewerNames[deviceId]?.trim() ?? '';
    return cached.isNotEmpty ? cached : fallback;
  }

  /// وقفنا مشاهدة شخص.
  Future<void> stopWatching(String deviceId) async {
    _watchRetries.remove(deviceId);
    _watchLevel.remove(deviceId);
    _videoChecks.remove(deviceId);
    final pc = _watching.remove(deviceId);
    final stream = _remote.remove(deviceId);
    _remoteClosed.remove(deviceId);
    _watchTokens.remove(deviceId);
    _watchRequests.remove(deviceId);
    _pendingIce.remove('watch:$deviceId');
    _remoteDescriptionReady.remove('watch:$deviceId');
    onSend('camera.unwatch', {'targetDevice': deviceId});
    await _releaseViewer(pc, stream);
    notify();
  }

  /// ═══════════ صاحب الكامرة سكّرها ═══════════
  ///
  /// المستخدم: «خلي لمن اسد كامرة يظهر عندهم تم غلق الكامرة، او ينسد
  /// فروم كامرة يم شخص يشاهد».
  ///
  /// قبل: المشاهد يضل عنده الإطار الأخير **مجمد** ويفتكر الكامرة
  /// بعدها شغالة. هسه نسكّر الإطار ونعرض رسالة واضحة.
  void onRemoteClosed(String deviceId, String message) {
    if (deviceId.isEmpty) return;
    if (!_watchRequests.contains(deviceId) &&
        !_watching.containsKey(deviceId) &&
        !_remote.containsKey(deviceId)) {
      return;
    }
    final stream = _remote.remove(deviceId);
    final pc = _watching.remove(deviceId);
    _watchTokens.remove(deviceId);
    _watchRequests.remove(deviceId);
    _pendingIce.remove('watch:$deviceId');
    _remoteDescriptionReady.remove('watch:$deviceId');
    _pending.removeWhere((request) => request.deviceId == deviceId);
    _allowed.remove(deviceId);
    _remoteClosed[deviceId] = message;
    lastNotice = message;
    notify();
    final offer = _offers.remove(deviceId);
    unawaited(Future<void>(() async {
      try { await offer; } finally { await _releaseViewer(pc, stream); }
    }));
  }

  /// آخر رسالة «تم غلق الكامرة» — تختفي بعد عرضها.
  String lastNotice = '';

  Future<void> dispose() => _stop(announce: false);

  /// رسالة مفهومة بدل رسالة تقنية.
  String _humanError(Object e) {
    final t = e.toString();
    final lower = t.toLowerCase();
    if (lower.contains('notallowed') ||
        lower.contains('permission') ||
        lower.contains('denied')) {
      return 'ما أعطيت إذن الكامرة. روحي لإعدادات التطبيق وفعّلي الكامرة.';
    }
    if (lower.contains('notfound') ||
        lower.contains('devicesnotfound') ||
        lower.contains('no camera')) {
      return 'ما لقيت كامرة بهذا الجهاز.';
    }
    if (lower.contains('notreadable') ||
        lower.contains('trackstarterror') ||
        lower.contains('already in use')) {
      return 'الكامرة مستعملة من تطبيق ثاني. سكّريه وحاول مرة ثانية.';
    }
    return 'تعذّر فتح الكامرة: $e';
  }

  /// للتشخيص على الويب.
  @visibleForTesting
  Map<String, Object> get debugInfo => {
    'state': _state.name,
    'peers': _peers.length,
    'watching': _watching.length,
    'allowed': _allowed.length,
    'pending': _pending.length,
  };
}
