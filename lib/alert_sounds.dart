import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ═══════════ أصوات التنبيهات (قسم «الاشعارات» بالإعدادات) ═══════════
///
/// مشغّل منفصل ومستقل تماماً عن صوت الغرفة والمايك: ما يطلب جلسة صوت،
/// ما يغيّر إعدادات الصوت، وما يوقف صوت الغرفة. بس يشغّل مقطع قصير من
/// assets/sounds حسب اختيارات المستخدم:
/// - «الغاء التنبيهات الصوتية»               → ui.muteVoice   (يوقف الكل إلا تذكير الاسم)
/// - «الغاء التنبيهات الصوتية اثناء التحدث»  → ui.muteTalking (وأنا على المايك)
/// - «الغاء تنبيهات تذكير الاسم»             → ui.muteName    (@اسمي)
/// - «الغاء تنبيهات الرسائل الخاصة»          → ui.mutePrivate (رسالة خاصة)
/// - «تنبيهات الدخول والخروج»                → ui.entryExitSound (افتراضي شغّال)
/// - «تنبيهات المايك» (صعد/نزل)               → ui.micSound (افتراضي شغّال)
///
/// الأصوات (طلب المستخدم): انضم add · غادر leave · صعد المايك talk ·
/// نزل من المايك bump · تاك باسمي mention · رسالة خاص im.
enum RoohAlert { mention, privateMessage, join, leave, micUp, micDown }

class RoohAlertSounds {
  RoohAlertSounds._();

  /// مفتاح «تنبيهات الدخول والخروج». مفتاح جديد (v6.58.87): القديم
  /// (ui.entryExit) جان مطفي افتراضياً وينحفظ «مطفي» ويا أي حفظ للإعدادات،
  /// فالأصوات ما جانت تطلع أبداً. هسه شغّالة إلا إذا المستخدم طفّاها.
  static const String entryExitPrefKey = 'ui.entryExitSound';

  /// «تنبيهات المايك» (صعد/نزل من المايك) — خيار خاص بيه (v6.59.16)، قبل
  /// جان ما يطفى إلا بـ«الغاء التنبيهات الصوتية» كلها.
  static const String micPrefKey = 'ui.micSound';

  /// المفاتيح اللي «شغّالة إلا إذا طفّاها» (مو «الغاء …»).
  static bool _defaultOn(RoohAlert alert) =>
      alert == RoohAlert.join || alert == RoohAlert.leave ||
      alert == RoohAlert.micUp || alert == RoohAlert.micDown;

  static AudioPlayer? _player;
  static DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  static int _generation = 0;
  static void silence() {
    ++_generation;
    final player = _player;
    if (player != null) unawaited(player.stop().catchError((Object _) {}));
  }

  static String asset(RoohAlert alert) => switch (alert) {
    RoohAlert.mention => 'assets/sounds/mention.mp3',
    RoohAlert.privateMessage => 'assets/sounds/im.mp3',
    RoohAlert.join => 'assets/sounds/add.mp3',
    RoohAlert.leave => 'assets/sounds/leave.mp3',
    RoohAlert.micUp => 'assets/sounds/talk.mp3',
    RoohAlert.micDown => 'assets/sounds/bump.mp3',
  };

  /* v6.59.71 (الهاتف): «الغاء التنبيهات الصوتية: إذا أفعّله أي تنبيه صوتي
   * ينلغي، بس تذكير الاسم يضل لأن إله خيار بحدّه — والباقيات زايدات».
   * بالهاتف بقى خيارين بس: «الغاء التنبيهات الصوتية» (الكل إلا تذكير
   * الاسم) و«الغاء تنبيهات تذكير الاسم». خيارات الدخول/الخروج والمايك
   * والخاص صارت بالحاسبة بس — فبالهاتف نتجاهل قيمها القديمة المحفوظة. */
  static bool get _phone => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool get _granular =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static String? _prefKey(RoohAlert alert) => !_granular &&
          alert != RoohAlert.mention
      ? null
      : switch (alert) {
    RoohAlert.mention => 'ui.muteName',
    RoohAlert.privateMessage => 'ui.mutePrivate',
    RoohAlert.join || RoohAlert.leave => entryExitPrefKey,
    RoohAlert.micUp || RoohAlert.micDown => micPrefKey,
  };

