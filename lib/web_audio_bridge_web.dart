import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('roohWebAudio')
external JSObject? get _roohWebAudio;

class WebAudioBridge {
  WebAudioBridge._();

  static JSObject? get _api {
    try {
      return _roohWebAudio;
    } catch (_) {
      return null;
    }
  }

  /// المنطقة الزمنية للمتصفح (مثل Asia/Baghdad) — للدولة الصحيحة.
  static String timeZoneId() {
    final api = _api;
    if (api == null) return '';
    try {
      final value = api.callMethod<JSString?>('timeZone'.toJS);
      return value?.toDart ?? '';
    } catch (_) {
      return '';
    }
  }

}
