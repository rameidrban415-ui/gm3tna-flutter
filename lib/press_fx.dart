import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

/// تأثير أزرار شريط الكتابة (المايك، المزيد، السمايل، الإرسال) — مشترك
/// بين العام والخاص حتى يطلعون نفس الشي بالضبط.
///
/// - الضغط: الزر يصغر شوية ومربع فاتح وراه.
/// - [active] (المايك شغّال): مربع فاتح ثابت خلف الأيقونة مثل المرجع.
///   المستخدم: «اني صاعد وطبيت خاص مديظهر التأثير مال اني صاعد على
///   المايك» — قبل جان هذا التأثير بالعام بس.
class RoomPressFx extends StatefulWidget {
  const RoomPressFx({super.key, required this.child, this.active = false});

  final Widget child;
  final bool active;

  @override
  State<RoomPressFx> createState() => _RoomPressFxState();
}

class _RoomPressFxState extends State<RoomPressFx> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final lit = _down || widget.active;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.86 : 1,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          decoration: BoxDecoration(
            color: Colors.white.withValues(
              alpha: _down ? 0.55 : (lit ? 0.38 : 0),
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
