/// قفل صغير يمنع إطلاق أكثر من محاولة استرجاع للمشغل بالتوازي.
/// يجب تحريره عند ملاحظة بدء التشغيل، لا عند انتهاء Future.play؛ لأن
/// just_audio يبقي Future.play معلقاً حتى الإيقاف أو نهاية المقطع.
class MusicRecoveryGate {
  bool _held = false;

  bool get isHeld => _held;

  bool acquire() {
    if (_held) return false;
    _held = true;
    return true;
  }

  void release() => _held = false;
}

/// يعيد الموضع الموافق لساعة الغرفة إذا انتهى المشغل المحلي مبكراً.
/// null تعني أن المقطع وصل إلى نهايته الطبيعية بحسب التوقيت والمدة.
Duration? musicRecoveryPosition({
  required int startedAtMillis,
  required int nowMillis,
  required Duration total,
  Duration completionTolerance = const Duration(milliseconds: 750),
}) {
  if (total <= Duration.zero) return null;

  final elapsed = nowMillis - startedAtMillis;
  if (elapsed <= 0) return Duration.zero;

  final remaining = total.inMilliseconds - elapsed;
  if (remaining <= completionTolerance.inMilliseconds) return null;

  return Duration(milliseconds: elapsed);
}
