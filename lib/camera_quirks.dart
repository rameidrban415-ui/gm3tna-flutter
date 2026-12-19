import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/* ═══════════ هواتف الكامرة السودة (ريلمي / هونر / اوبو / هواوي) ═══════════
 *
 * المستخدم: «اغلب هواتف ريلمي من كاعد يفتحون كامرة سودة كامرتهم، بس من اني
 * افتح يبين يمهم كامرتي»، وبعدين: «اجهزة هونر او ريلمي نفس مشكلة كامرتهم
 * سودة من يفتحون بس من يشاهدوني طبيعي». يعني الهاتف يستلم الفيديو ويفكّه
 * عادي، بس اللي يطلع منه أسود.
 *
 * هاي الهواتف اغلبها بمعالجات MediaTek (ريلمي/اوبو/هونر X)، HiSilicon Kirin
 * (هونر/هواوي)، أو Unisoc (ريلمي C ونارزو). ترميز الفيديو بالعتاد مالتها
 * بـWebRTC معروف يطلّع إطارات سودة أو ما يطلّع ولا إطار (نفس المشكلة موثّقة
 * حتى على Exynos VP8).
 *
 * الحل:
 *  1. هاي الهواتف (بالماركة أو بالمعالج): VP8 وVP9 بالترميز البرمجي، وH264
 *     يبقى بالعتاد — حتى يبقى طريق ثاني إذا البرمجي طلع أسود. لازم قبل أول
 *     استعمال لـWebRTC، فينطلب من main() أول ما يفتح التطبيق، وكل مكان يستعمل
 *     WebRTC ينتظر [init] قبل.
 *  2. بعد فتح الكامرة نصوّر إطار ونتأكد مو أسود؛ إذا أسود نجرب إعداد ثاني
 *     للكامرة، وبعدين باقي الكامرات الأمامية بالرقم (camera.dart).
 *  3. المشاهد (أي هاتف) يفحص: إذا ما وصله ولا إطار، أو الإطارات سودة، يعيد
 *     الاتصال ويطلب ترميز ثاني (H264 بعدين VP9) — [preferVideoCodec].
 * باقي الهواتف ما يتغير بيها شي إلا خطوة 3 إذا صارت مشكلة.
 */
class CameraQuirks {
  CameraQuirks._();

  static const MethodChannel _channel = MethodChannel('rooh/keepalive');

  /// هاتف من نوع الكامرة السودة → ترميز برمجي + فحص الإطار الأسود.
  static bool softwareVideo = false;

  /// وصف قصير للمعالج (للتشخيص بلوحة الدعم).
  static String chipLabel = '';

  static Future<void>? _init;

  static const List<String> _quirkyBrands = [
    'realme',
    'oppo',
    'honor',
    'huawei',
  ];

  /// يقرر من معلومات الهاتف: ريلمي/اوبو/هونر/هواوي، أو معالج MediaTek /
  /// HiSilicon (Kirin) / Unisoc.
  @visibleForTesting
  static bool needsSoftwareVideo(Map<String, String> info) {
    String field(String key) => (info[key] ?? '').trim().toLowerCase();
    final brand = '${field('brand')} ${field('manufacturer')}';
    if (_quirkyBrands.any(brand.contains)) return true;
    final chip = [
      field('hardware'),
      field('board'),
      field('socManufacturer'),
      field('socModel'),
    ].join(' ');
    const names = [
      'mediatek',
      'mtk',
      'hisilicon',
      'kirin',
      'unisoc',
      'spreadtrum',
      'sprd',
    ];
    if (names.any(chip.contains)) return true;
    // MediaTek mt6785 / HiSilicon hi3660 / Unisoc ums512 و sc9863a.
    return RegExp(
      r'(^|[^a-z])(mt\d{4}|hi\d{4}|ums\d{3}|s[cp]?9863)',
    ).hasMatch(chip);
  }

  /// مرة وحدة بأول التطبيق (قبل أي كامرة أو اتصال WebRTC). أي مكان يستعمل
  /// WebRTC ينتظرها — الانتظار ما يكلّف شي بعد أول مرة.
  static Future<void> init() => _init ??= _load();

  /// خيارات WebRTC لهواتف الكامرة السودة: VP8/VP9 برمجي، H264 عتاد.
  @visibleForTesting
  static Map<String, dynamic> get softwareVideoOptions => <String, dynamic>{
    'forceSWCodec': false,
    'forceSWCodecList': <String>['VP8', 'VP9'],
  };

