import 'dart:convert';

const Duration roomListCacheMaxAge = Duration(hours: 12);

/// Namespaces room-list cache by both backend host and country category.
String roomListCacheKey(String serverBase, String country) {
  final server = serverBase.trim().replaceAll(RegExp(r'/+$'), '').toLowerCase();
  final category = country.trim().toUpperCase();
  final encoded = base64Url
      .encode(utf8.encode('$server|$category'))
      .replaceAll('=', '');
  return 'rooh.room-list.v1.$encoded';
}

bool roomListCacheIsFresh(int savedAtMs, int nowMs) =>
    savedAtMs > 0 &&
    nowMs >= savedAtMs &&
    nowMs - savedAtMs <= roomListCacheMaxAge.inMilliseconds;
