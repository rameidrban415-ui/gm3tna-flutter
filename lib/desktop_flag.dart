import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;

/// نسخة الحاسبة: برنامج ويندوز/لينكس/ماك، أو نسخة الويب مفتوحة على شاشة
/// حاسبة عريضة (900 أو أكثر وبالعرض). الهاتف (تطبيق أو ويب): false.
final bool roohDesktop = _detectDesktop();

bool _detectDesktop() {
  if (!kIsWeb) {
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }
  try {
    final view = ui.PlatformDispatcher.instance.views.first;
    final width = view.physicalSize.width / view.devicePixelRatio;
    final height = view.physicalSize.height / view.devicePixelRatio;
    return width >= 900 && width > height;
  } catch (_) {
    return false;
  }
}