  static Future<void> _load() async {
    if (kIsWeb || !Platform.isAndroid) return;
    var info = const <String, String>{};
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('videoChip')
          .timeout(const Duration(seconds: 2));
      if (raw != null) {
        info = raw.map((key, value) => MapEntry('$key', '${value ?? ''}'));
      }
    } catch (_) {}
    String pick(List<String> keys) {
      for (final key in keys) {
        final value = (info[key] ?? '').trim();
        if (value.isNotEmpty) return value;
      }
      return '';
    }

    chipLabel = [
      pick(const ['brand', 'manufacturer']),
      pick(const ['model']),
      pick(const ['socModel', 'hardware']),
    ].where((part) => part.isNotEmpty).join(' ');
    softwareVideo = needsSoftwareVideo(info);
    try {
      final audio = AndroidAudioConfiguration(
        manageAudioFocus: false,
        androidAudioMode: AndroidAudioMode.normal,
        androidAudioStreamType: AndroidAudioStreamType.music,
        androidAudioAttributesUsageType: AndroidAudioAttributesUsageType.media,
        androidAudioAttributesContentType: AndroidAudioAttributesContentType.music,
        forceHandleAudioRouting: false,
      );
      // The native playout module reads both attributes only at construction.
      /* 6.59.79 «صوتي يرجعلي من مايك الثاني لمن ينزع السماعة»: بالهواتف
       * اللي بيها إلغاء صدى بالعتاد، WebRTC يطفّي إلغاء الصدى البرمجي ويعتمد
       * على العتاد — والعتاد ما يشتغل ويا تشغيل «وسائط» (صوت الغرفة عندنا)،
       * فالصدى يفلت. هسه نطفّي العتاد ونخلي إلغاء الصدى البرمجي (AEC3) هو
       * اللي يشتغل دائماً: يعرف صوت الغرفة بالضبط لأنه هو اللي يشغّله،
       * فيشيله من المايك بكل الهواتف. (بالآيفون ما نلمسه.) */
      await WebRTC.initialize(options: {
        if (softwareVideo) ...softwareVideoOptions,
        'androidAudioConfiguration': audio.toMap(),
        'bypassVoiceProcessing': true,
      });
      await Helper.setAndroidAudioConfiguration(audio);
    } catch (error) {
      debugPrint('Android WebRTC audio setup: $error');
    }
  }

  /// ترتيب الترميزات اللي يجربها المشاهد إذا ما وصلته صورة:
  /// 0 = الافتراضي (VP8)، 1 = H264 (عتاد عند المرسل)، 2 = VP9 (برمجي).
  static const List<String> watchCodecLadder = ['', 'H264', 'VP9'];

  /// يقدّم ترميز فيديو (VP8/VP9/H264) بسطر `m=video` بعرض الـSDP. المرسل
  /// (اللي يجاوب) يلتزم بترتيب العرض، فهذا يحدد الترميز اللي يرمّز بيه.
  /// إذا الترميز مو موجود بالعرض يرجع الـSDP بلا تغيير.
  static String preferVideoCodec(String sdp, String codec) {
    final wanted = codec.trim().toUpperCase();
    if (wanted.isEmpty || sdp.isEmpty) return sdp;
    final eol = sdp.contains('\r\n') ? '\r\n' : '\n';
    final lines = sdp.split(eol);
    final start = lines.indexWhere((line) => line.startsWith('m=video '));
    if (start < 0) return sdp;
    var end = lines.length;
    for (var i = start + 1; i < lines.length; i++) {
      if (lines[i].startsWith('m=')) {
        end = i;
        break;
      }
    }
    final rtpmap = RegExp(r'^a=rtpmap:(\d+) ([A-Za-z0-9_.-]+)/');
    final preferred = <String>{};
    for (var i = start + 1; i < end; i++) {
      final match = rtpmap.firstMatch(lines[i]);
      if (match != null && match.group(2)!.toUpperCase() == wanted) {
        preferred.add(match.group(1)!);
      }
    }
    if (preferred.isEmpty) return sdp;
    // إعادة الإرسال (rtx) التابعة للترميز المفضّل تنقدّم وياه.
    final apt = RegExp(r'^a=fmtp:(\d+) apt=(\d+)');
    final companions = <String>{};
    for (var i = start + 1; i < end; i++) {
      final match = apt.firstMatch(lines[i]);
      if (match != null && preferred.contains(match.group(2))) {
        companions.add(match.group(1)!);
      }
    }
    final parts = lines[start].split(' ');
    if (parts.length <= 3) return sdp;
    final types = parts.sublist(3);
    bool front(String type) =>
        preferred.contains(type) || companions.contains(type);
    lines[start] = [
      ...parts.sublist(0, 3),
      ...types.where(front),
      ...types.where((type) => !front(type)),
    ].join(' ');
    return lines.join(eol);
  }
}
