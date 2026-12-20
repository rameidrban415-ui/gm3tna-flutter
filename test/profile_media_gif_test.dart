import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/voice_client.dart';

void main() {
  test('GIF profile pictures and profile banners upload with image/gif MIME', () {
    expect(VoiceClient.imageMimeOf('GIF87a'.codeUnits), 'image/gif');
    expect(VoiceClient.imageMimeOf('GIF89a'.codeUnits), 'image/gif');
  });
}
