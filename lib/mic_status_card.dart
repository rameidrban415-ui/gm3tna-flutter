import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'room_ui_metrics.dart';
import 'rooh_text.dart';

const TextStyle _micTitleStyle = TextStyle(
  fontSize: roomMicStatusTitleFontSize,
  fontWeight: FontWeight.w800,
  color: Colors.black,
  height: 1.05,
);

const TextStyle _micSubtitleStyle = TextStyle(
  fontSize: roomMicStatusSubtitleFontSize,
  fontWeight: FontWeight.w600,
  color: Colors.black54,
  height: 1.05,
);

double micStatusCardWidth({
  required double availableWidth,
  required String title,
  required String subtitle,
}) {
  final cap = availableWidth.isFinite && availableWidth > 0
      ? availableWidth
      : 0.0;
  if (cap == 0) return 0;

  double measure(String text, TextStyle style) {
    if (text.trim().isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  final textWidth = math.max(
    measure(title, _micTitleStyle),
    measure(subtitle, _micSubtitleStyle),
  );
  final neededWidth =
      textWidth +
      roomMicStatusCardLeadingWidth +
      roomMicStatusCardLeadingGap +
      roomMicStatusCardHorizontalPadding * 2;
  final minWidth = math.min(roomMicStatusCardMinWidth, cap);
  return math.min(cap, math.max(minWidth, neededWidth));
}

/// Shared in-room microphone status card used by general and private chat.
/// It grows to fit the current speaker/status text, but never exceeds the
/// space left beside the room actions; long titles scale down to remain whole.
class MicStatusCard extends StatelessWidget {
  const MicStatusCard({
    super.key,
    required this.maxWidth,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.tooltip,
    required this.onToggleAudio,
  });

  final double maxWidth;
  final String title;
  final String subtitle;
  final Widget leading;
  final String tooltip;
  final VoidCallback onToggleAudio;

  @override
  Widget build(BuildContext context) {
    final width = micStatusCardWidth(
      availableWidth: maxWidth,
      title: title,
      subtitle: subtitle,
    );

    return SizedBox(
      width: width,
      height: roomMicStatusCardHeight,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: roomMicStatusCardHorizontalPadding,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        // أيقونة السماعة دائماً على اليسار والنص بعدها (طلب المستخدم).
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggleAudio,
              child: Tooltip(
                message: tooltip,
                child: SizedBox(
                  width: roomMicStatusCardLeadingWidth,
                  height: roomMicStatusCardHeight,
                  child: Center(child: leading),
                ),
              ),
            ),
            const SizedBox(width: roomMicStatusCardLeadingGap),
            Expanded(
              child: Column(
                textDirection: TextDirection.ltr,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: _micTitleStyle,
                    ),
                  ),
                  if (subtitle.trim().isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: _micSubtitleStyle,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
