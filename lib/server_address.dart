import 'package:shared_preferences/shared_preferences.dart';

/// عنوان السيرفر المحفوظ من داخل التطبيق (المزيد ← عنوان السيرفر).
/// إذا مو فارغ يتقدم على العنوان المبني داخل الـAPK.
String runtimeServerUrl = '';

const String _serverAddressKey = 'rooh.serverUrl';

Future<void> loadServerAddress() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    var saved = prefs.getString(_serverAddressKey) ?? '';
    // v6.59.61: السيرفر انتقل من 207.180.239.64 إلى 77.216.161.242 — العنوان
    // القديم المحفوظ يتحول تلقائياً.
    if (saved.contains('207.180.239.64')) {
      saved = saved.replaceAll('207.180.239.64', '77.216.161.242');
      await prefs.setString(_serverAddressKey, saved);
    }
    // v6.59.64: صار عندنا دومين api.roohvoice.xyz (شهادة https عادية) —
    // العنوان المحفوظ بالـIP (wss بلا منفذ) يتحول للدومين.
    final old = Uri.tryParse(normalizeServerAddress(saved));
    if (old != null &&
        old.host == '77.216.161.242' &&
        old.scheme == 'wss' &&
        !old.hasPort) {
      saved = 'wss://api.roohvoice.xyz/ws';
      await prefs.setString(_serverAddressKey, saved);
    }
    runtimeServerUrl = normalizeServerAddress(saved);
  } catch (_) {}
}

Future<void> saveServerAddress(String raw) async {
  final normalized = normalizeServerAddress(raw);
  runtimeServerUrl = normalized;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove(_serverAddressKey);
    } else {
      await prefs.setString(_serverAddressKey, normalized);
    }
  } catch (_) {}
}

/// يحوّل اللي يكتبه المستخدم إلى عنوان WebSocket كامل:
/// `192.168.0.189` → `ws://192.168.0.189:8080/ws`
/// `77.216.161.242:9000` → `ws://77.216.161.242:9000/ws`
/// `https://chat.example.com` → `wss://chat.example.com/ws`
/// يرجّع '' إذا النص فارغ أو غير صالح.
String normalizeServerAddress(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';
  final lower = value.toLowerCase();
  var secure = false;
  var explicitScheme = false;
  for (final (prefix, isSecure) in const [
    ('wss://', true),
    ('https://', true),
    ('ws://', false),
    ('http://', false),
  ]) {
    if (lower.startsWith(prefix)) {
      secure = isSecure;
      explicitScheme = true;
      value = value.substring(prefix.length);
      break;
    }
  }
  final slash = value.indexOf('/');
  final hostPort = (slash < 0 ? value : value.substring(0, slash)).trim();
  if (hostPort.isEmpty || hostPort.contains(' ')) return '';
  final hasPort = RegExp(r':\d{1,5}$').hasMatch(hostPort);
  // بدون منفذ وبدون https: المنفذ الافتراضي للسيرفر 8080.
  final authority = hasPort || secure || (explicitScheme && secure)
      ? hostPort
      : '$hostPort:8080';
  final uri = Uri.tryParse('${secure ? 'wss' : 'ws'}://$authority/ws');
  if (uri == null || uri.host.isEmpty) return '';
  return uri.toString();
}