  /// «الغاء التنبيهات الصوتية» يسكّت الكل إلا تذكير الاسم (إله خياره).
  static bool _masterMuted(SharedPreferences prefs, RoohAlert alert) =>
      alert != RoohAlert.mention && prefs.getBool('ui.muteVoice') == true;

  /// يشغّل التنبيه إذا الإعدادات تسمح. [talking] = أنا على المايك هسه.
  /// [url]: «الطمرة» — صوت صاحب المايك الشخصي بدل talk.mp3 (نفس إعدادات
  /// «تنبيهات المايك»).
  static Future<void> play(
    RoohAlert alert, {
    bool talking = false,
    bool Function()? muted,
    String? url,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows && talking &&
        (alert == RoohAlert.join || alert == RoohAlert.leave)) {
      return;
    }
    /* 6.59.74 «لاغي التنبيهات الصوتية وبعده يطلع صوت الدخول والخروج»:
     * الصوت جان يجي من هاتف اللي على المايك — هاتفه يشغّل add/leave من
     * السماعة والمايك مالته يلتقطها ويدزها للغرفة، فالكل يسمعها حتى اللي
     * لاغيها. هسه الهاتف اللي على المايك ما يشغّل أي تنبيه (إلا تذكير
     * الاسم — إله خياره بحده). */
    if (_phone && talking && alert != RoohAlert.mention) return;
    final generation = _generation;
    if (muted?.call() == true) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_masterMuted(prefs, alert)) return;
      if (_granular && talking && prefs.getBool('ui.muteTalking') == true) return;
      final key = _prefKey(alert);
      final flag = key == null ? null : prefs.getBool(key);
      // المستخدم: «الاصوات مال انضم وغادر ماكو مكاعد تطلع». جانت مطفية إلا
      // إذا أحد فعّلها بالإعدادات. هسه شغّالة افتراضياً، وتنطفي بس إذا
      // المستخدم طفّى «تنبيهات الدخول والخروج». الباقي: يشتغل إلا إذا ألغاه.
      if (_defaultOn(alert) ? flag == false : flag == true) return;
      // ما نكدّس أصوات ورا بعض إذا وصلت رسائل هواية مرة وحدة.
      final now = DateTime.now();
      if (now.difference(_lastAt) < const Duration(milliseconds: 700)) return;
      _lastAt = now;
      final player = _player ??= AudioPlayer(
        handleInterruptions: false,
        handleAudioSessionActivation: false,
        androidApplyAudioAttributes: false,
      );
      if (url != null && url.isNotEmpty) {
        try {
          await player.setUrl(url);
          // أقصى شي دقيقة ونص (حتى لو الملف أطول).
          await player.setClip(end: const Duration(seconds: 90));
        } catch (_) {
          await player.setAsset(asset(alert));
        }
      } else {
        await player.setAsset(asset(alert));
      }
      await player.setVolume(0.8);
      // الإعداد ممكن يتغيّر وإحنا نحمّل المقطع: نعيد الفحص قبل التشغيل.
      final flagNow = key == null ? null : prefs.getBool(key);
      if (generation != _generation || muted?.call() == true ||
          (_phone && talking && alert != RoohAlert.mention) ||
          _masterMuted(prefs, alert) ||
          (_granular && talking && prefs.getBool('ui.muteTalking') == true) ||
          (_defaultOn(alert) ? flagNow == false : flagNow == true)) {
        return;
      }
      unawaited(player.play().catchError((Object _) {}));
    } catch (_) {
      // التنبيه شي ثانوي — أي خطأ ما يأثر على الغرفة. بس المشغّل اللي غلط
      // ما نخليه: قبل جان يبقى خربان وكل الأصوات بعده تسكت للأبد.
      final broken = _player;
      _player = null;
      if (broken != null) {
        unawaited(broken.dispose().catchError((Object _) {}));
      }
    }
  }
}
