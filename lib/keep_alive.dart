import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// خدمة الخلفية على أندرويد.
///
/// ليش؟ أندرويد يقتل التطبيقات اللي بالخلفية ويقطع النت والمايك. نمسك
/// «خدمة أمامية» مع إشعار دائم — النظام يعتبرها شغلة يديرها المستخدم
/// فما يقتلها، فالجلسة تبقى شغالة والشاشة مسكّرة.
///
/// على الويب واللينكس ماكو شي — تتجاهل.
class RoohKeepAlive {
  RoohKeepAlive._();

  static const MethodChannel _ch = MethodChannel('rooh/keepalive');

  static bool _running = false;
  static bool _askedBattery = false;

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// نبدأ الخدمة أول ما يدخل الغرفة.
  static Future<void> start(String text, {String title = 'ملتقانا الصوتي'}) async {
    if (!_android) return;
    try {
      await _ch.invokeMethod<void>('start', {
        'title': title.trim().isEmpty ? 'ملتقانا الصوتي' : title,
        'text': text,
      });
      _running = true;
    } catch (_) {
      // لو النظام رفض (نسخة أندرويد قديمة مثلاً) نكمل بلا خدمة.
    }
    await _askBattery();
  }

  /// نحدّث نص الإشعار: على المايك؟ ولا يسمع بس؟
  static Future<void> update(
    String text, {
    bool onMic = false,
    String title = 'ملتقانا الصوتي',
  }) async {
    if (!_android || !_running) return;
    try {
      await _ch.invokeMethod<void>('update', {
        'title': title.trim().isEmpty ? 'ملتقانا الصوتي' : title,
        'text': text,
        'onMic': onMic,
      });
    } catch (_) {}
  }

  static int? _lastNavColor;

  /// لون شريط أزرار الرجوع (تحت) — نفس لون شريط الإشعارات.
  static Future<void> setNavColor(int color, {required bool lightIcons}) async {
    if (!_android || _lastNavColor == color) return;
    _lastNavColor = color;
    try {
      await _ch.invokeMethod<void>('navColor', {
        'color': color,
        'lightIcons': lightIcons,
      });
    } catch (_) {}
  }

  static Future<void> stop() async {
    if (!_android || !_running) return;
    _running = false;
    try {
      await _ch.invokeMethod<void>('stop');
    } catch (_) {}
  }

  /// يزامن مخرج صوت الغرفة مع السماعة الموصولة أو مكبر الهاتف.
  ///
  /// [micActive]: اني على المايك — إذا لابس سماعة بلوتوث تتحول لوضع
  /// المكالمة حتى المايك ينأخذ منها مو من الهاتف.
  static bool micActive = false;

  /// تنادى لمن تنربط أو تنفك سماعة (سلكية/بلوتوث) وانت بالغرفة.
  static void Function()? onHeadsetChanged;
  static bool _handlerSet = false;

  static void _ensureHandler() {
    if (_handlerSet || !_android) return;
    _handlerSet = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'headsetChanged') onHeadsetChanged?.call();
      return null;
    });
  }

  /// أكو سماعة موصولة هسه (سلكية، USB، أو بلوتوث)؟
  static Future<bool> headsetConnected() async {
    if (!_android) return false;
    _ensureHandler();
    try {
      return await _ch.invokeMethod<bool>('headsetConnected') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setAudioRoute(bool active) async {
    if (!_android) return;
    _ensureHandler();
    try {
      await _ch.invokeMethod<void>('audioRoute', {
        'on': active,
        'mic': active && micActive,
      });
    } catch (_) {}
  }

  /// هل التطبيق مستثنى من توفير البطارية؟
  /// هل اكو اتصال هاتفي هسه (رنّة أو مكالمة)؟ نستخدمها حتى الحالة تتحول
  /// «اتصال» تلقائياً وترجع بعد ما تخلص المكالمة.
  static Future<bool> phoneCallActive() async {
    if (!_android) return false;
    try {
      return await _ch.invokeMethod<bool>('phoneCall') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// خدمة الإشعار شغالة هسه (التطبيق انقتل وانرجع من الإشعار).
  static Future<bool> serviceRunning() async {
    if (!_android) return false;
    try {
      return await _ch.invokeMethod<bool>('isRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// رجّة قصيرة — لمن أحد يذكر اسمي بالعام (@اسمي).
  static Future<void> vibrate() async {
    if (!_android) return;
    try {
      await _ch.invokeMethod<void>('vibrate');
    } catch (_) {}
  }

  static Future<bool> isBatteryExempt() async {
    if (!_android) return true;
    try {
      return await _ch.invokeMethod<bool>('batteryExempt') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// نطلب استثناء البطارية مرة وحدة — بدونه أندرويد يقتل الجلسة
  /// بعد شوية حتى لو الخدمة شغالة.
  ///
  /// نناديها عند فتح التطبيق (مو بس عند دخول الغرفة) حتى المستخدم
  /// يشوف الطلب بوقت واضح ويوافق.
  static Future<void> askBattery() async {
    await _askBattery(force: true);
  }

  static Future<void> _askBattery({bool force = false}) async {
    if (!_android) return;
    if (!force && _askedBattery) return;
    _askedBattery = true;
    try {
      final ok = await _ch.invokeMethod<bool>('batteryExempt') ?? true;
      if (!ok) {
        await _ch.invokeMethod<void>('requestBatteryExempt');
      }
    } catch (_) {}
  }
}
