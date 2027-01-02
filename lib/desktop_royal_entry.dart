import 'dart:math' as math;

import 'package:flutter/widgets.dart';

const _gold = Color(0xFFFFD36A);
const _lightGold = Color(0xFFFFF4C4);
const _darkGold = Color(0xFF754006);

/// Windows-only royal arrival artwork. No network assets or audio, and no
/// pointer capture: the room and its moderation controls stay interactive.
class DesktopRoyalEntry extends StatefulWidget {
  const DesktopRoyalEntry({super.key, required this.name});
  final String name;

  @override
  State<DesktopRoyalEntry> createState() => _DesktopRoyalEntryState();
}

class _DesktopRoyalEntryState extends State<DesktopRoyalEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _motion.stop();
      _motion.value = 1;
    } else if (!_motion.isAnimating && _motion.value < 1) {
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  static const _titleStyle = TextStyle(
    fontSize: 34,
    color: _lightGold,
    fontWeight: FontWeight.w900,
    height: 1.1,
    shadows: [Shadow(color: Color(0xFFFFAD20), blurRadius: 16)],
  );

  Widget _plaque(Widget child, {required double width, required double height}) =>
      Container(
        width: width,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF593307), Color(0xFF1D1004), Color(0xFF0D0802), Color(0xFF624008)],
          ),
          border: Border.all(color: _gold, width: 2.5),
          boxShadow: const [
            BoxShadow(color: Color(0xBFFFAD20), blurRadius: 15, spreadRadius: 1),
            BoxShadow(color: Color(0x4CFFEC99), blurRadius: 30, spreadRadius: 3),
          ],
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    // Fixed artwork proportions scale down as the chat pane gets smaller.
    return IgnorePointer(
      child: RepaintBoundary(
        child: Semantics(
          label: 'دخول ملكي: ${widget.name}',
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 570,
              height: 318,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _RoyalHalo(_motion)),
                  ),
                  Positioned(
                    top: 12,
                    child: _plaque(
                      const Text('✦  دخول ملكي  ✦', textDirection: TextDirection.rtl,
                        textAlign: TextAlign.center, style: _titleStyle),
                      width: 532, height: 58,
                    ),
                  ),
                  const Positioned(
                    top: 83,
                    child: Text('دخول المستخدم', textDirection: TextDirection.rtl,
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900,
                        color: Color(0xFF4A2804),
                        shadows: [Shadow(color: _lightGold, blurRadius: 8),
                          Shadow(color: _lightGold, blurRadius: 4)])),
                  ),
                  Positioned(
                    top: 116,
                    child: _plaque(
                      Text(widget.name.trim(), maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontSize: 27, color: Color(0xFFFFFFFF),
                          fontWeight: FontWeight.w800,
                          shadows: [Shadow(color: Color(0xFF000000), blurRadius: 4)])),
                      width: 430, height: 47,
                    ),
                  ),
                  Positioned(
                    top: 172,
                    width: 365,
                    height: 140,
                    child: CustomPaint(painter: _CrownPainter(_motion)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoyalHalo extends CustomPainter {
  _RoyalHalo(this.phase) : super(repaint: phase);
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height * .54);
    final rect = Rect.fromCenter(center: centre, width: size.width, height: size.height);
    canvas.drawOval(rect, Paint()..shader = const RadialGradient(
      colors: [Color(0xEEFFF7DB), Color(0xBFFFF1AB), Color(0x55F8B73F), Color(0x00FFB21A)],
      stops: [0, .34, .68, 1],
    ).createShader(rect));
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8 + phase.value * .20;
      final r = size.width * .46;
      final tip = centre + Offset(math.cos(a) * r, math.sin(a) * r * .63);
      final p = Path()..moveTo(centre.dx, centre.dy)
        ..lineTo(tip.dx - 5 * math.sin(a), tip.dy + 5 * math.cos(a))
        ..lineTo(tip.dx + 5 * math.sin(a), tip.dy - 5 * math.cos(a))..close();
      canvas.drawPath(p, Paint()..shader = LinearGradient(
        colors: [const Color(0xBFFFF4C4), const Color(0x00FFDB77)],
      ).createShader(Rect.fromPoints(centre, tip).inflate(1)));
    }
    for (var i = 0; i < 24; i++) {
      final t = i * 2.39996;
      final radius = 68.0 + (i % 6) * 31;
      final spot = centre + Offset(math.cos(t) * radius, math.sin(t) * radius * .62);
      final glow = .42 + .36 * math.sin(phase.value * math.pi * 4 + i);
      _spark(canvas, spot, 2.5 + (i % 3) * 1.4, glow);
    }
  }

  @override
  bool shouldRepaint(covariant _RoyalHalo oldDelegate) => oldDelegate.phase != phase;
}

void _spark(Canvas canvas, Offset at, double radius, double alpha) {
  final paint = Paint()..color = _lightGold.withValues(alpha: alpha.clamp(0.0, 1.0).toDouble());
  final p = Path()..moveTo(at.dx, at.dy - radius)
    ..lineTo(at.dx + radius * .25, at.dy - radius * .25)
    ..lineTo(at.dx + radius, at.dy)
    ..lineTo(at.dx + radius * .25, at.dy + radius * .25)
    ..lineTo(at.dx, at.dy + radius)
    ..lineTo(at.dx - radius * .25, at.dy + radius * .25)
    ..lineTo(at.dx - radius, at.dy)
    ..lineTo(at.dx - radius * .25, at.dy - radius * .25)..close();
  canvas.drawPath(p, paint);
}

