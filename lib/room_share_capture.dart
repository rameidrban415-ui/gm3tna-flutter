import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crash_log.dart';

class RoomShareCapture {
  RoomShareCapture(this.frame, this.changed);
  final void Function(Uint8List) frame;
  final VoidCallback changed;
  static const channel = MethodChannel('rooh/phone_audio_capture');
  static const events = EventChannel('rooh/phone_audio_capture/events');
  static const _windows = MethodChannel('rooh/windows_playback_capture');
  StreamSubscription<dynamic>? sub;
  Timer? _timer;
  int _generation = 0;
  bool _starting = false;
  bool _reading = false;
  bool active = false;
  String error = '';
  MediaStream? stream;

  Future<void> _readWindows(int generation) async {
    if (_reading || generation != _generation || !active) return;
    _reading = true;
    try {
      final packets = await _windows.invokeListMethod<Uint8List>('read');
      if (packets == null || generation != _generation) return;
      for (final packet in packets) {
        frame(packet);
      }
    } catch (e) {
      if (generation == _generation) {
        error = e.toString();
        await stop();
      }
    } finally {
      _reading = false;
    }
  }

  /* ═══ حماية من الطيحان (v6.59.61) ═══
   * قبل ما يبدي صوت الحاسبة نعلّم «شغّال»، ولمن يوكف نشيل العلامة. إذا
   * البرنامج انفتح والعلامة بعدها موجودة = طاح وهو ياخذ صوت الحاسبة، فنطفي
   * «ارسال صوت الحاسبة ويا المايك» حتى ما يرجع يطيح (يتفعّل من الاعدادات). */
  static const String _autoShareKey = 'ui.autoShareOnMic';

  /// نفس الملف اللي يكتبه البرنامج الأصلي (loopback_capture.cpp).
  static File? get _marker {
    final base = Platform.environment['APPDATA'];
    if (base == null || base.isEmpty) return null;
    final sep = Platform.pathSeparator;
    return File('$base${sep}RoohVoice${sep}system_audio.running');
  }

  /// صار طيحان بآخر تشغيل وانطفى الخيار — للتنبيه مرة وحدة.
  static bool disabledAfterCrash = false;

  static Future<void> recoverAfterCrash() async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final marker = _marker;
      if (marker != null && marker.existsSync()) {
        marker.deleteSync();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_autoShareKey, false);
        disabledAfterCrash = true;
        CrashLog.write(
          'system-audio',
          'البرنامج طاح وهو ياخذ صوت الحاسبة — انطفى الخيار تلقائياً',
        );
      }
    } catch (_) {}
  }

  Future<bool> start() async {
    if (active || _starting) return active;
    _starting = true;
    error = '';
    final generation = ++_generation;
    try {
      if (!kIsWeb && Platform.isWindows) {
        // «بلا مشاركة، فوراً ياخذ الصوت من الحاسبة كامل»: صوت كل البرامج
        // (الاغاني، اليوتيوب…) ما عدا صوت الغرفة نفسها (بلا صدى) — وبلا ما
        // يسأل عن جهاز. يحتاج ويندوز 10 نسخة 2004 أو أحدث.
        final opened = await _windows.invokeMethod<bool>(
              'start',
              <String, Object?>{'mode': 'system'},
            ) == true;
        // A mic turn can end while the Windows device is still opening.
        if (generation != _generation) {
          try { await _windows.invokeMethod<void>('stop'); } catch (_) {}
          return false;
        }
        active = opened;
        if (active) {
          _timer = Timer.periodic(const Duration(milliseconds: 15),
              (_) => unawaited(_readWindows(generation)));
        }
      } else if (kIsWeb || Platform.isMacOS || Platform.isLinux) {
        stream = await navigator.mediaDevices.getDisplayMedia({
          'audio': {'echoCancellation': false, 'autoGainControl': false, 'noiseSuppression': false},
          'video': kIsWeb ? {'displaySurface': 'monitor'} : true,
          'systemAudio': 'include', 'selfBrowserSurface': 'exclude',
        });
        active = stream!.getAudioTracks().isNotEmpty;
        if (!active) {
          error = 'اختار تبويب أو شاشة تدعم الصوت وفعّل مربع مشاركة الصوت';
        }
        for (final t in stream!.getTracks()) {
          t.onEnded = () { if (generation == _generation) unawaited(stop()); };
        }
      } else if (Platform.isAndroid) {
        sub = events.receiveBroadcastStream().listen((v) {
          if (generation != _generation) return;
          if (active && v is Uint8List) frame(v);
          if (v is Map && v['type'] == 'stopped') unawaited(stop());
        }, onError: (Object e) {
          if (generation == _generation) { error = e.toString(); unawaited(stop()); }
        });
        active = await channel.invokeMethod<bool>('start') == true;
      }
      if (!active || generation != _generation) await stop();
    } catch (e, stack) {
      error = e is PlatformException ? (e.message ?? e.code) : e.toString();
      CrashLog.write('share-start', e, stack);
      await stop();
    } finally {
      _starting = false;
    }
    changed();
    return active;
  }

  /// المشاركة من التقاط أصلي (أندرويد/ويندوز): المستوى ينطبق على الصوت
  /// نفسه قبل الإرسال — مضمون يتغير عند الكل.
  bool get nativeGain => !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  Future<void> setGain(double gain) async {
    if (!nativeGain) return;
    final value = gain.clamp(0.0, 1.0).toDouble();
    try {
      if (Platform.isWindows) {
        await _windows.invokeMethod<void>('gain', {'gain': value});
      } else {
        await channel.invokeMethod<bool>('gain', {'gain': value});
      }
    } catch (_) {}
  }

  Future<double> sampleWindowsLevel() async {
    if (kIsWeb || !Platform.isWindows || !active) return 0.0;
    try {
      final level = await _windows.invokeMethod<double>('level') ?? 0.0;
      return active && level.isFinite ? level.clamp(0.0, 1.0).toDouble() : 0.0;
    } catch (_) { return 0.0; }
  }

  Future<void> stop() async {
    ++_generation;
    active = false;
    _timer?.cancel();
    _timer = null;
    final captured = stream;
    stream = null;
    final subscription = sub;
    sub = null;
    if (!kIsWeb && Platform.isWindows) {
      try { await _windows.invokeMethod<void>('stop'); } catch (_) {}
    }
    if (captured != null) {
      for (final t in captured.getTracks()) { t.onEnded = null; await t.stop(); }
      await captured.dispose();
    }
    if (subscription != null) {
      try { await channel.invokeMethod<void>('stop'); } catch (_) {}
      await subscription.cancel();
    }
    changed();
  }
}
