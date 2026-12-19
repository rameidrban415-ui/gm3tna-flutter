import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rooh_voice/explore.dart';
import 'package:rooh_voice/voice_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('room favorite metadata and favorite ids stay synchronized', () async {
    const roomId = 'room-qa-1';
    SharedPreferences.setMockInitialValues({
      'rooh.favorites.v2': jsonEncode([
        {
          'id': roomId,
          'name': 'غرفة اختبار',
          'country': 'IQ',
          'countryName': 'العراق',
          'flag': '🇮🇶',
          'count': 2,
        },
      ]),
    });
    final client = VoiceClient(serverUrl: 'ws://127.0.0.1:8080/ws');
    try {
      await client.loadFavorites();
      expect(client.isFavorite(roomId), isTrue);

      await toggleFavoriteRoom(client, {
        'id': roomId,
        'name': 'غرفة اختبار',
        'country': 'IQ',
        'countryName': 'العراق',
        'flag': '🇮🇶',
        'count': 2,
      });
      expect(client.isFavorite(roomId), isFalse);
      expect(await loadFavoriteRooms(), isEmpty);

      await toggleFavoriteRoom(client, {
        'id': roomId,
        'name': 'غرفة اختبار',
        'country': 'IQ',
        'countryName': 'العراق',
        'flag': '🇮🇶',
        'count': 2,
      });
      expect(client.isFavorite(roomId), isTrue);
      final favorites = await loadFavoriteRooms();
      expect(favorites, hasLength(1));
      expect(favorites.single['name'], 'غرفة اختبار');
      expect(favorites.single['countryName'], 'العراق');
    } finally {
      client.dispose();
    }
  });
}
