import 'dart:ui' show Paint, PaintingStyle, StrokeJoin;
import 'package:flutter/widgets.dart';

/* ═══════════ 6.59.80 الاسم المميز بألوان متحركة ═══════════
 *
 * المستخدم: «اختار ٥ الوان او ٤ الوان مزدوجة يصير نفس شريط اللون بقائمة
 * الاعضاء يمشي — كل حرف لون من الالوان اللي مختارهن يمشن بالسرة».
 *
 * الألوان تتوزع على عرض الاسم وتمشي عليه بشكل مستمر (تدوير). نرسمها بـ
 * ShaderMask فوك النص نفسه، فالحروف العربية تبقى متصلة مثل ما هي.
 */
class MovingNameText extends StatefulWidget {
  const MovingNameText({
    super.key,
    required this.colors,
    required this.child,
    this.period = const Duration(milliseconds: 2600),
  });

  /// ٢–٥ ألوان.
  final List<Color> colors;

  /// النص (أي لون — الألوان تنرسم فوكه).
  final Widget child;

  /// وقت لفة كاملة للألوان على الاسم.
  final Duration period;

  @override
  State<MovingNameText> createState() => _MovingNameTextState();
}

class _MovingNameTextState extends State<MovingNameText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: widget.period,
  )..repeat();

  @override
  void didUpdateWidget(covariant MovingNameText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) {
      _motion
        ..duration = widget.period
        ..repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    if (colors.length < 2) return widget.child;
    // نرجع للون الأول بالآخر حتى التدوير ما يبين بي خط قطع.
    final stops = [...colors, colors.first];
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _motion,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            final width = bounds.width <= 0 ? 1.0 : bounds.width;
            return LinearGradient(
              colors: stops,
              tileMode: TileMode.repeated,
              transform: _Slide(_motion.value * width),
            ).createShader(Rect.fromLTWH(0, 0, width, bounds.height));
          },
          child: child,
        ),
      ),
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.dx);
  final double dx;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}


/// Windows desktop: draw the moving palette directly in the shaped text's
/// foreground instead of masking the entire text/glow compositing layer.
/// The full name is one text run, so Arabic shaping and ellipsis are preserved.
class DesktopMovingNameText extends StatefulWidget {
  const DesktopMovingNameText({
    super.key,
    required this.name,
    required this.colors,
    required this.style,
  });

  final String name;
  final List<Color> colors;
  final TextStyle style;

  @override
  State<DesktopMovingNameText> createState() => _DesktopMovingNameTextState();
}

class _DesktopMovingNameTextState extends State<DesktopMovingNameText>
    with SingleTickerProviderStateMixin {
  static const _steps = 48; // Around 27 local name repaints per second.
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..addListener(_advance);
  }

  void _advance() {
    _frame.value = (_controller.value * _steps).floor() % _steps;
  }

  void _syncMotion() {
    final animate = widget.colors.length >= 2 &&
        TickerMode.of(context) &&
        !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (animate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
      _frame.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant DesktopMovingNameText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.colors.length != widget.colors.length) _syncMotion();
  }

  @override
  void dispose() {
    _controller.removeListener(_advance);
    _controller.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.colors.length < 2) {
      return Text(widget.name, style: widget.style, maxLines: 1,
          textDirection: TextDirection.rtl, overflow: TextOverflow.ellipsis);
    }
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final style = base.copyWith(fontWeight: FontWeight.w700);
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final stops = <Color>[...widget.colors, widget.colors.first];

    Widget line(TextStyle textStyle, {Key? key}) => Text(
      widget.name,
      key: key,
      style: textStyle,
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.left,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textWidthBasis: TextWidthBasis.longestLine,
    );

    TextStyle outline(Color color, double width, {bool glow = false}) =>
        style.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeJoin = StrokeJoin.round
            ..color = color,
          shadows: glow ? style.shadows : const <Shadow>[],
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final measure = TextPainter(
          text: TextSpan(text: widget.name, style: style),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
          textScaler: scaler,
          locale: locale,
          textWidthBasis: TextWidthBasis.longestLine,
          maxLines: 1,
          ellipsis: '\u2026',
        )..layout(maxWidth: constraints.maxWidth);
        final width = measure.width.ceilToDouble().clamp(0.0, constraints.maxWidth).toDouble();
        final height = measure.height;
        measure.dispose();
        if (width <= 0 || height <= 0) return const SizedBox.shrink();

        return RepaintBoundary(
          child: SizedBox(
            width: width,
            child: Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                // Two fine contrasting outlines keep dark shades readable
                // on dark banners, and bright shades readable on white rows.
                ExcludeSemantics(child: line(outline(const Color(0xDD101820), 2.1, glow: true))),
                ExcludeSemantics(child: line(outline(const Color(0xEEFFFFFF), 0.9))),
                ValueListenableBuilder<int>(
                  valueListenable: _frame,
                  builder: (context, step, _) {
                    final phase = step / _steps;
                    final shader = LinearGradient(
                      colors: stops,
                      tileMode: TileMode.repeated,
                    ).createShader(Rect.fromLTWH(-phase * width, 0, width, height));
                    return line(
                      style.copyWith(
                        foreground: Paint()..shader = shader,
                        shadows: const <Shadow>[],
                      ),
                      key: const ValueKey('desktop-moving-name-fill'),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
