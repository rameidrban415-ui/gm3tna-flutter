/// واجهة الكامرة — المعاينة الصغيرة، نافذة الموافقة، وشاشة المشاهدة.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'avatar_icons.dart';
import 'camera_quirks.dart';
import 'camera.dart' show RoomCamera;
import 'main.dart' show memberNameColor, roohNavigatorKey;
import 'room_theme.dart';
import 'voice_client.dart';
import 'rooh_text.dart';
import 'i18n.dart';
import 'desktop_flag.dart';
import 'ref_popup_menu.dart' show showRefMenu, RefMenuEntry, RefMenuAlign, refGlobalRectOf;

class VideoView extends StatefulWidget {
  const VideoView({
    super.key,
    required this.stream,
    this.mirror = false,
    this.fit = RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
  });

  final MediaStream? stream;
  final bool mirror;
  final RTCVideoViewObjectFit fit;

  @override
  State<VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<VideoView> {
  final RTCVideoRenderer _r = RTCVideoRenderer();
  bool _ready = false;
  MediaStream? _boundStream;
  Future<void> _rendererWork = Future.value();

  Future<void> _queueBind() {
    return _rendererWork = _rendererWork.then((_) async {
      if (mounted) await _bindStream(widget.stream);
    }).catchError((Object _) {});
  }
  Future<void> _detachClosedStream(MediaStream stream) {
    return _rendererWork = _rendererWork.then((_) async {
      if (_ready && identical(_boundStream, stream)) await _bindStream(null);
    }).catchError((Object _) {});
  }

  String _boundTrackSignature = '';

  @override
  void initState() {
    super.initState();
    RoomCamera.rendererDetachers.add(_detachClosedStream);
    _init();
  }

  Future<void> _init() async {
    try {
      // إعداد WebRTC (هواتف الكامرة السودة) لازم قبل أول عارض فيديو.
      await CameraQuirks.init();
      await _r.initialize();
      if (!mounted) { await _r.dispose(); return; }
      _ready = true;
      await _queueBind();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  String _trackSignature(MediaStream? stream) => stream == null
      ? ''
      : stream.getVideoTracks().map((track) => track.id).join('|');

  Future<void> _bindStream(MediaStream? stream) async {
    if (!_ready) return;
    if (stream != null && RoomCamera.retiredStreams[stream] == true) stream = null;
    final signature = _trackSignature(stream);
    if (identical(_boundStream, stream) && _boundTrackSignature == signature) {
      return;
    }
    // ═══ الشاشة السودة على ويندوز ═══
    // بدون trackId تدز flutter_webrtc المعرّف «0»، وعارض ويندوز يدوّر على
    // مسار فيديو معرّفه 0 فما يلگاه ويبقى أسود. ندز معرّف مسار الكامرة
    // الحقيقي (أول مسار فيديو بالبث).
    final videoTracks = stream?.getVideoTracks() ?? const <MediaStreamTrack>[];
    final trackId = videoTracks.isEmpty ? null : videoTracks.first.id;
    try {
      await _r.setSrcObject(stream: stream, trackId: trackId);
    } catch (_) {
      try {
        await _r.setSrcObject(stream: stream);
      } catch (_) {
        return;
      }
    }
    _boundStream = stream;
    _boundTrackSignature = signature;
  }

  @override
  void didUpdateWidget(VideoView old) {
    super.didUpdateWidget(old);
    if (_ready) unawaited(_queueBind());
  }

  @override
  void dispose() {
    _rendererWork = _rendererWork.then((_) async {
      if (_ready) await _disposeRenderer();
      _ready = false;
      _boundStream = null;
      RoomCamera.rendererDetachers.remove(_detachClosedStream);
    });
    super.dispose();
  }

  Future<void> _disposeRenderer() async {
    try {
      await _r.setSrcObject(stream: null);
    } catch (_) {}
    try {
      await _r.dispose();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || widget.stream == null) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: Colors.white54,
          ),
        ),
      );
    }
    return RTCVideoView(_r, mirror: widget.mirror, objectFit: widget.fit);
  }
}

/// النافذة الصغيرة لكامرتنا.
class MyCameraSheet extends StatefulWidget {
  const MyCameraSheet({super.key, required this.client});

  final VoiceClient client;

  @override
  State<MyCameraSheet> createState() => _MyCameraSheetState();
}

