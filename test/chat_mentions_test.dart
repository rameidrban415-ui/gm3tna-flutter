import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/voice_client.dart';

void main() {
  test('ChatMessage keeps unique mentioned device ids from the server', () {
    final message = ChatMessage.fromJson({
      'id': 'm1',
      'text': 'هلا @علي',
      'mentions': ['device-a', 'device-a', 'device-b'],
    });

    expect(message.mentions, ['device-a', 'device-b']);
  });

  test('older messages without mention metadata remain compatible', () {
    final message = ChatMessage.fromJson({'id': 'old', 'text': 'هلا'});

    expect(message.mentions, isEmpty);
  });
}
