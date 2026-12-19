import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'moving_name.dart';
import 'rooh_text.dart';

/* ═══════════ 6.59.80 اختيار ألوان الاسم المميز المتحركة ═══════════
 *
 * بلوحة الدعم (تعديل الاسم المسجل، نوع «مميز»): مفتاح تشغيل/إطفاء، وبعدين
 * تختار من ٢ لحد ٥ ألوان بالترتيب — اللون ينضاف بضغطة، وينشال بضغطة على
 * الدائرة المختارة. فوك معاينة حيّة للاسم وهو يمشي بالألوان.
 */
class MovingNameColorsEditor extends StatelessWidget {
  const MovingNameColorsEditor({
    super.key,
    required this.name,
    required this.colors,
    required this.onChanged,
  });

  final String name;

  /// الألوان المختارة (فاضية = مطفي).
  final List<Color> colors;
  final ValueChanged<List<Color>> onChanged;

  static const int maxColors = 5;

  static const List<Color> palette = [
    Color(0xFFFF2D55), Color(0xFFFF6B00), Color(0xFFFFC107), Color(0xFFFFEB3B),
    Color(0xFF7CFC00), Color(0xFF00C853), Color(0xFF00E5FF), Color(0xFF2196F3),
    Color(0xFF3D5AFE), Color(0xFF7C4DFF), Color(0xFFD500F9), Color(0xFFFF4FD8),
    Color(0xFFFFFFFF), Color(0xFFC0C0C0), Color(0xFFD4AF37), Color(0xFF8B4513),
  ];

  /// ألوان جاهزة (مزدوجة ورباعية وخماسية).
  static const List<List<Color>> presets = [
    [Color(0xFFFF2D55), Color(0xFFFFC107)],
    [Color(0xFF00E5FF), Color(0xFFD500F9)],
    [Color(0xFFFF2D55), Color(0xFFFFC107), Color(0xFF00C853), Color(0xFF2196F3)],
    [Color(0xFFD4AF37), Color(0xFFFFFFFF), Color(0xFFD4AF37), Color(0xFF7C4DFF)],
    [Color(0xFFFF2D55), Color(0xFFFF6B00), Color(0xFFFFEB3B), Color(0xFF00C853), Color(0xFF3D5AFE)],
  ];

  static String hex(Color color) {
    final argb = color.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  bool get _on => colors.length >= 2;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33888888)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'ألوان متحركة للاسم',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ),
              Switch(
                value: _on,
                onChanged: (value) => onChanged(
                  value ? List<Color>.of(presets[2]) : const <Color>[],
                ),
              ),
            ],
          ),
          if (_on) ...[
            Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF15131C),
                borderRadius: BorderRadius.circular(10),
              ),
              child: MovingNameText(
                colors: colors,
                child: Text(
                  name.trim().isEmpty ? 'الاسم المميز' : name.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'المختارة (${colors.length}/$maxColors) — اضغط على لون حتى تشيله',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < colors.length; i++)
                  _swatch(colors[i], selected: true, onTap: () {
                    if (colors.length <= 2) return;
                    onChanged([...colors]..removeAt(i));
                  }),
              ],
            ),
            const SizedBox(height: 10),
            const Text('أضف لون:', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final color in palette)
                  _swatch(color, onTap: colors.length >= maxColors
                      ? null
                      : () => onChanged([...colors, color])),
              ],
            ),
            const SizedBox(height: 10),
            const Text('جاهزة:', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in presets)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onChanged(List<Color>.of(preset)),
                    child: Container(
                      width: 64,
                      height: 22,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: LinearGradient(colors: preset),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _swatch(Color color, {bool selected = false, VoidCallback? onTap}) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? const Color(0xFFFFFFFF) : const Color(0x55000000),
            width: selected ? 2.5 : 1,
          ),
        ),
        child: selected
            ? const Icon(Icons.close_rounded, size: 14, color: Color(0xAA000000))
            : null,
      ),
    );
  }
}
