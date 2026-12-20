import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;

/* «خلي أكدر أبعّد الصورة أو أقرّبها، وأسحبها يمين أو يسار حتى أضبطها» (v6.59.33):
 * - التكبير صار من «كل الصورة تبين» (تبعيد) لحد ٤ أضعاف (تقريب)، بالشريط أو
 *   بإصبعين أو بأزرار + و −.
 * - السحب بكل الاتجاهات. لمن الصورة أصغر من الإطار تتحرك جوّاه، ولمن أكبر
 *   تتحرك بدون ما يطلع فراغ.
 * - الفراغ اللي يبقى (لمن تبعّد) ينملي بنفس الصورة مضبّبة، مو أسود.
 * نفس الأداة لخلفية الاسم (5:1) ولصورة الملف (مربعة/دائرة). */
Future<Uint8List?> cropProfilePhoto(BuildContext context, Uint8List bytes, {bool banner = false}) async {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final image = img.bakeOrientation(decoded);
  final outW = banner ? 1000 : 720;
  final outH = banner ? 200 : 720;
  final iw = image.width.toDouble(), ih = image.height.toDouble();
  final cover = math.max(outW / iw, outH / ih);
  final fit = math.min(outW / iw, outH / ih);
  final minZoom = math.min(1.0, fit / cover);
  const maxZoom = 4.0;
  var zoom = 1.0;
  var offset = Offset.zero; // مركز الصورة عن مركز الإطار، ببكسل الناتج
  var startZoom = 1.0;

  Offset clampOffset(Offset o, double z) {
    final sw = iw * cover * z, sh = ih * cover * z;
    final lx = (sw - outW).abs() / 2, ly = (sh - outH).abs() / 2;
    return Offset(o.dx.clamp(-lx, lx).toDouble(), o.dy.clamp(-ly, ly).toDouble());
  }

  void setZoom(double z) {
    zoom = z.clamp(minZoom, maxZoom).toDouble();
    offset = clampOffset(offset, zoom);
  }

  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, change) {
      return AlertDialog(
        title: Text(banner ? 'ضبط خلفية الاسم' : 'ضبط صورة الملف'),
        content: SizedBox(width: 340, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            'اسحب الصورة لأي جهة، وقرّب أو بعّد بالشريط أو بإصبعين',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 8),
          AspectRatio(aspectRatio: outW / outH, child: LayoutBuilder(builder: (_, box) {
            final k = box.maxWidth / outW;
            final sw = iw * cover * zoom * k, sh = ih * cover * zoom * k;
            final left = (box.maxWidth - sw) / 2 + offset.dx * k;
            final top = (box.maxHeight - sh) / 2 + offset.dy * k;
            final viewport = GestureDetector(
              onScaleStart: (_) => startZoom = zoom,
              onScaleUpdate: (d) => change(() {
                if (d.pointerCount > 1) setZoom(startZoom * d.scale);
                offset = clampOffset(offset + d.focalPointDelta / k, zoom);
              }),
              child: Stack(clipBehavior: Clip.hardEdge, children: [
                Positioned.fill(child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
                )),
                Positioned(left: left, top: top, width: sw, height: sh,
                  child: Image.memory(bytes, fit: BoxFit.fill, gaplessPlayback: true)),
              ]),
            );
            return Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  change(() => setZoom(event.scrollDelta.dy < 0 ? zoom * 1.08 : zoom / 1.08));
                }
              },
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: Colors.black26)),
                child: banner ? ClipRect(child: viewport) : ClipOval(child: viewport),
              ),
            );
          })),
          const SizedBox(height: 6),
          Row(children: [
            IconButton(tooltip: 'بعّد', icon: const Icon(Icons.zoom_out),
              onPressed: () => change(() => setZoom(zoom / 1.15))),
            Expanded(child: Slider(value: zoom, min: minZoom, max: maxZoom,
              onChanged: (v) => change(() => setZoom(v)))),
            IconButton(tooltip: 'قرّب', icon: const Icon(Icons.zoom_in),
              onPressed: () => change(() => setZoom(zoom * 1.15))),
          ]),
          // «ابعده او اقربه او اخذه يمين او يسار» (v6.59.63): أزرار تحريك
          // واضحة للحاسبة (الماوس بلا إصبعين) — وعجلة الماوس تقرّب وتبعّد.
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(tooltip: 'يسار', icon: const Icon(Icons.arrow_back),
              onPressed: () => change(() => offset = clampOffset(offset + Offset(outW * 0.05, 0), zoom))),
            IconButton(tooltip: 'فوك', icon: const Icon(Icons.arrow_upward),
              onPressed: () => change(() => offset = clampOffset(offset + Offset(0, outH * 0.08), zoom))),
            IconButton(tooltip: 'جوة', icon: const Icon(Icons.arrow_downward),
              onPressed: () => change(() => offset = clampOffset(offset - Offset(0, outH * 0.08), zoom))),
            IconButton(tooltip: 'يمين', icon: const Icon(Icons.arrow_forward),
              onPressed: () => change(() => offset = clampOffset(offset - Offset(outW * 0.05, 0), zoom))),
          ]),
          Wrap(alignment: WrapAlignment.center, spacing: 6, children: [
            TextButton(onPressed: () => change(() { setZoom(minZoom); offset = Offset.zero; }),
              child: const Text('كل الصورة')),
            TextButton(onPressed: () => change(() { setZoom(1); offset = Offset.zero; }),
              child: const Text('ملء الإطار')),
            TextButton(onPressed: () => change(() => offset = Offset.zero),
              child: const Text('توسيط')),
          ]),
          if (banner) const Text('المقاس النهائي 1000 × 200', style: TextStyle(fontSize: 12)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اعتماد الصورة')),
        ],
      );
    }),
  );
  if (accepted != true) return null;
  
  final isGif = bytes.length >= 6 &&
      (String.fromCharCodes(bytes.sublist(0, 6)) == 'GIF87a' ||
       String.fromCharCodes(bytes.sublist(0, 6)) == 'GIF89a');
  return renderProfilePhotoCropBytes(
    image, outW, outH, cover * zoom, offset, forceGif: isGif,
  );
}