class _CrownPainter extends CustomPainter {
  _CrownPainter(this.phase) : super(repaint: phase);
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 140);
    final metal = Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [_darkGold, _gold, _lightGold, Color(0xFFAF6509), _gold, _darkGold],
      stops: [0, .18, .38, .55, .75, 1],
    ).createShader(const Rect.fromLTWH(50, 2, 260, 132));
    final edge = Paint()..color = _darkGold..style = PaintingStyle.stroke..strokeWidth = 1.6;
    // Laurel leaves on each side, individually shaped and shaded.
    for (final side in [-1, 1]) {
      canvas.save();
      canvas.translate(180, 0);
      canvas.scale(side.toDouble(), 1);
      final branch = Path()..moveTo(87, 119)..quadraticBezierTo(147, 100, 149, 25);
      canvas.drawPath(branch, Paint()..color = _gold..style = PaintingStyle.stroke..strokeWidth = 2.5);
      for (var i = 0; i < 6; i++) {
        final x = 96.0 + i * 9;
        final y = 114.0 - i * 15;
        for (final outward in [false, true]) {
          final leaf = Path()..moveTo(x, y)
            ..quadraticBezierTo(x + (outward ? 16 : -17), y - 3,
                x + (outward ? 19 : -15), y - 18)
            ..quadraticBezierTo(x + (outward ? 1 : -6), y - 19, x, y)..close();
          canvas.drawPath(leaf, metal);
          canvas.drawPath(leaf, edge);
        }
      }
      canvas.restore();
    }
    final velvet = Path()..moveTo(86, 110)
      ..cubicTo(45, 58, 85, 28, 130, 42)
      ..cubicTo(146, 16, 166, 21, 180, 37)
      ..cubicTo(194, 21, 214, 16, 230, 42)
      ..cubicTo(275, 28, 315, 58, 274, 110)..close();
    canvas.drawPath(velvet, Paint()..shader = const RadialGradient(
      center: Alignment.topCenter, radius: .85,
      colors: [Color(0xFFF3442C), Color(0xFF9B130D), Color(0xFF300506)],
      stops: [0, .56, 1],
    ).createShader(const Rect.fromLTWH(60, 24, 240, 92)));
    // Golden arches above the velvet and middle raised point.
    for (final arch in [
      Path()..moveTo(99, 106)..cubicTo(58, 45, 105, 25, 159, 59),
      Path()..moveTo(261, 106)..cubicTo(302, 45, 255, 25, 201, 59),
      Path()..moveTo(153, 107)..quadraticBezierTo(140, 39, 180, 22),
      Path()..moveTo(207, 107)..quadraticBezierTo(220, 39, 180, 22),
    ]) {
      canvas.drawPath(arch, Paint()..color = _darkGold..style = PaintingStyle.stroke..strokeWidth = 11);
      canvas.drawPath(arch, Paint()..color = _gold..style = PaintingStyle.stroke..strokeWidth = 7);
      canvas.drawPath(arch, Paint()..color = _lightGold..style = PaintingStyle.stroke..strokeWidth = 2);
    }
    final points = Path()..moveTo(84, 111)..lineTo(76, 72)
      ..quadraticBezierTo(99, 92, 110, 98)..lineTo(126, 64)
      ..lineTo(149, 96)..lineTo(180, 48)..lineTo(211, 96)
      ..lineTo(234, 64)..lineTo(250, 98)
      ..quadraticBezierTo(261, 92, 284, 72)..lineTo(276, 111)..close();
    canvas.drawPath(points, metal);
    canvas.drawPath(points, edge);
    final band = RRect.fromRectAndRadius(const Rect.fromLTWH(84, 103, 192, 26), const Radius.circular(8));
    canvas.drawRRect(band, metal);
    canvas.drawRRect(band, edge);
    canvas.drawLine(const Offset(92, 108), const Offset(268, 108), Paint()..color = _lightGold..strokeWidth = 2);
    canvas.drawLine(const Offset(92, 124), const Offset(268, 124), Paint()..color = const Color(0xFF89500A)..strokeWidth = 2);
    for (final x in [101.0, 128.0, 154.0, 180.0, 206.0, 232.0, 259.0]) {
      _gem(canvas, Offset(x, 116), 5.5, x == 180 ? const Color(0xFFCF1728) : const Color(0xFFF8F5EA), metal);
    }
    _gem(canvas, const Offset(180, 76), 12, const Color(0xFFEA2338), metal);
    _gem(canvas, const Offset(180, 16), 10, const Color(0xFFCF1427), metal);
    final orb = Paint()..color = _lightGold;
    for (final p in [const Offset(76, 72), const Offset(126, 64), const Offset(234, 64), const Offset(284, 72)]) {
      canvas.drawCircle(p, 4, metal);
      canvas.drawCircle(p.translate(-1, -1), 1.8, orb);
    }
    for (var i = 0; i < 5; i++) {
      _spark(canvas, Offset(90 + i * 45, 103.0 - (i % 2) * 39),
        5 + 2 * math.sin(phase.value * math.pi * 2 + i), .86);
    }
    canvas.restore();
  }

  void _gem(Canvas canvas, Offset at, double r, Color color, Paint metal) {
    final p = Path()..moveTo(at.dx, at.dy - r)
      ..lineTo(at.dx + r * .72, at.dy)..lineTo(at.dx, at.dy + r)
      ..lineTo(at.dx - r * .72, at.dy)..close();
    canvas.drawPath(p, metal);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(.74, .74);
    canvas.translate(-at.dx, -at.dy);
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawPath(Path()..moveTo(at.dx, at.dy - r)
      ..lineTo(at.dx, at.dy)..lineTo(at.dx - r * .72, at.dy)..close(),
      Paint()..color = const Color(0x88FFFFFF));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CrownPainter oldDelegate) => oldDelegate.phase != phase;
}
