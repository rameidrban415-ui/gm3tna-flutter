import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'rooh_text.dart';

/// توهج الاسم: [glow] لون الضل (null = نفس لون الاسم)، و[strength]
/// 0 (بلا توهج) .. 10 (قوي)؛ 5 = الشكل الافتراضي.
List<Shadow> nameGlowShadows(Color color, {Color? glow, int strength = 5}) {
  final s = strength.clamp(0, 10);
  if (s == 0) return const <Shadow>[];
  final g = glow ?? color;
  final k = s / 5;
  // «الضل مال المميز مو تمام» (v6.59.65): قبل جان ضل عريض مخلوط بالأبيض
  // فيطلع باهت ومطشّش. هسه طبقتين بنفس لون الضل: لصيكة واضحة حول
  // الحروف، وهالة أوسع خفيفة — الاسم يبقى مقروء والضل لونه صافي.
  return [
    Shadow(
      color: g.withValues(alpha: (0.6 + 0.04 * s).clamp(0.0, 1.0)),
      blurRadius: 2.5 * k,
    ),
    Shadow(
      color: g.withValues(alpha: (0.3 + 0.05 * s).clamp(0.0, 1.0)),
      blurRadius: 9 * k,
    ),
  ];
}

/// ═══════════ اختيار لون اسم الدعم الفني (متوهج) ═══════════
///
/// المستخدم: «اريد لون والضل مال اللون اني تحكم بي مو بس لون».
/// - «لون الاسم» و«لون التوهج (الضل)»: نفس العجلة والإضاءة والألوان الجاهزة
///   تشتغل على اللي مختاره.
/// - «قوة التوهج» من 0 (بلا ضل) لحد 10.
/// - معاينة الاسم مثل ما يطلع بالغرفة.
/// [value] null = اللون الافتراضي (الذهبي). [glowValue] null = نفس لون الاسم.
class GlowColorPicker extends StatefulWidget {
  const GlowColorPicker({
    super.key,
    required this.value,
    required this.onChanged,
    required this.previewName,
    required this.defaultColor,
    this.glowValue,
    this.onGlowChanged,
    this.glowStrength = 5,
    this.onGlowStrengthChanged,
  });

  final Color? value;
  final ValueChanged<Color?> onChanged;
  final String previewName;
  final Color defaultColor;
  final Color? glowValue;
  final ValueChanged<Color?>? onGlowChanged;
  final int glowStrength;
  final ValueChanged<int>? onGlowStrengthChanged;

  /// ألوان جاهزة: الاسم يطلع بالتلميح.
  /// v6.59.65: «ضيف ألوان جاهزة أكثر» — مرتبة حسب العائلة (أحمر ←
  /// وردي ← بنفسجي ← أزرق ← أخضر ← أصفر/ذهبي ← بني ← رمادي/أبيض/أسود).
  static const List<(String, Color)> presets = [
    ('أحمر', Color(0xFFFF1744)),
    ('أحمر غامق', Color(0xFFC62828)),
    ('عنابي', Color(0xFF8E0038)),
    ('مرجاني', Color(0xFFFF6F61)),
    ('وردي', Color(0xFFFF2EC4)),
    ('وردي فاتح', Color(0xFFFF80AB)),
    ('فوشي', Color(0xFFE91E63)),
    ('بنفسجي', Color(0xFFAA00FF)),
    ('بنفسجي فاتح', Color(0xFFB388FF)),
    ('ليلكي', Color(0xFF8855CC)),
    ('نيلي', Color(0xFF3D5AFE)),
    ('أزرق', Color(0xFF2979FF)),
    ('أزرق غامق', Color(0xFF0D47A1)),
    ('سمائي', Color(0xFF00E5FF)),
    ('فيروزي', Color(0xFF1DE9B6)),
    ('زيتي', Color(0xFF00897B)),
    ('أخضر', Color(0xFF00E676)),
    ('أخضر غامق', Color(0xFF1B5E20)),
    ('ليموني', Color(0xFFC6FF00)),
    ('أصفر', Color(0xFFFFD600)),
    ('ذهبي', Color(0xFFE6A800)),
    ('ذهبي ملكي', Color(0xFFD4AF37)),
    ('برتقالي', Color(0xFFFF6D00)),
    ('برونزي', Color(0xFFCD7F32)),
    ('بني', Color(0xFF6D4C41)),
    ('فضي', Color(0xFFB0BEC5)),
    ('رصاصي', Color(0xFF616161)),
    ('أبيض', Color(0xFFFFFFFF)),
    ('أسود', Color(0xFF111111)),
  ];

