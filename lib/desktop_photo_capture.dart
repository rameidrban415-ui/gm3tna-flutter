import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'desktop_flag.dart';
import 'desktop_window.dart'
    show DesktopMovableWindow, DesktopWindowFrame, DesktopWindowTitleBar;
import 'rooh_text.dart';

/* ═══ «رفع صورة / التقاط صورة» (v6.59.61) ═══
 * المستخدم: «رفع صورة والتقاط صورة … خليها بصف السمايل (زر ❝ ▾)».
 * رفع صورة: من الملفات (ImagePicker). التقاط صورة: بالهاتف كامرة النظام،
 * وبالحاسبة ImagePicker ما يفتح كامرة (ويندوز ما يدعمها) — فنفتح نافذة
 * صغيرة بيها الكامرة (نفس WebRTC مال كامرة الغرفة) و«التقاط». */

/// الصورة المختارة: البايتات ونوعها.
typedef PickedChatImage = ({Uint8List bytes, String mime});

/// صورة للعام أو الخاص من [source]. null = انلغت.
Future<PickedChatImage?> pickChatImage(
  BuildContext context, {
  required ImageSource source,
}) async {
  if (source == ImageSource.camera && roohDesktop) {
    final jpeg = await showDesktopPhotoCapture(context);
    if (jpeg == null) return null;
    return (bytes: jpeg, mime: 'image/jpeg');
  }
  final image = await ImagePicker().pickImage(
    source: source,
    imageQuality: 72,
    maxWidth: 1280,
    maxHeight: 1280,
  );
  if (image == null) return null;
  final bytes = await image.readAsBytes();
  final ext = image.name.toLowerCase().split('.').last;
  final mime = switch (ext) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };
  return (bytes: bytes, mime: mime);
}

/// نافذة «التقاط صورة» بالحاسبة. ترجع JPEG (أقل من 380KB) أو null.
Future<Uint8List?> showDesktopPhotoCapture(BuildContext context) {
  return showGeneralDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x22000000),
    barrierLabel: 'التقاط صورة',
    pageBuilder: (_, _, _) => const _DesktopPhotoCapture(),
  );
}

class _DesktopPhotoCapture extends StatefulWidget {
  const _DesktopPhotoCapture();

  @override
  State<_DesktopPhotoCapture> createState() => _DesktopPhotoCaptureState();
}

