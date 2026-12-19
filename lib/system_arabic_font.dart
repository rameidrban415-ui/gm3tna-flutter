import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/* ═══════════ خط العربي نفس التطبيقات العادية (مثل المرجع) ═══════════
 *
 * المستخدم: «سويلي الخط نفس هذا مال العام … ومن اكبره هيج».
 *
 * السبب: فلاتر بأندرويد يرسم العربي بنسخة «elegant» من خط النظام، أما
 * التطبيقات العادية (والمرجع) تستعمل نسخة الواجهة «compact». بهواتف
 * سامسونگ وغيرها النسختين خطين مختلفين — فالكلام يطلع بشكل ثاني.
 *
 * الحل: نسأل النظام عن ملف الخط اللي يرسم العربي بالتطبيقات العادية (عادي
 * وعريض)، ونحمّله بالبرنامج كخط احتياطي للعربي. اللاتيني يبقى نفسه.
 * بلا أي ملف من برّه — نفس خط الهاتف نفسه.
 */
class SystemArabicFont {
  SystemArabicFont._();

  static const String family = 'RoohSystemArabic';
  static const MethodChannel _channel = MethodChannel('rooh/keepalive');

  static bool _loaded = false;
  static bool _hasBold = false;

  /// انحمّل خط النظام العربي؟
  static bool get loaded => _loaded;

  /// الهاتف بيه وزن عريض حقيقي للعربي (فما نحتاج العريض الصناعي).
  static bool get hasBold => _hasBold;

  /// قائمة الخطوط الاحتياطية للثيم (فارغة إذا ما انحمّل).
  static List<String> get fallback =>
      _loaded ? const <String>[family] : const <String>[];

  static Future<void> load() async {
    if (_loaded || kIsWeb) return;
    try {
      if (!Platform.isAndroid) return;
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('systemArabicFont')
          .timeout(const Duration(seconds: 2));
      if (raw == null) return;
      final regular = '${raw['regular'] ?? ''}'.trim();
      final bold = '${raw['bold'] ?? ''}'.trim();
      final regularIndex = (raw['regularIndex'] as num?)?.toInt() ?? 0;
      final boldIndex = (raw['boldIndex'] as num?)?.toInt() ?? 0;
      // ملف مجموعة خطوط (ttc) بوجه غير الأول ما نكدر نختاره — نتركه.
      if (regular.isEmpty || regularIndex != 0) return;
      final regularBytes = await _read(regular);
      if (regularBytes == null) return;
      final loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(regularBytes));
      var boldLoaded = false;
      if (bold.isNotEmpty && bold != regular && boldIndex == 0) {
        final boldBytes = await _read(bold);
        if (boldBytes != null) {
          loader.addFont(Future<ByteData>.value(boldBytes));
          boldLoaded = true;
        }
      }
      await loader.load().timeout(const Duration(seconds: 3));
      _hasBold = boldLoaded;
      _loaded = true;
    } catch (_) {
      // ما نوقف التطبيق: يبقى على خط فلاتر الافتراضي.
    }
  }

  static Future<ByteData?> _read(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.length < 1024) return null;
      return ByteData.sublistView(bytes);
    } catch (_) {
      return null;
    }
  }
}