class _MyCameraSheetState extends State<MyCameraSheet> {
  bool _starting = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.client,
      builder: (context, _) {
        final cam = widget.client.camera;
        final local = cam.localStream;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      cam.isOn
                          ? Icons.videocam_rounded
                          : Icons.videocam_off_rounded,
                      size: 20,
                      color: cam.isOn ? const Color(0xFF3B82F6) : Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'الكامرة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    cam.isOn
                        ? 'كامرتك فاتحة. محد يشوفك إلا إذا وافقت على طلبه.'
                        : 'دوس «ابدأ الكامرة» حتى يگدرون الأعضاء يطلبون مشاهدتك.',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                const SizedBox(height: 12),
                if (cam.isOn)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 170,
                      width: double.infinity,
                      child: ColoredBox(
                        color: Colors.black,
                        child: VideoView(
                          stream: local,
                          mirror: cam.isFrontCamera,
                        ),
                      ),
                    ),
                  ),
                if (cam.lastError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      cam.lastError!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (!cam.isOn)
                  FilledButton.icon(
                    onPressed: _starting
                        ? null
                        : () async {
                            setState(() => _starting = true);
                            await cam.start();
                            if (mounted) setState(() => _starting = false);
                          },
                    icon: _starting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.videocam_rounded, size: 18),
                    label: Text(_starting ? 'نفتح…' : 'ابدأ الكامرة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF3B82F6),
                      minimumSize: const Size.fromHeight(46),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('خلص'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await cam.stop();
                            if (context.mounted) {
                              Navigator.of(context).maybePop();
                            }
                          },
                          icon: const Icon(
                            Icons.videocam_off_rounded,
                            size: 18,
                          ),
                          label: const Text('سكّر'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFEF4444),
                            minimumSize: const Size.fromHeight(46),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// شاشة عرض كامرة شخص — تفتح داخل الغرفة.
class WatchCameraScreen extends StatelessWidget {
  const WatchCameraScreen({
    super.key,
    required this.client,
    required this.deviceId,
    required this.name,
  });

  final VoiceClient client;
  final String deviceId;
  final String name;

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) unawaited(client.camera.stopWatching(deviceId));
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('كامرة $name'),
          actions: [
            IconButton(
              tooltip: 'سكّر',
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
        body: AnimatedBuilder(
          animation: client,
          builder: (context, _) {
            final stream = client.camera.remoteStreams[deviceId];
            if (stream == null) {
              final closed = client.camera.remoteClosed[deviceId];
              if (closed != null) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white70,
                        size: 34,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        closed,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      client.camera.lastError ?? 'ننتظر الموافقة…',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }
            return Center(
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: VideoView(
                  stream: stream,
                  fit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// يرسل طلب الإذن أولاً ثم يفتح شاشة الانتظار أو البث للمشاهد.
Future<void> requestAndOpenCameraWatch({
  required BuildContext context,
  required VoiceClient client,
  required String deviceId,
  required String name,
}) async {
  final target = deviceId.trim();
  if (target.isEmpty) return;
  // مثل المرجع: الكاميرا تنفتح بنافذة عائمة فوق العام، مو بشاشة كاملة.
  client.camera.requestWatch(target);
}

/// نوافذ الكاميرات العائمة داخل الغرفة: شريط عنوان بلون الغرفة بيه الاسم وزر
/// الإغلاق، الفيديو تحته، وزر ≡ يفتح «تبليغ / تكبير الحجم». تنسحب بالإصبع.
class FloatingCameraWindows extends StatefulWidget {
  const FloatingCameraWindows({super.key, required this.client});
  final VoiceClient client;

  @override
  State<FloatingCameraWindows> createState() => _FloatingCameraWindowsState();
}

class _FloatingCameraWindowsState extends State<FloatingCameraWindows> {
  final Map<String, Offset> _positions = <String, Offset>{};
  final Set<String> _enlarged = <String>{};

  /// الحاسبة (الصور 32 و33): حجم النافذة 1x / 2x / 3x.
  final Map<String, int> _desktopScale = <String, int>{};

  static const double _smallWidth = 143;
  static const double _largeWidth = 216;
  static const double _titleHeight = 26;

  /// الحاسبة: شريط العنوان + شريط 1x 2x 3x والعلم.
  static const double _desktopBars = 24 + 30;

  Size _windowSize(String device) {
    if (roohDesktop) {
      final width = 210.0 + 120.0 * ((_desktopScale[device] ?? 1) - 1);
      return Size(width + 2, width * 1.31 + _desktopBars + 2);
    }
    final width = _enlarged.contains(device) ? _largeWidth : _smallWidth;
    return Size(width + 2, width * 1.31 + _titleHeight + 2);
  }

  Offset _clamp(Offset value, Size window, Size area) => Offset(
    value.dx
        .clamp(0.0, (area.width - window.width).clamp(0.0, area.width))
        .toDouble(),
    value.dy
        .clamp(0.0, (area.height - window.height).clamp(0.0, area.height))
        .toDouble(),
  );

  Future<void> _openMenu(String device, Offset globalPosition) async {
    /* الطبقة فوك الـNavigator: ناخذ الـOverlay مال الـNavigator نفسه
     * (`currentState.overlay`). قبل جان `Overlay.of(سياق الـNavigator)`
     * يدوّر على Overlay فوكه وما يلكه ← «No Overlay widget found». */
    final overlayState =
        roohNavigatorKey.currentState?.overlay ?? Overlay.maybeOf(context);
    if (overlayState == null) return;
    final menuContext = overlayState.context;
    final overlay = menuContext.findRenderObject() as RenderBox;
    final point = overlay.globalToLocal(globalPosition);
    final big = _enlarged.contains(device);
    const menuWidth = 124.0;
    final left = (point.dx - menuWidth * 0.55)
        .clamp(
          0.0,
          (overlay.size.width - menuWidth).clamp(0.0, overlay.size.width),
        )
        .toDouble();
    PopupMenuItem<String> item(String value, String label) =>
        PopupMenuItem<String>(
          value: value,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 16.5),
            ),
          ),
        );
    if (!menuContext.mounted) return;
    final action = await showMenu<String>(
      context: menuContext,
      color: const Color(0xFF333333),
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      menuPadding: EdgeInsets.zero,
      constraints: const BoxConstraints(
        minWidth: menuWidth,
        maxWidth: menuWidth,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      position: RelativeRect.fromLTRB(
        left,
        point.dy + 6,
        overlay.size.width - left - menuWidth,
        0,
      ),
      items: <PopupMenuEntry<String>>[
        item('report', 'تبليغ'),
        const PopupMenuDivider(height: 1, color: Color(0xFF5A5A5A)),
        item('size', big ? 'تصغير الحجم' : 'تكبير الحجم'),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'size') {
      setState(() {
        if (!_enlarged.remove(device)) _enlarged.add(device);
      });
    } else if (action == 'report') {
      widget.client.reportMember(device, 'تبليغ عن الكاميرا');
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('تم إرسال التبليغ')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.client,
      builder: (context, _) {
        final cam = widget.client.camera;
        final devices = cam.watchWindowDevices;
        _positions.removeWhere((device, _) => !devices.contains(device));
        _enlarged.removeWhere((device) => !devices.contains(device));
        _desktopScale.removeWhere((device, _) => !devices.contains(device));
        if (devices.isEmpty) return const SizedBox.shrink();
        // paddingOf: ما تنبني النوافذ ويه حركة الكيبورد (الأسفل يتغيّر).
        final topInset = MediaQuery.paddingOf(context).top;
        return LayoutBuilder(
          builder: (context, constraints) {
            final area = Size(constraints.maxWidth, constraints.maxHeight);
            return Stack(
              children: [
                for (var i = 0; i < devices.length; i++)
                  () {
                    final device = devices[i];
                    final size = _windowSize(device);
                    // أول مرة: تحت شريط الغرفة شوية (مثل المرجع)، وبعدها
                    // وين ما سحبتها تبقى — فوك أي صفحة.
                    final position = _clamp(
                      _positions[device] ??
                          Offset(
                            (area.width - size.width) / 2 + i * 14,
                            topInset + 150.0 + i * 26,
                          ),
                      size,
                      area,
                    );
                    return Positioned(
                      left: position.dx,
                      top: position.dy,
                      width: size.width,
                      height: size.height,
                      child: GestureDetector(
                        onPanUpdate: (details) => setState(() {
                          _positions[device] = _clamp(
                            position + details.delta,
                            size,
                            area,
                          );
                        }),
                        // الطبقة فوك الـNavigator ما بيها Material — نحطه
                        // للنافذة نفسها بس (حتى اللمس برّاها يعبر للصفحة).
                        child: Material(
                          type: MaterialType.transparency,
                          child: _CameraWindow(
                            client: widget.client,
                            deviceId: device,
                            titleHeight: _titleHeight,
                            onMenu: (global) =>
                                unawaited(_openMenu(device, global)),
                            desktopScale: _desktopScale[device] ?? 1,
                            onDesktopScale: (scale) =>
                                setState(() => _desktopScale[device] = scale),
                            onDesktopReport: () {
                              widget.client.reportMember(
                                device,
                                'تبليغ عن الكاميرا',
                              );
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                const SnackBar(
                                  content: Text('تم إرسال التبليغ'),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  }(),
              ],
            );
          },
        );
      },
    );
  }
}

class _CameraWindow extends StatelessWidget {
  const _CameraWindow({
    required this.client,
    required this.deviceId,
    required this.titleHeight,
    required this.onMenu,
    this.desktopScale = 1,
    this.onDesktopScale,
    this.onDesktopReport,
  });

  final VoiceClient client;
  final String deviceId;
  final double titleHeight;
  final ValueChanged<Offset> onMenu;
  final int desktopScale;
  final ValueChanged<int>? onDesktopScale;
  final VoidCallback? onDesktopReport;

  /* ═══ نافذة الكاميرا بالحاسبة (الصور 32 و33) ═══
   * شريط رمادي فاتح بالاسم وX رمادي، وتحته دوائر 1x (أزرق) 2x (ذهبي)
   * 3x (بنفسجي) والعلم الأحمر (تبليغ) يمين، وبعدها الفيديو — أو أيقونة
   * الكاميرا و«جاري الطلب ...» وشريط تحميل قبل ما توصل. */
  Widget _desktopWindow(BuildContext context) {
    final cam = client.camera;
    final stream = cam.remoteStreams[deviceId];
    final closed = cam.remoteClosed[deviceId];
    // ⚠️ بلا Tooltip هنا: نوافذ الكاميرا فوك الـNavigator وما بيها Overlay،
    // والـTooltip بدون Overlay يطلع خطأ بالنافذة (جانت تطلع «مشكلة» لمن
    // تشاهد أحد).
    Widget scaleButton(int scale, Color color) => GestureDetector(
        onTap: () => onDesktopScale?.call(scale),
        child: Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(right: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: desktopScale == scale ? Colors.black54 : Colors.white,
              width: desktopScale == scale ? 2 : 1,
            ),
          ),
          child: Text(
            '${scale}x',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
    );
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        border: Border.all(color: const Color(0xFFB5B5B5), width: 1),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6)],
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      client.memberName(deviceId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                      style: const TextStyle(
                        color: Color(0xFF222222),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => unawaited(cam.stopWatching(deviceId)),
                    child: const SizedBox(
                      width: 26,
                      height: 24,
                      child: Icon(Icons.close, size: 17, color: Color(0xFF8A8A8A)),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 30,
              child: Row(
                children: [
                  const SizedBox(width: 5),
                  scaleButton(1, const Color(0xFF2DA6D8)),
                  scaleButton(2, const Color(0xFFC9A227)),
                  scaleButton(3, const Color(0xFF7B3FB0)),
                  const Spacer(),
                  GestureDetector(
                    onTap: onDesktopReport,
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: const BoxDecoration(
                        color: Color(0xFFD9272E),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.flag, size: 15, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(3, 0, 3, 3),
                color: stream == null ? Colors.white : Colors.black,
                child: stream != null
                    ? VideoView(stream: stream)
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (closed == null)
                            const Icon(
                              Icons.videocam,
                              size: 64,
                              color: Color(0xFF2E9CC4),
                            ),
                          const SizedBox(height: 10),
                          Text(
                            closed ?? 'جاري الطلب ...',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: closed == null
                                  ? const Color(0xFF222222)
                                  : const Color(0xFFC0392B),
                            ),
                          ),
                          if (closed == null)
                            const Padding(
                              padding: EdgeInsets.fromLTRB(26, 8, 26, 0),
                              child: LinearProgressIndicator(
                                minHeight: 6,
                                color: Color(0xFFB5B5B5),
                                backgroundColor: Color(0xFFE5E5E5),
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
  }

  @override
  Widget build(BuildContext context) {
    if (roohDesktop) return _desktopWindow(context);
    final cam = client.camera;
    final stream = cam.remoteStreams[deviceId];
    final closed = cam.remoteClosed[deviceId];
    final barColor = activeRoomTheme.barColor;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFBDBDBD), width: 1),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: titleHeight,
            margin: const EdgeInsets.fromLTRB(1, 1, 1, 0),
            padding: const EdgeInsets.only(left: 6),
            color: barColor,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      client.memberName(deviceId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF111111),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => unawaited(cam.stopWatching(deviceId)),
                    child: const SizedBox(
                      width: 30,
                      height: 26,
                      child: Icon(
                        Icons.close,
                        size: 19,
                        color: Color(0xFF9A9A9A),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (stream == null)
            // مثل المرجع: قبل الموافقة نقاط تدور على أبيض وتحتها «جاري
            // الطلب ...»؛ وإذا انفصل (طردك/سكّرها) «تم الفصل.» بالأحمر.
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(1),
                color: Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: closed == null
                          ? Center(child: _DotsSpinner(color: barColor))
                          : const SizedBox.shrink(),
                    ),
                    Container(
                      height: 30,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF0F0F0),
                        border: Border.symmetric(
                          horizontal: BorderSide(
                            color: Color(0xFFD2D2D2),
                            width: 1,
                          ),
                        ),
                      ),
                      child: Text(
                        closed ?? 'جاري الطلب ...',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          color: closed == null
                              ? const Color(0xFF222222)
                              : const Color(0xFFC0392B),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(height: closed == null ? 6 : 22),
                  ],
                ),
              ),
            )
          else
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(1),
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VideoView(stream: stream),
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) => onMenu(details.globalPosition),
                      child: const SizedBox(
                        width: 30,
                        height: 28,
                        child: Icon(
                          Icons.menu,
                          size: 22,
                          color: Color(0xFFE0E0E0),
                          shadows: [
                            Shadow(color: Colors.black87, blurRadius: 3),
                          ],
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
  }
}

/// مربّع صغير داخل الغرفة يعرض كامرة شخص — يدوس عليه يفتح العرض الكامل.
class CameraTile extends StatelessWidget {
  const CameraTile({
    super.key,
    required this.client,
    required this.deviceId,
    required this.name,
  });

  final VoiceClient client;
  final String deviceId;
  final String name;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: client,
      builder: (context, _) {
        final stream = client.camera.remoteStreams[deviceId];
        final closed = client.camera.remoteClosed[deviceId];
        return GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => WatchCameraScreen(
                client: client,
                deviceId: deviceId,
                name: name,
              ),
            ),
          ),
          child: Container(
            width: 100,
            height: 132,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24),
            ),
            clipBehavior: Clip.antiAlias,
            child: stream != null
                ? VideoView(stream: stream)
                : closed != null
                ? _ClosedCameraNotice(message: closed)
                : const Center(
                    child: Icon(
                      Icons.videocam_off_rounded,
                      color: Colors.white38,
                      size: 22,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

/// شريط الكامرة مثل المرجع: كامرتي يسار ويمها عمود رمادي بيه «تبديل
/// الكامرة»، وعلى اليمين لوحة بيضة بيها المشاهدين (الاسم و ✕) وطلبات
/// المشاهدة: الاسم ثم «قبول» (أخضر) «رفض» (أحمر) «تجاهل» بنفس الترتيب.
class CameraStrip extends StatefulWidget {
  const CameraStrip({super.key, required this.client});

  final VoiceClient client;

  @override
  State<CameraStrip> createState() => _CameraStripState();
}

class _CameraStripState extends State<CameraStrip> {
  final List<String> _viewerOrder = [];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.client,
      builder: (context, _) {
        final cam = widget.client.camera;
        final viewers = cam.viewers.toList();
        for (final device in viewers) {
          if (!_viewerOrder.contains(device)) _viewerOrder.add(device);
        }
        _viewerOrder.removeWhere((device) => !viewers.contains(device));
        final entries = buildCameraStripEntries(
          remoteDevices: const <String>[],
          localViewers: _viewerOrder,
          pendingDevices: cam.pendingRequests.map(
            (request) => request.deviceId,
          ),
        );

        if (!cam.isOn && viewers.isEmpty && cam.pendingRequests.isEmpty) {
          return const SizedBox.shrink();
        }

        // الطلبات أول (تحتاج رد)، وبعدها المشاهدين.
        final ordered = <CameraStripEntry>[
          ...entries.where((e) => e.isPendingRequest),
          ...entries.where((e) => !e.isPendingRequest),
        ];
        if (roohDesktop) return _desktopWindow(context, ordered);

        return RepaintBoundary(
          child: Container(
            height: 132,
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: Color(0xFFE9E9E9),
              border: Border(
                bottom: BorderSide(color: Color(0xFFBDBDBD), width: 1),
              ),
            ),
            // كامرتي دائماً يسار واللوحة يمين — مثل المرجع.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MyCameraTile(client: widget.client),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Directionality(
                      textDirection: roohUiDirection,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: const Color(0xFFCFCFCF)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ordered.isEmpty
                            ? const Center(
                                child: Text(
                                  'ماكو مشاهدين حالياً',
                                  style: TextStyle(
                                    color: Color(0xFF8A8A8A),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: EdgeInsets.zero,
                                itemCount: ordered.length,
                                separatorBuilder: (_, _) => const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: Color(0xFFEDEDED),
                                ),
                                itemBuilder: (context, index) {
                                  final entry = ordered[index];
                                  final device = entry.deviceId;
                                  if (entry.isPendingRequest) {
                                    var name = '';
                                    for (final r in cam.pendingRequests) {
                                      if (r.deviceId == device) {
                                        name = r.name.trim();
                                        break;
                                      }
                                    }
                                    if (name.isEmpty) {
                                      name = widget.client.memberName(device);
                                    }
                                    return _CameraRequestRow(
                                      client: widget.client,
                                      deviceId: device,
                                      name: name,
                                      onAccept: () => cam.approve(device),
                                      onReject: () => cam.deny(device),
                                      onIgnore: () => cam.dismiss(device),
                                    );
                                  }
                                  return _CameraViewerRow(
                                    client: widget.client,
                                    deviceId: device,
                                    name: cam.viewerName(
                                      device,
                                      fallback: widget.client.memberName(device),
                                    ),
                                    watching: cam.isActiveViewer(device),
                                    onRemove: () => cam.kickViewer(device),
                                  );
                                },
                              ),
                      ),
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

  /* ═══ نافذة كامرتي بالحاسبة (Capture27 و28) ═══
   * إطار بلون الغرفة: فوك «الكاميرا» وقائمة طلبات المشاهدة (اسألني / قبول
   * الجميع / رفض الجميع) وزر الاغلاق، وتحته المعاينة السودة يسار وقائمة
   * المشاهدين والطلبات البيضة يمين. */
  Widget _desktopWindow(BuildContext context, List<CameraStripEntry> ordered) {
    final cam = widget.client.camera;
    final frame = activeRoomTheme.interfaceColor;
    final frameText = activeRoomTheme.actionTextColor;
    const modes = <(String, String)>[
      ('ask', 'اسألني'),
      ('accept', 'قبول الجميع'),
      ('reject', 'رفض الجميع'),
    ];
    var modeLabel = 'اسألني';
    for (final (value, label) in modes) {
      if (value == cam.requestMode) modeLabel = label;
    }
    return Container(
      width: 440,
      height: 196,
      decoration: BoxDecoration(
        color: frame,
        border: Border.all(color: Color.lerp(frame, Colors.black, 0.35)!),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)],
      ),
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 26,
              child: Row(
                children: [
                  Icon(Icons.videocam, size: 17, color: frameText),
                  const SizedBox(width: 5),
                  Text(
                    'الكاميرا',
                    style: TextStyle(fontSize: 12.5, color: frameText),
                  ),
                  const Spacer(),
                  Builder(
                    builder: (buttonContext) => InkWell(
                      onTap: () async {
                        final picked = await showRefMenu<String>(
                          buttonContext,
                          anchorRect: refGlobalRectOf(buttonContext),
                          align: RefMenuAlign.end,
                          entries: [
                            for (final (value, label) in modes)
                              RefMenuEntry<String>(
                                value,
                                label,
                                icon: Icon(
                                  value == cam.requestMode
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  size: 16,
                                  color: const Color(0xFF333333),
                                ),
                              ),
                          ],
                        );
                        if (picked == null || !mounted) return;
                        cam.requestMode = picked;
                        // الطلبات اللي تنتظر تتطبق عليها هم.
                        for (final r in cam.pendingRequests.toList()) {
                          if (picked == 'accept') cam.approve(r.deviceId);
                          if (picked == 'reject') cam.deny(r.deviceId);
                        }
                        setState(() {});
                      },
                      child: Container(
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: const Color(0xFF9A9A9A)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              modeLabel,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF111111),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down, size: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'اغلاق الكاميرا',
                    child: InkWell(
                      onTap: () => unawaited(cam.stop()),
                      child: Container(
                        width: 20,
                        height: 18,
                        alignment: Alignment.center,
                        color: const Color(0xFFC1272D),
                        child: const Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 200, child: _MyCameraTile(client: widget.client)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Directionality(
                      textDirection: roohUiDirection,
                      child: Container(
                        color: Colors.white,
                        child: ordered.isEmpty
                            ? const Center(
                                child: Text(
                                  'ماكو مشاهدين حالياً',
                                  style: TextStyle(
                                    color: Color(0xFF8A8A8A),
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: ordered.length,
                                itemBuilder: (context, index) {
                                  final entry = ordered[index];
                                  final device = entry.deviceId;
                                  if (entry.isPendingRequest) {
                                    var name = '';
                                    for (final r in cam.pendingRequests) {
                                      if (r.deviceId == device) {
                                        name = r.name.trim();
                                        break;
                                      }
                                    }
                                    if (name.isEmpty) {
                                      name = widget.client.memberName(device);
                                    }
                                    return _CameraRequestRow(
                                      client: widget.client,
                                      deviceId: device,
                                      name: name,
                                      onAccept: () => cam.approve(device),
                                      onReject: () => cam.deny(device),
                                      onIgnore: () => cam.dismiss(device),
                                    );
                                  }
                                  return _CameraViewerRow(
                                    client: widget.client,
                                    deviceId: device,
                                    name: cam.viewerName(
                                      device,
                                      fallback: widget.client.memberName(device),
                                    ),
                                    watching: cam.isActiveViewer(device),
                                    onRemove: () => cam.kickViewer(device),
                                  );
                                },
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
    );
  }
}

typedef CameraStripEntry = ({
  String deviceId,
  bool isRemoteCamera,
  bool isPendingRequest,
});

List<CameraStripEntry> buildCameraStripEntries({
  required Iterable<String> remoteDevices,
  required Iterable<String> localViewers,
  Iterable<String> pendingDevices = const [],
}) {
  final entries = <CameraStripEntry>[];
  final seenRemote = <String>{};
  final seenViewers = <String>{};
  final seenPending = <String>{};
  for (final device in remoteDevices) {
    if (device.isEmpty || !seenRemote.add(device)) continue;
    entries.add((
      deviceId: device,
      isRemoteCamera: true,
      isPendingRequest: false,
    ));
  }
  for (final device in localViewers) {
    if (device.isEmpty || !seenViewers.add(device)) continue;
    entries.add((
      deviceId: device,
      isRemoteCamera: false,
      isPendingRequest: false,
    ));
  }
  for (final device in pendingDevices) {
    if (device.isEmpty || !seenPending.add(device)) continue;
    entries.add((
      deviceId: device,
      isRemoteCamera: false,
      isPendingRequest: true,
    ));
  }
  return entries;
}

Member? _memberOf(VoiceClient client, String deviceId) {
  for (final m in client.members) {
    if (m.deviceId == deviceId) return m;
  }
  return null;
}

class _MyCameraTile extends StatelessWidget {
  const _MyCameraTile({required this.client});

  final VoiceClient client;

  @override
  Widget build(BuildContext context) {
    final camera = client.camera;
    return SizedBox(
      width: 150,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              color: const Color(0xFF111111),
              child: camera.isOn
                  ? VideoView(
                      stream: camera.localStream,
                      mirror: camera.isFrontCamera,
                    )
                  : InkWell(
                      onTap: () => camera.start(),
                      child: const Center(
                        child: Icon(
                          Icons.videocam_rounded,
                          color: Colors.white70,
                          size: 28,
                        ),
                      ),
                    ),
            ),
          ),
          // العمود الرمادي بيه زر تبديل الكامرة (أمامية/خلفية).
          Container(
            width: 30,
            color: const Color(0xFF8E8E8E),
            alignment: Alignment.center,
            child: Tooltip(
              message: 'تبديل الكامرة',
              child: InkWell(
                onTap: camera.isOn && !camera.switching
                    ? () => camera.switchCamera()
                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Opacity(
                    opacity: camera.isOn && !camera.switching ? 1 : 0.45,
                    child: Image.asset(
                      'assets/reference_icons/flipc.png',
                      width: 24,
                      height: 24,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                    ),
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

class _CameraPersonName extends StatelessWidget {
  const _CameraPersonName({
    required this.client,
    required this.deviceId,
    required this.name,
  });

  final VoiceClient client;
  final String deviceId;
  final String name;

  @override
  Widget build(BuildContext context) {
    final member = _memberOf(client, deviceId);
    return Row(
      children: [
        if (member != null) ...[
          SizedBox(
            width: 22,
            height: 22,
            child: avatarVisual(member.avatar, size: 22),
          ),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: member == null
                  ? const Color(0xFF222222)
                  : memberNameColor(member),
              fontSize: 13,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }
}

class _CameraViewerRow extends StatelessWidget {
  const _CameraViewerRow({
    required this.client,
    required this.deviceId,
    required this.name,
    required this.watching,
    required this.onRemove,
  });

  final VoiceClient client;
  final String deviceId;
  final String name;
  final bool watching;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 6, end: 2),
        child: Row(
          children: [
            Expanded(
              child: _CameraPersonName(
                client: client,
                deviceId: deviceId,
                name: name,
              ),
            ),
            if (!watching)
              const Padding(
                padding: EdgeInsetsDirectional.only(end: 4),
                child: Icon(
                  Icons.hourglass_top_rounded,
                  size: 13,
                  color: Color(0xFFB0B0B0),
                ),
              ),
            Tooltip(
              message: 'إيقاف مشاهدته',
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(4),
                child: const SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: Color(0xFF6B6B6B),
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

class _CameraRequestRow extends StatelessWidget {
  const _CameraRequestRow({
    required this.client,
    required this.deviceId,
    required this.name,
    required this.onAccept,
    required this.onReject,
    required this.onIgnore,
  });

  final VoiceClient client;
  final String deviceId;
  final String name;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    /* «من افتح الكامرة ما يظهر عدل أسماء اللي يريدون يشاهدون — رتبه
     * بالهاتف» (v6.59.65): بالهاتف اللوحة ضيقة (جنب كامرتي)، فالأزرار
     * الثلاثة جانت تاكل مكان الاسم ويطلع مقطوع. إذا الصف ضيق: الاسم
     * بسطر كامل فوك، والأزرار تحته. */
    return LayoutBuilder(
      builder: (context, box) {
        final buttons = <Widget>[
          _CameraActionButton(
            label: 'قبول',
            color: const Color(0xFF2E9E44),
            onTap: onAccept,
          ),
          const SizedBox(width: 3),
          _CameraActionButton(
            label: 'رفض',
            color: const Color(0xFFD93025),
            onTap: onReject,
          ),
          const SizedBox(width: 3),
          _CameraActionButton(
            label: 'تجاهل',
            color: const Color(0xFF8A8A8A),
            onTap: onIgnore,
          ),
        ];
        if (box.maxWidth.isFinite && box.maxWidth < 280) {
          return Container(
            color: const Color(0xFFFFFBEA),
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 22,
                  child: _CameraPersonName(
                    client: client,
                    deviceId: deviceId,
                    name: name,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: buttons,
                ),
              ],
            ),
          );
        }
        return _wide(buttons);
      },
    );
  }

  Widget _wide(List<Widget> buttons) {
    return Container(
      height: 34,
      color: const Color(0xFFFFFBEA),
      padding: const EdgeInsetsDirectional.only(start: 6, end: 3),
      child: Row(
        children: [
          Expanded(
            child: _CameraPersonName(
              client: client,
              deviceId: deviceId,
              name: name,
            ),
          ),
          ...buttons,
        ],
      ),
    );
  }
}

class _CameraActionButton extends StatelessWidget {
  const _CameraActionButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(3),
        child: Container(
          height: 25,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _ClosedCameraNotice extends StatelessWidget {
  const _ClosedCameraNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.videocam_off_rounded,
            color: Colors.white70,
            size: 22,
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

/// نقاط تدور (مثل «جاري الطلب» بالمرجع) — بلون شريط الغرفة.
class _DotsSpinner extends StatefulWidget {
  const _DotsSpinner({required this.color});
  final Color color;

  @override
  State<_DotsSpinner> createState() => _DotsSpinnerState();
}

class _DotsSpinnerState extends State<_DotsSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: AnimatedBuilder(
        animation: _spin,
        builder: (context, _) => CustomPaint(
          painter: _DotsPainter(progress: _spin.value, color: widget.color),
        ),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 10;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 4;
    final head = (progress * count).floor();
    for (var i = 0; i < count; i++) {
      // النقطة «الراس» أغمق وأكبر، والباقي يخف وراها.
      final age = (head - i) % count;
      final strength = 1 - age / count;
      final angle = -1.5708 + i * 6.28318 / count;
      final offset = center +
          Offset(radius * math.cos(angle), radius * math.sin(angle));
      canvas.drawCircle(
        offset,
        1.6 + 2.2 * strength,
        Paint()..color = color.withValues(alpha: 0.15 + 0.85 * strength),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