class _DesktopPhotoCaptureState extends State<_DesktopPhotoCapture> {
  final RTCVideoRenderer _renderer = RTCVideoRenderer();
  final GlobalKey _preview = GlobalKey();
  MediaStream? _stream;
  bool _rendererReady = false;
  bool _ready = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await _renderer.initialize();
      _rendererReady = true;
      final stream = await navigator.mediaDevices.getUserMedia(
        <String, dynamic>{
          'audio': false,
          'video': <String, dynamic>{
            'width': 640,
            'height': 480,
            'frameRate': 24,
          },
        },
      );
      if (!mounted) {
        await _stop(stream);
        return;
      }
      _stream = stream;
      _renderer.srcObject = stream;
      setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'ما نكدر نفتح الكامرة — يمكن مشغولة ببرنامج ثاني',
        );
      }
    }
  }

  static Future<void> _stop(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      try {
        await track.stop();
      } catch (_) {
        // الكامرة مسكّرة من قبل.
      }
    }
    try {
      await stream.dispose();
    } catch (_) {
      // انمسحت من قبل.
    }
  }

  @override
  void dispose() {
    final stream = _stream;
    _stream = null;
    if (_rendererReady) _renderer.srcObject = null;
    unawaited(_renderer.dispose());
    if (stream != null) unawaited(_stop(stream));
    super.dispose();
  }

  Future<void> _capture() async {
    if (_busy || !_ready) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    ui.Image? image;
    var mirrored = false;
    // 1) إطار من الكامرة نفسها (بدقتها الكاملة).
    final tracks = _stream?.getVideoTracks() ?? const <MediaStreamTrack>[];
    if (tracks.isNotEmpty) {
      try {
        final frame = await tracks.first.captureFrame().timeout(
          const Duration(milliseconds: 2500),
        );
        final codec = await ui.instantiateImageCodec(frame.asUint8List());
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      } catch (_) {
        image = null;
      }
    }
    // 2) إذا الجهاز ما يدعمها: لقطة من المعاينة (المعاينة مثل المراية،
    // فنرجّعها لوضعها الصحيح).
    if (image == null) {
      final boundary = _preview.currentContext?.findRenderObject();
      if (boundary is RenderRepaintBoundary) {
        try {
          image = await boundary.toImage(pixelRatio: 2);
          mirrored = true;
        } catch (_) {
          image = null;
        }
      }
    }
    if (image == null) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'تعذر التقاط الصورة';
        });
      }
      return;
    }
    final jpeg = await _encode(image, mirrored: mirrored);
    image.dispose();
    if (!mounted) return;
    if (jpeg == null) {
      setState(() {
        _busy = false;
        _error = 'تعذر التقاط الصورة';
      });
      return;
    }
    Navigator.of(context).pop(jpeg);
  }

  /// JPEG بعرض 640 أو أقل، ويصغر لحد ما يصير أقل من 380KB (حد السيرفر 400).
  static Future<Uint8List?> _encode(
    ui.Image source, {
    required bool mirrored,
  }) async {
    var width = math.min(640, source.width);
    for (var attempt = 0; attempt < 6 && width >= 80; attempt++) {
      final height = math.max(1, (source.height * width / source.width).round());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      if (mirrored) {
        canvas.translate(width.toDouble(), 0);
        canvas.scale(-1, 1);
      }
      canvas.drawImageRect(
        source,
        Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..filterQuality = FilterQuality.medium,
      );
      final picture = recorder.endRecording();
      final scaled = await picture.toImage(width, height);
      picture.dispose();
      final data = await scaled.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      scaled.dispose();
      if (data == null) return null;
      final bytes = img.encodeJpg(
        img.Image.fromBytes(
          width: width,
          height: height,
          bytes: data.buffer,
          numChannels: 4,
        ),
        quality: 85,
      );
      if (bytes.length <= 380 * 1024) return bytes;
      width = (width * 0.8).round();
    }
    return null;
  }

  Widget _button(String label, VoidCallback? onTap, {bool primary = false}) =>
      MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 86,
            height: 26,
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
                color: onTap == null
                    ? const Color(0xFF9A9A9A)
                    : const Color(0xFF111111),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const previewSize = Size(352, 264);
    return Center(
      child: DesktopMovableWindow(
        child: Material(
          type: MaterialType.transparency,
          child: DesktopWindowFrame(
            width: previewSize.width + 20,
            height: previewSize.height + 30 + 52,
            child: Column(
              children: [
                DesktopWindowTitleBar(
                  title: 'التقاط صورة',
                  onClose: _busy ? () {} : () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: ColoredBox(
                    color: const Color(0xFFF4F4F4),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),
                        Container(
                          width: previewSize.width,
                          height: previewSize.height,
                          color: Colors.black,
                          alignment: Alignment.center,
                          child: _ready
                              ? RepaintBoundary(
                                  key: _preview,
                                  child: RTCVideoView(
                                    _renderer,
                                    mirror: true,
                                    objectFit: RTCVideoViewObjectFit
                                        .RTCVideoViewObjectFitCover,
                                  ),
                                )
                              : _error != null
                              ? Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                    ),
                                  ),
                                )
                              : const SizedBox(
                                  width: 26,
                                  height: 26,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Row(
                                children: [
                                  if (_ready && _error != null)
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFFC62828),
                                        ),
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                  _button(
                                    'الغاء',
                                    _busy
                                        ? null
                                        : () => Navigator.of(context).pop(),
                                  ),
                                  const SizedBox(width: 8),
                                  _button(
                                    _busy ? '...' : 'التقاط',
                                    _ready && !_busy
                                        ? () => unawaited(_capture())
                                        : null,
                                    primary: true,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
