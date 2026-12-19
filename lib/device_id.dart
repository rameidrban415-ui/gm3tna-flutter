import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';


/* ====================================================================
   معرّف تثبيت عشوائي للتمييز التشغيلي داخل التطبيق.
   لا تُقرأ معرّفات النظام أو بصمات المتصفح/العتاد لهذا الغرض.
   ==================================================================== */

class DeviceId {
  DeviceId._();

  static const MethodChannel _channel = MethodChannel('rooh/keepalive');

  /// معرّف ثابت — ما يتغيّر بين التشغيلات.
  static String? _id;
  static String? _sn;
  static String? _model;

  /// حقول توافق قديمة؛ تبقى فارغة ولا تُجمع في هذه النسخة.
  static String _installId = '';
  static String get installId => _installId;
  static String _androidId = '';

  static String _hwid = '';

  static List<String> _pcIds = const <String>[];
  static List<String> get pcIds => _pcIds;

  static String _boot = '';

  static int _bootAt = 0;
  static String _devPrint = '';
  static String get androidId => _androidId;
  static String get hwid => _hwid;
  static String get boot => _boot;
  static int get bootAt => _bootAt;
  static String get devPrint => _devPrint;

  /// حقول موقع/منطقة قديمة؛ لا تُجمع ولا تُرسل.
  static String _timeZoneId = '';
  static String _netCountry = '';
  static String _simCountry = '';
  static String get timeZoneId => _timeZoneId;
  static String get netCountry => _netCountry;
  static String get simCountry => _simCountry;

  /// 6.59.72: المحرّك يبدي ويا العملية (قبل الشاشة)، فأول نداء للقناة
  /// ممكن يوصل قبل ما الشاشة تسجّلها ← MissingPluginException والمعرّف
  /// ينحسب غلط. ننتظر القناة لحد ٤ ثواني (عادة أقل من ثانية).
  static Future<void> _waitForNative() async {
    if (kIsWeb || !Platform.isAndroid) return;
    for (var i = 0; i < 40; i++) {
      try {
        await _channel.invokeMethod<String>('installId');
        return;
      } on MissingPluginException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      } catch (_) {
        return;
      }
    }
  }

  static String get id => _id ?? '';
  static String get sn => _sn ?? '';
  static String get model => _model ?? '';
  static bool _cloned = false;

  /// التطبيق شغّال من «ناسخ» (نسخة مستنسخة) — أندرويد بس.
  static bool get cloned => _cloned;

  /// 6.59.81: البرنامج شغّال على محاكي (BlueStacks، LDPlayer، Nox…).
  static bool _emulator = false;
  static bool get emulator => _emulator;

  static String get platform {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  /// معرّف تثبيت عشوائي فقط. لا نقرأ Android ID أو Widevine أو بصمات
  /// المتصفح/العتاد. يبقى المعرّف ثابتاً خلال تثبيت التطبيق ويتغير بعد حذفه.
  static Future<void> load() async {
    if (_id != null) return;

    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _waitForNative();
        _installId = (await _channel.invokeMethod<String>('installId') ?? '')
            .trim()
            .toLowerCase();
      } catch (_) {}
    }

    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(_installId)) {
      try {
        final prefs = await SharedPreferences.getInstance();
        var local = (prefs.getString('rooh.installId') ?? '').trim().toLowerCase();
        if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(local)) {
          local = _randomHex(32);
          await prefs.setString('rooh.installId', local);
        }
        _installId = local;
      } catch (_) {
        _installId = _randomHex(32);
      }
    }

    // نفس المعرّف العشوائي يستخدمه النظام الحالي كـ deviceId؛ لا يحمل
    // Android ID أو أرقاماً تسلسلية أو خصائص عتاد.
    var localDeviceId = 'i$_installId';
    if (kIsWeb || (!kIsWeb && !Platform.isAndroid)) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final oldLocal = (prefs.getString('rooh.deviceId') ?? '').trim();
        if (RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(oldLocal)) {
          localDeviceId = oldLocal;
        } else {
          await prefs.setString('rooh.deviceId', localDeviceId);
        }
      } catch (_) {}
    }
    _id = localDeviceId;
    // No synthetic serial or device-model label is generated.
    _sn = '';
    _model = '';

    // لا نرسل بصمة متصفح أو عتاد أو بيانات بلد الشريحة/الشبكة.
    _androidId = '';
    _hwid = '';
    _boot = '';
    _bootAt = 0;
    _devPrint = '';
    _pcIds = const <String>[];
    _cloned = false;
    _emulator = false;
    _timeZoneId = '';
    _netCountry = '';
    _simCountry = '';
  }

  static String _randomHex(int chars) {
    const alphabet = '0123456789abcdef';
    final rnd = Random.secure();
    final sb = StringBuffer();
    for (var i = 0; i < chars; i += 1) {
      sb.write(alphabet[rnd.nextInt(alphabet.length)]);
    }
    return sb.toString();
  }

  /// بصمة مختصرة للعرض — أول ٨ حروف تكفي للتشخيص.
  static String get shortId =>
      _id == null || _id!.length < 9 ? '—' : _id!.substring(0, 8);

  /// معرّف التثبيت العشوائي فقط؛ لا يتضمن رقماً تسلسلياً أو طرازاً.
  static Map<String, dynamic> get payload => {'deviceId': id};

  /// للتشخيص المحلي فقط.
  static String debugLine() => 'معرّف التثبيت: $shortId';
}
