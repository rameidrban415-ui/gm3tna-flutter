import 'dart:io';

import 'package:flutter/foundation.dart';

/* ═══ سجل الأخطاء بالحاسبة (v6.59.61) ═══
 * «اغلب اجهزة PC البرنامج يعلك ويخرج»: كل خطأ بالبرنامج ينكتب بملف
 * %APPDATA%\RoohVoice\crash.log (ويا سطر البرنامج الأصلي إذا طاح كامل)،
 * حتى نعرف السبب بالضبط بدل التخمين. الهاتف والويب ما يتأثرون. */
class CrashLog {
  CrashLog._();

  static File? _file;

  static String get path => _file?.path ?? '';

  static void init() {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final base =
          Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
      final dir = Directory('$base${Platform.pathSeparator}RoohVoice');
      dir.createSync(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}crash.log');
      if (file.existsSync() && file.lengthSync() > 512 * 1024) {
        file.writeAsStringSync('');
      }
      _file = file;
    } catch (_) {
      _file = null;
    }
  }

  static void write(String kind, Object error, [StackTrace? stack]) {
    final file = _file;
    if (file == null) return;
    try {
      final trace = stack?.toString().split('\n').take(25).join('\n') ?? '';
      file.writeAsStringSync(
        '[${DateTime.now().toIso8601String()}] $kind: $error\n$trace\n\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }
}
