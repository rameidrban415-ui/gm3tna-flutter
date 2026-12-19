import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/voice_client.dart';

void main() {
  group('VoiceClient room permissions', () {
    late VoiceClient client;

    setUp(() {
      client = VoiceClient(serverUrl: 'ws://127.0.0.1:1');
    });

    tearDown(() {
      client.dispose();
    });

    test('explicit false permission overrides legacy rank fallback', () {
      client.myRoomPermissions = <String, bool>{'settings': false};

      expect(client.roomPermission('settings', legacyFallback: true), isFalse);
    });

    test('explicit true permission is available to the account', () {
      client.myRoomPermissions = <String, bool>{'accounts': true};

      expect(client.roomPermission('accounts', legacyFallback: false), isTrue);
    });

    test('old accounts without a saved permission map keep their fallback', () {
      client.myRoomPermissions = <String, bool>{};

      expect(client.roomPermission('logs', legacyFallback: true), isTrue);
      expect(client.roomPermission('logs', legacyFallback: false), isFalse);
    });
  });
}
