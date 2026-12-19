import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/voice_client.dart';

void main() {
  test('server connection failures use clear Arabic message', () {
    expect(noServerConnectionMessage, 'لا يوجد اتصال بالسيرفر');
  });
}