  /// «#RRGGBB» للسيرفر.
  static String hex(Color color) {
    final argb = color.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  State<GlowColorPicker> createState() => _GlowColorPickerState();
}

class _GlowColorPickerState extends State<GlowColorPicker> {
  late HSVColor _hsv;
  bool _custom = false;
  late HSVColor _glowHsv;
  bool _glowCustom = false;
  late int _strength;

  /// نعدّل لون التوهج (الضل) بدل لون الاسم؟
  bool _editingGlow = false;

  bool get _glowEnabled => widget.onGlowChanged != null;

  @override
  void initState() {
    super.initState();
    _custom = widget.value != null;
    _hsv = HSVColor.fromColor(widget.value ?? widget.defaultColor);
    _glowCustom = widget.glowValue != null;
    _glowHsv = HSVColor.fromColor(
      widget.glowValue ?? widget.value ?? widget.defaultColor,
    );
    _strength = widget.glowStrength.clamp(0, 10).toInt();
  }

  Color get _color => _custom ? _hsv.toColor() : widget.defaultColor;
  Color? get _glow => _glowCustom ? _glowHsv.toColor() : null;

  HSVColor get _activeHsv => _editingGlow ? _glowHsv : _hsv;
  bool get _activeCustom => _editingGlow ? _glowCustom : _custom;

  void _set(HSVColor hsv) {
    if (_editingGlow) {
      setState(() {
        _glowHsv = hsv;
        _glowCustom = true;
      });
      widget.onGlowChanged?.call(hsv.toColor());
      return;
    }
    setState(() {
      _hsv = hsv;
      _custom = true;
    });
    widget.onChanged(hsv.toColor());
  }

  void _reset() {
    if (_editingGlow) {
      setState(() {
        _glowCustom = false;
        _glowHsv = HSVColor.fromColor(_color);
      });
      widget.onGlowChanged?.call(null);
      return;
    }
    setState(() {
      _custom = false;
      _hsv = HSVColor.fromColor(widget.defaultColor);
    });
    widget.onChanged(null);
  }

