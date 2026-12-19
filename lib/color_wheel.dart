import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// عجلة ألوان (مثل المرجع): تدوّر الإصبع على الدائرة تختار اللون
/// (الدوران = نوع اللون، البعد عن النص = قوّته)، وشريط تحت للفتاحة/الغماقة.
class ColorWheelPicker extends StatefulWidget {
  const ColorWheelPicker({
    super.key,
    required this.initial,
    required this.onChanged,
    this.size = 240,
    this.showPalette = false,
  });

  final Color initial;
  final ValueChanged<Color> onChanged;
  final double size;

  /// «العجلة ما بيها كل الألوان» (v6.59.61): تحت العجلة الألوان الأساسية
  /// (نفس ألوان ويندوز الـ48: الغامقة والرمادي والأسود والأبيض)، ورمز اللون
  /// تكتبه وترجع لنفس اللون.
  final bool showPalette;

  @override
  State<ColorWheelPicker> createState() => _ColorWheelPickerState();
}

/// ألوان ويندوز الأساسية (8 × 6) — بيها الغامق والفاتح والرمادي.
const List<Color> kBasicPickerColors = <Color>[
  Color(0xFFFF8080), Color(0xFFFFFF80), Color(0xFF80FF80), Color(0xFF00FF80),
  Color(0xFF80FFFF), Color(0xFF0080FF), Color(0xFFFF80C0), Color(0xFFFF80FF),
  Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF80FF00), Color(0xFF00FF40),
  Color(0xFF00FFFF), Color(0xFF0080C0), Color(0xFF8080C0), Color(0xFFFF00FF),
  Color(0xFF804040), Color(0xFFFF8040), Color(0xFF00FF00), Color(0xFF008080),
  Color(0xFF004080), Color(0xFF8080FF), Color(0xFF800040), Color(0xFFFF0080),
  Color(0xFF800000), Color(0xFFFF8000), Color(0xFF008000), Color(0xFF008040),
  Color(0xFF0000FF), Color(0xFF0000A0), Color(0xFF800080), Color(0xFF8000FF),
  Color(0xFF400000), Color(0xFF804000), Color(0xFF004000), Color(0xFF004040),
  Color(0xFF000080), Color(0xFF000040), Color(0xFF400040), Color(0xFF400080),
  Color(0xFF000000), Color(0xFF808000), Color(0xFF808040), Color(0xFF808080),
  Color(0xFF408080), Color(0xFFC0C0C0), Color(0xFF404040), Color(0xFFFFFFFF),
];

/// «ضيف ألوان جاهزة أكثر» (v6.59.65): ألوان حلوة للغرفة والأسماء (وردي،
/// بنفسجي، فيروزي، ذهبي، بني، رصاصي…) — تحت ألوان ويندوز.
const List<Color> kExtraPickerColors = <Color>[
  Color(0xFFE91E63), Color(0xFFC2185B), Color(0xFFF06292), Color(0xFFFF4081),
  Color(0xFFAD1457), Color(0xFFFF8A80), Color(0xFFFFAB91), Color(0xFFF8BBD0),
  Color(0xFF9C27B0), Color(0xFF7B1FA2), Color(0xFFBA68C8), Color(0xFF673AB7),
  Color(0xFF512DA8), Color(0xFF9575CD), Color(0xFF3F51B5), Color(0xFF283593),
  Color(0xFF2196F3), Color(0xFF1565C0), Color(0xFF64B5F6), Color(0xFF03A9F4),
  Color(0xFF00BCD4), Color(0xFF00838F), Color(0xFF4DD0E1), Color(0xFF009688),
  Color(0xFF00695C), Color(0xFF4DB6AC), Color(0xFF4CAF50), Color(0xFF2E7D32),
  Color(0xFF81C784), Color(0xFF8BC34A), Color(0xFFCDDC39), Color(0xFF827717),
  Color(0xFFFFEB3B), Color(0xFFFFC107), Color(0xFFFFA000), Color(0xFFD4AF37),
  Color(0xFFFF9800), Color(0xFFEF6C00), Color(0xFFFF5722), Color(0xFFD84315),
  Color(0xFFF44336), Color(0xFFC62828), Color(0xFFB71C1C), Color(0xFF795548),
  Color(0xFF5D4037), Color(0xFFA1887F), Color(0xFF8D6E63), Color(0xFF3E2723),
  Color(0xFF607D8B), Color(0xFF37474F), Color(0xFF90A4AE), Color(0xFF9E9E9E),
  Color(0xFF616161), Color(0xFF212121), Color(0xFFECEFF1), Color(0xFFFFF8E1),
];