/// Crops each frame separately so GIF uploads stay animated after confirmation.
Uint8List renderProfilePhotoCropBytes(
  img.Image image,
  int outW,
  int outH,
  double scale,
  Offset offset, {
  bool forceGif = false,
}) {
  img.Image renderFrame(img.Image source) {
    final iw = source.width, ih = source.height;
    final sw = iw * scale, sh = ih * scale;
    final left = (outW - sw) / 2 + offset.dx;
    final top = (outH - sh) / 2 + offset.dy;
    final covers = left <= 0.5 && top <= 0.5 &&
        left + sw >= outW - 0.5 && top + sh >= outH - 0.5;
    img.Image canvas;
    if (covers) {
      canvas = img.Image(width: outW, height: outH);
    } else {
      final cw = math.min(iw.toDouble(), ih * outW / outH);
      final ch = cw * outH / outW;
      final crop = img.copyCrop(source,
        x: ((iw - cw) / 2).round(), y: ((ih - ch) / 2).round(),
        width: math.max(1, cw.round()), height: math.max(1, ch.round()));
      final small = img.copyResize(crop,
        width: math.max(1, outW ~/ 10), height: math.max(1, outH ~/ 10),
        interpolation: img.Interpolation.average);
      final blurred = img.gaussianBlur(small, radius: 3);
      canvas = img.copyResize(blurred, width: outW, height: outH,
        interpolation: img.Interpolation.linear);
    }
    final x0 = math.max(0.0, left), y0 = math.max(0.0, top);
    final x1 = math.min(outW.toDouble(), left + sw);
    final y1 = math.min(outH.toDouble(), top + sh);
    if (x1 - x0 >= 1 && y1 - y0 >= 1) {
      final sx = ((x0 - left) / scale).floor().clamp(0, iw - 1).toInt();
      final sy = ((y0 - top) / scale).floor().clamp(0, ih - 1).toInt();
      final sWidth = ((x1 - left) / scale).ceil().clamp(sx + 1, iw).toInt() - sx;
      final sHeight = ((y1 - top) / scale).ceil().clamp(sy + 1, ih).toInt() - sy;
      final part = img.copyCrop(source, x: sx, y: sy, width: sWidth, height: sHeight);
      final dw = (x1 - x0).round(), dh = (y1 - y0).round();
      final placed = img.copyResize(part,
        width: math.max(1, dw), height: math.max(1, dh),
        interpolation: scale < 1 ? img.Interpolation.average : img.Interpolation.linear);
      img.compositeImage(canvas, placed, dstX: x0.round(), dstY: y0.round());
    }
    return canvas;
  }

  if (image.hasAnimation || forceGif) {
    final encoder = img.GifEncoder(repeat: image.loopCount);
    for (final frame in image.frames) {
      encoder.addFrame(renderFrame(frame),
        duration: math.max(1, (frame.frameDuration / 10).round()));
    }
    final encoded = encoder.finish();
    if (encoded != null && encoded.isNotEmpty) return encoded;
  }
  return img.encodeJpg(renderFrame(image), quality: 88);
}