  Widget _targetChip(String label, bool glow) {
    final selected = _editingGlow == glow;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: selected ? Colors.white : const Color(0xFF333333),
        ),
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: const Color(0xFF444444),
      onSelected: (_) => setState(() => _editingGlow = glow),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    final activeColor = _editingGlow ? (_glow ?? color) : color;
    final glow = nameGlowShadows(color, glow: _glow, strength: _strength);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // معاينة: نفس شكل الاسم بقائمة الغرفة (على غامق وعلى فاتح).
        Row(
          children: [
            for (final dark in const [true, false])
              Expanded(
                child: Container(
                  height: 54,
                  margin: EdgeInsetsDirectional.only(end: dark ? 6 : 0),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF2A2A2A)
                        : const Color(0xFFF7F7F7),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDDDDDD)),
                  ),
                  child: Text(
                    widget.previewName.trim().isEmpty
                        ? 'دعم فني'
                        : widget.previewName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: color,
                      shadows: glow,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_glowEnabled) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _targetChip('لون الاسم', false),
              _targetChip('لون الضل', true),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Center(
          child: _HueWheel(
            size: 190,
            hsv: _activeHsv,
            showThumb: _activeCustom,
            onChanged: (hsv) => _set(hsv.withValue(_activeHsv.value)),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.brightness_6_rounded, size: 18, color: Color(0xFF777777)),
            Expanded(
              child: Slider(
                min: _editingGlow ? 0.05 : 0.15,
                max: 1,
                value: _activeHsv.value
                    .clamp(_editingGlow ? 0.05 : 0.15, 1.0)
                    .toDouble(),
                activeColor: activeColor,
                onChanged: (v) => _set(_activeHsv.withValue(v)),
              ),
            ),
          ],
        ),
        if (_glowEnabled)
          Row(
            children: [
              const Text(
                'قوة التوهج',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              Expanded(
                child: Slider(
                  min: 0,
                  max: 10,
                  divisions: 10,
                  label: _strength == 0 ? 'بلا' : '$_strength',
                  value: _strength.toDouble(),
                  activeColor: _glow ?? color,
                  onChanged: (v) {
                    setState(() => _strength = v.round());
                    widget.onGlowStrengthChanged?.call(_strength);
                  },
                ),
              ),
              SizedBox(
                width: 26,
                child: Text(
                  _strength == 0 ? 'بلا' : '$_strength',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            _editingGlow ? 'ألوان جاهزة للضل' : 'ألوان جاهزة للاسم',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF555555),
            ),
          ),
        ),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          alignment: WrapAlignment.center,
          children: [
            for (final (label, preset) in GlowColorPicker.presets)
              Tooltip(
                message: label,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _set(HSVColor.fromColor(preset)),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: preset,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _activeCustom &&
                                preset.toARGB32() == activeColor.toARGB32()
                            ? Colors.black
                            : const Color(0xFFCCCCCC),
                        width: _activeCustom &&
                                preset.toARGB32() == activeColor.toARGB32()
                            ? 2.5
                            : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: preset.withValues(alpha: 0.55),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _activeCustom ? _reset : null,
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: Text(
              _editingGlow
                  ? 'الضل بنفس لون الاسم'
                  : 'اللون الافتراضي',
            ),
          ),
        ),
      ],
    );
  }
}

/// عجلة الألوان: الزاوية = اللون، والبعد عن المركز = التشبّع.
class _HueWheel extends StatelessWidget {
  const _HueWheel({
    required this.size,
    required this.hsv,
    required this.showThumb,
    required this.onChanged,
  });

  final double size;
  final HSVColor hsv;
  final bool showThumb;
  final ValueChanged<HSVColor> onChanged;

  void _pick(Offset position) {
    final radius = size / 2;
    final delta = position - Offset(radius, radius);
    final distance = math.min(delta.distance, radius);
    var hue = math.atan2(delta.dy, delta.dx) * 180 / math.pi;
    if (hue < 0) hue += 360;
    onChanged(
      HSVColor.fromAHSV(
        1,
        hue % 360,
        (distance / radius).clamp(0.0, 1.0).toDouble(),
        1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanDown: (d) => _pick(d.localPosition),
      onPanUpdate: (d) => _pick(d.localPosition),
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: _HueWheelPainter(hsv: hsv, showThumb: showThumb),
        ),
      ),
    );
  }
}

class _HueWheelPainter extends CustomPainter {
  _HueWheelPainter({required this.hsv, required this.showThumb});

  final HSVColor hsv;
  final bool showThumb;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    final center = Offset(radius, radius);
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = SweepGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60)
              HSVColor.fromAHSV(1, (h % 360).toDouble(), 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.white, Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    // الإضاءة: أغمق كل ما نزل الشريط.
    final dark = (1 - hsv.value).clamp(0.0, 1.0).toDouble();
    if (dark > 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = Colors.black.withValues(alpha: dark),
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x33000000),
    );
    if (!showThumb) return;
    final angle = hsv.hue * math.pi / 180;
    final thumb = center +
        Offset(math.cos(angle), math.sin(angle)) * (hsv.saturation * radius);
    canvas.drawCircle(thumb, 9, Paint()..color = hsv.toColor());
    canvas.drawCircle(
      thumb,
      9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white,
    );
    canvas.drawCircle(
      thumb,
      10.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black54,
    );
  }

  @override
  bool shouldRepaint(_HueWheelPainter old) =>
      old.hsv != hsv || old.showThumb != showThumb;
}
