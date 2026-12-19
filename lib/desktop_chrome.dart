import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

/* ═══ إطار نافذة الحاسبة (مثل صور Lgana) ═══
 * «هيج برنامج يمي طالع؟ مو نفس الصور»: شريط ويندوز الأبيض فوك البرنامج
 * انشال. برنامج ويندوز صار بلا إطار النظام، ونرسم إحنا:
 *  - برّا الغرف: إطار وردي حول النافذة، وفوك الشعار والاسم وأزرار
 *    التصغير/التكبير/الاغلاق بالأبيض (الصور 3 و8).
 *  - داخل الغرفة: شريط العنوان بلون الغرفة، والأزرار يمين فوك، وعدد
 *    المتواجدين تحتها (الصورة 13). الغرفة تفتح مكبّرة مثل الصور.
 * السحب من شريط العنوان يحرك النافذة، ودبل كلك يكبّر/يرجّع، والحواف
 * تكبّر وتصغر النافذة. لينكس/ماك/الويب: إطار النظام مثل ما هو. */

/// برنامج ويندوز: إطار النظام مشال ونرسم إطارنا.
final bool roohCustomFrame = !kIsWeb && Platform.isWindows;

/// لون إطار نافذة الغرف (وردي مثل الصور).
const Color kRoohDesktopFrame = Color(0xFFCA6D9C);

/// سمك الحافة اللي تكبّر/تصغر منها النافذة (نفس الرقم بـ flutter_window.cpp).
const double kRoohDesktopBorder = 5;

/// النافذة مكبّرة؟ (ويندوز يبلغنا كل ما تتغير).
final ValueNotifier<bool> roohWindowMaximized = ValueNotifier<bool>(false);

class RoohWindow {
  RoohWindow._();

  static const MethodChannel _channel = MethodChannel('rooh/window');
  static bool _ready = false;

  static void ensureInitialized() {
    if (_ready || !roohCustomFrame) return;
    _ready = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'maximized') {
        roohWindowMaximized.value = call.arguments == true;
      }
      return null;
    });
    unawaited(_loadMaximized());
  }

  static Future<void> _loadMaximized() async {
    try {
      final value = await _channel.invokeMethod<bool>('isMaximized');
      roohWindowMaximized.value = value == true;
    } catch (_) {}
  }

  static Future<void> _call(String method) async {
    if (!roohCustomFrame) return;
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {}
  }

  static Future<void> minimize() => _call('minimize');
  static Future<void> maximize() => _call('maximize');
  static Future<void> restore() => _call('restore');
  static Future<void> toggleMaximize() => _call('toggleMaximize');
  static Future<void> close() => _call('close');
  static Future<void> startDrag() => _call('startDrag');
}

/// منطقة سحب النافذة (شريط العنوان): سحب = تحريك، دبل كلك = تكبير/ترجيع.
/// ⚠️ لا تحط أزرار جوّاها (الدبل كلك يأخّر كلكها) — الأزرار بجنبها.
class DesktopCaption extends StatelessWidget {
  const DesktopCaption({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!roohCustomFrame) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => unawaited(RoohWindow.startDrag()),
      onDoubleTap: () => unawaited(RoohWindow.toggleMaximize()),
      child: child,
    );
  }
}

/// الإطار حول النافذة (يختفي لمن تتكبّر).
class DesktopWindowBorder extends StatelessWidget {
  const DesktopWindowBorder({
    super.key,
    required this.color,
    required this.child,
  });

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!roohCustomFrame) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: roohWindowMaximized,
      builder: (context, maximized, inner) => Container(
        color: color,
        padding: EdgeInsets.all(maximized ? 0 : kRoohDesktopBorder),
        child: inner,
      ),
      child: child,
    );
  }
}

/// أزرار التصغير والتكبير والاغلاق (مثل أزرار ويندوز بالصور).
class DesktopWindowButtons extends StatelessWidget {
  const DesktopWindowButtons({
    super.key,
    this.color = Colors.white,
    this.height = 28,
    this.onClose,
  });

  final Color color;
  final double height;

  /// داخل الغرفة: الاغلاق يطلع من الغرفة (مثل نافذة الغرفة بلقانا)، مو
  /// يسد البرنامج.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    if (!roohCustomFrame) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: roohWindowMaximized,
      builder: (context, maximized, _) => Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          _WindowButton(
            icon: Icons.remove,
            size: 18,
            color: color,
            height: height,
            tooltip: 'تصغير',
            onTap: () => unawaited(RoohWindow.minimize()),
          ),
          _WindowButton(
            icon: maximized ? Icons.filter_none : Icons.crop_square,
            size: maximized ? 14 : 17,
            color: color,
            height: height,
            tooltip: maximized ? 'استعادة' : 'تكبير',
            onTap: () => unawaited(RoohWindow.toggleMaximize()),
          ),
          _WindowButton(
            icon: Icons.close,
            size: 18,
            color: color,
            height: height,
            danger: true,
            tooltip: 'اغلاق',
            onTap: onClose ?? () => unawaited(RoohWindow.close()),
          ),
        ],
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.icon,
    required this.size,
    required this.color,
    required this.height,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final double size;
  final Color color;
  final double height;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final background = !_hover
        ? Colors.transparent
        : widget.danger
        ? const Color(0xFFE81123)
        : const Color(0x26000000);
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 34,
            height: widget.height,
            color: background,
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.size,
              color: _hover && widget.danger ? Colors.white : widget.color,
            ),
          ),
        ),
      ),
    );
  }
}
