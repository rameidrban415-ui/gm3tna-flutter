import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'desktop_flag.dart';

/* ═══ تصغير البرنامج (ناقص) بالحاسبة (v6.59.63) ═══
 * المستخدم: «من اخلي البرنامج بالخلفية (ناقص) وارجع افتحه يكرش»، و«واكف
 * على اعدادات … اسوي ناقص وارجع ادوس يرجعني لبداية اعدادات الغرفة».
 * السبب: ويندوز لمن يصغّر النافذة يعطي البرنامج حجم 0×0. النوافذ الداخلية
 * تحسب عرضها «عرض الشاشة − 40» = سالب، فتطيح (خطأ قياس) وتنبني من جديد —
 * فترجع لأول تبويب، والكامرة/الفيديو بحجم صفر ممكن تطيّح البرنامج كله.
 * الحل: إذا النافذة صغرت لحد ما تختفي، البرنامج يبقى يشوف آخر حجم طبيعي
 * (ولا شي يتغير جوّاه)، ولمن ترجعها كلشي بمكانه. نفس شجرة الويدجت دائماً
 * حتى ما ينمسح أي شي. */
class MinimizeSizeGuard extends StatefulWidget {
  const MinimizeSizeGuard({super.key, required this.child});

  final Widget child;

  @override
  State<MinimizeSizeGuard> createState() => _MinimizeSizeGuardState();
}

class _MinimizeSizeGuardState extends State<MinimizeSizeGuard> {
  Size? _last;

  static bool _usable(Size size) => size.width >= 240 && size.height >= 180;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    var size = media.size;
    if (_usable(size) || !roohDesktop) {
      _last = size;
    } else if (_last != null) {
      size = _last!;
    }
    return MediaQuery(
      data: media.copyWith(size: size),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: widget.child,
        ),
      ),
    );
  }
}
