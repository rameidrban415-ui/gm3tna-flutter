import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

/* ═══ شريط التمرير مثل لقانا (v6.59.63) ═══
 * المستخدم: «شريط يلي ينزل ويصعد مال الغرف مو يسار، نفس ترتيب شريط هذا».
 * بالصورة: شريط ويندوز الكلاسيكي يمين كل قائمة — سهم ▲ فوك وسهم ▼ جوة،
 * ومسار رمادي فاتح بيه مقبض رمادي يتسحب. (Scrollbar مال فلاتر بالعربي
 * يطلع يسار ونحيف.) نخفي شريط فلاتر الافتراضي ونرسم هذا جنب القائمة. */
class ClassicScrollbar extends StatefulWidget {
  const ClassicScrollbar({
    super.key,
    required this.controller,
    required this.child,
    this.width = 17,
  });

  final ScrollController controller;
  final Widget child;
  final double width;

  @override
  State<ClassicScrollbar> createState() => _ClassicScrollbarState();
}

class _ClassicScrollbarState extends State<ClassicScrollbar> {
  static const _track = Color(0xFFF0F0F0);
  static const _thumb = Color(0xFFCDCDCD);
  static const _thumbHot = Color(0xFFA6A6A6);
  static const _arrow = Color(0xFF606060);

  Timer? _repeat;
  bool _dragging = false;
  bool _hover = false;
  double _dragStartY = 0;
  double _dragStartOffset = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant ClassicScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _repeat?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  ScrollPosition? get _pos =>
      widget.controller.hasClients && widget.controller.positions.length == 1
      ? widget.controller.position
      : null;

  void _jumpBy(double delta) {
    final pos = _pos;
    if (pos == null || !pos.hasContentDimensions) return;
    pos.jumpTo(
      (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent),
    );
  }

  void _startRepeat(double delta) {
    _jumpBy(delta);
    _repeat?.cancel();
    _repeat = Timer(const Duration(milliseconds: 350), () {
      _repeat = Timer.periodic(
        const Duration(milliseconds: 45),
        (_) => _jumpBy(delta),
      );
    });
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  Widget _arrowButton(bool up) => Listener(
    onPointerDown: (_) => _startRepeat(up ? -40 : 40),
    onPointerUp: (_) => _stopRepeat(),
    onPointerCancel: (_) => _stopRepeat(),
    child: Container(
      width: widget.width,
      height: widget.width,
      color: _track,
      alignment: Alignment.center,
      child: CustomPaint(
        size: const Size(8, 5),
        painter: _ArrowPainter(up: up, color: _arrow),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pos = _pos;
    final hasDims = pos != null && pos.hasContentDimensions;
    final max = hasDims ? pos.maxScrollExtent : 0.0;
    final viewport = hasDims ? pos.viewportDimension : 0.0;
    final scrollable = hasDims && max > 0.5;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Directionality(
              textDirection: Directionality.of(context),
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false),
                child: widget.child,
              ),
            ),
          ),
          SizedBox(
            width: widget.width,
            child: ColoredBox(
              color: _track,
              child: Column(
                children: [
                  _arrowButton(true),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final trackH = box.maxHeight;
                        if (pos == null || !scrollable || trackH <= 0) {
                          return const SizedBox.expand();
                        }
                        final content = max + viewport;
                        final thumbH = math.max(
                          24.0,
                          math.min(trackH, trackH * viewport / content),
                        );
                        final room = math.max(0.0, trackH - thumbH);
                        final top =
                            room * (pos.pixels.clamp(0.0, max) / max);
                        return Listener(
                          onPointerSignal: (event) {
                            if (event is PointerScrollEvent) {
                              _jumpBy(event.scrollDelta.dy);
                            }
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            // ضغطة على المسار: صفحة لفوك أو جوة.
                            onTapDown: (d) {
                              final y = d.localPosition.dy;
                              if (y < top) _jumpBy(-viewport * 0.9);
                              if (y > top + thumbH) _jumpBy(viewport * 0.9);
                            },
                            onVerticalDragStart: (d) {
                              final y = d.localPosition.dy;
                              if (y < top || y > top + thumbH) return;
                              _dragging = true;
                              _dragStartY = y;
                              _dragStartOffset = pos.pixels;
                              setState(() {});
                            },
                            onVerticalDragUpdate: (d) {
                              if (!_dragging || room <= 0) return;
                              final dy = d.localPosition.dy - _dragStartY;
                              final target =
                                  _dragStartOffset + dy * max / room;
                              _pos?.jumpTo(target.clamp(0.0, max));
                            },
                            onVerticalDragEnd: (_) =>
                                setState(() => _dragging = false),
                            onVerticalDragCancel: () =>
                                setState(() => _dragging = false),
                            child: Stack(
                              children: [
                                Positioned(
                                  top: top,
                                  left: 2,
                                  right: 2,
                                  height: thumbH,
                                  child: MouseRegion(
                                    onEnter: (_) =>
                                        setState(() => _hover = true),
                                    onExit: (_) =>
                                        setState(() => _hover = false),
                                    child: ColoredBox(
                                      color: _dragging || _hover
                                          ? _thumbHot
                                          : _thumb,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  _arrowButton(false),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter({required this.up, required this.color});

  final bool up;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (up) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _ArrowPainter old) =>
      old.up != up || old.color != color;
}