String colorWheelHex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class _ColorWheelPickerState extends State<ColorWheelPicker> {
  late HSVColor _hsv;
  TextEditingController? _code;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial);
    if (widget.showPalette) {
      _code = TextEditingController(text: colorWheelHex(_hsv.toColor()));
    }
  }

  @override
  void dispose() {
    _code?.dispose();
    super.dispose();
  }

  void _emit({bool fromCode = false}) {
    final color = _hsv.toColor();
    final code = _code;
    if (!fromCode && code != null) code.text = colorWheelHex(color);
    widget.onChanged(color);
  }

  void _setColor(Color color) {
    setState(() => _hsv = HSVColor.fromColor(color.withValues(alpha: 1)));
    _emit();
  }

  void _typed(String text) {
    final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(text.trim());
    if (match == null) return;
    final rgb = int.parse(match.group(1)!, radix: 16);
    setState(() => _hsv = HSVColor.fromColor(Color(0xFF000000 | rgb)));
    _emit(fromCode: true);
  }

  void _pick(Offset local) {
    final radius = widget.size / 2;
    final dx = local.dx - radius;
    final dy = local.dy - radius;
    final distance = math.sqrt(dx * dx + dy * dy);
    var angle = math.atan2(dy, dx) * 180 / math.pi;
    if (angle < 0) angle += 360;
    final saturation = (distance / radius).clamp(0.0, 1.0);
    setState(() {
      // إذا اللون جان أسود (الغماقة صفر) وانضغطت العجلة، نرجّع الفتاحة
      // حتى يبين اللون اللي اختاره.
      _hsv = _hsv.withHue(angle).withSaturation(saturation);
      if (_hsv.value < 0.05) _hsv = _hsv.withValue(1);
    });
    _emit();
  }

  Widget _palette() {
    final current = _hsv.toColor().toARGB32();
    return SizedBox(
      width: math.min(widget.size, 8 * 22 + 7 * 5),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (final color in [...kBasicPickerColors, ...kExtraPickerColors])
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _setColor(color),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: color,
                    border: Border.all(
                      color: color.toARGB32() == current
                          ? Colors.black
                          : const Color(0x55000000),
                      width: color.toARGB32() == current ? 2 : 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _codeRow() => SizedBox(
    width: math.min(widget.size, 8 * 22 + 7 * 5),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 26,
          decoration: BoxDecoration(
            color: _hsv.toColor(),
            border: Border.all(color: const Color(0x66000000)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 30,
            child: TextField(
              controller: _code,
              maxLength: 7,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, letterSpacing: 1),
              decoration: const InputDecoration(
                isDense: true,
                counterText: '',
                contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                border: OutlineInputBorder(),
              ),
              onChanged: _typed,
              onSubmitted: _typed,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2;
    final markerAngle = _hsv.hue * math.pi / 180;
    final markerDistance = _hsv.saturation * radius;
    final marker = Offset(
      radius + math.cos(markerAngle) * markerDistance,
      radius + math.sin(markerAngle) * markerDistance,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onPanStart: (d) => _pick(d.localPosition),
          onPanUpdate: (d) => _pick(d.localPosition),
          onTapDown: (d) => _pick(d.localPosition),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: Size.square(widget.size),
                  painter: _WheelPainter(value: _hsv.value),
                ),
                Positioned(
                  left: marker.dx - 13,
                  top: marker.dy - 13,
                  child: IgnorePointer(
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _hsv.toColor(),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(color: Color(0x66000000), blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: widget.size,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 14,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
              trackShape: _GradientTrackShape(
                LinearGradient(
                  colors: [
                    Colors.black,
                    _hsv.withValue(1).toColor(),
                  ],
                ),
              ),
              thumbColor: _hsv.toColor(),
              overlayColor: Colors.transparent,
            ),
            child: Slider(
              // من الأسود للأفتح (قبل جان يوكف على 15% فالألوان الغامقة
              // والأسود ما تنوصل).
              value: _hsv.value.clamp(0.0, 1.0),
              onChanged: (v) {
                setState(() => _hsv = _hsv.withValue(v));
                _emit();
              },
            ),
          ),
        ),
        if (widget.showPalette) ...[
          const SizedBox(height: 10),
          _palette(),
          const SizedBox(height: 10),
          _codeRow(),
        ],
      ],
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter({required this.value});
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final hues = <Color>[
      // كل 5 درجات (قبل كل 30) حتى الألوان اللي بين الأساسية تطلع صح.
      for (var h = 0; h <= 360; h += 5)
        HSVColor.fromAHSV(1, h.toDouble() % 360, 1, value).toColor(),
    ];
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = SweepGradient(colors: hues).createShader(rect),
    );
    final grey = HSVColor.fromAHSV(1, 0, 0, value).toColor();
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [grey, grey.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x33000000),
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      oldDelegate.value != value;
}

class _GradientTrackShape extends RoundedRectSliderTrackShape {
  const _GradientTrackShape(this.gradient);
  final Gradient gradient;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()..shader = gradient.createShader(rect),
    );
  }
}
