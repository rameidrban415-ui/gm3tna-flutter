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
