import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/* ═══════════ الدردشة تبقى لازگة بآخرها وقت طلوع الكيبورد ═══════════
 *
 * المستخدم: «من كاعد اضغط على مربع العام … عبالك شون تعليك من يصعد
 * الكيبورد».
 *
 * قبل: الكيبورد يصغّر القائمة إطار بإطار، والقائمة تنرسم أول شي وآخر
 * رسالة مخفية، وبعدين (بعد الرسم) نقفز للآخر — يعني كل إطار رسمتين = رجفة.
 * هسه نصحح مكان التمرير **داخل نفس الترتيب** (قبل الرسم): إذا جنت بآخر
 * الدردشة، آخر رسالة تبقى ثابتة فوك شريط الكتابة طول حركة الكيبورد.
 */
class BottomPinnedScrollController extends ScrollController {
  BottomPinnedScrollController({required this.pinned, super.initialScrollOffset});

  /// هل المستخدم بآخر الدردشة (مو صاعد يقرا)؟
  final bool Function() pinned;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _BottomPinnedPosition(
      physics: physics,
      context: context,
      oldPosition: oldPosition,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      debugLabel: debugLabel,
      pinned: pinned,
    );
  }
}

class _BottomPinnedPosition extends ScrollPositionWithSingleContext {
  _BottomPinnedPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    super.initialPixels,
    super.keepScrollOffset,
    super.debugLabel,
    required this.pinned,
  });

  final bool Function() pinned;

  @override
  bool applyViewportDimension(double viewportDimension) {
    final hadDimensions =
        hasViewportDimension && hasContentDimensions && hasPixels;
    final oldViewport = hadDimensions ? this.viewportDimension : 0.0;
    final oldMin = hadDimensions ? minScrollExtent : 0.0;
    final oldMax = hadDimensions ? maxScrollExtent : 0.0;
    final changed = super.applyViewportDimension(viewportDimension);
    if (!hadDimensions || !changed) return changed;
    final delta = oldViewport - viewportDimension;
    if (delta.abs() < 0.1 || !pinned()) return changed;
    // طول المحتوى ما يتغيّر وية الكيبورد — نحسب آخر مكان جديد ونثبّت عليه.
    final content = oldMax - oldMin + oldViewport;
    final newMax = math.max(oldMin, oldMin + content - viewportDimension);
    final target = (pixels + delta).clamp(oldMin, newMax).toDouble();
    if ((target - pixels).abs() > 0.1) correctPixels(target);
    return changed;
  }

  /* ═══ «النص بي مشكلة شون اليركص؟ … يصعد او ينزل» ═══
   *
   * قبل: لمن يتغيّر طول المحتوى وانت بآخر الدردشة (رسالة جديدة، رسالتي
   * المحلية تتبدّل بنسخة السيرفر، صورة تكمل تحميل، سطر دخول/خروج…) القائمة
   * تنرسم أول شي بالمكان القديم (آخر رسالة نازلة تحت أو طالعة)، وبعد الرسم
   * نحركها للآخر — حركة ورا حركة = «ترقص».
   * هسه: إذا جنت بالآخر بالضبط وماكو سحب ولا حركة شغّالة، نبقى بالآخر
   * **بنفس الترتيب** (قبل الرسم) — الجديد يطلع بمكانه بلا أي قفزة. */
  @override
  bool correctForNewDimensions(
    ScrollMetrics oldPosition,
    ScrollMetrics newPosition,
  ) {
    if (activity is IdleScrollActivity &&
        oldPosition.hasPixels &&
        oldPosition.hasContentDimensions &&
        oldPosition.maxScrollExtent - oldPosition.pixels < 1.0 &&
        newPosition.hasContentDimensions &&
        pinned()) {
      final target = newPosition.maxScrollExtent;
      if ((target - newPosition.pixels).abs() > 0.5) {
        correctPixels(target);
        return false;
      }
    }
    return super.correctForNewDimensions(oldPosition, newPosition);
  }
}
