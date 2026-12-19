import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_list_cache.dart';

void main() {
  test('room-list cache is isolated by server and normalized country', () {
    final iq = roomListCacheKey('https://voice.example', 'iq');
    expect(iq, roomListCacheKey('https://voice.example/', 'IQ'));
    expect(iq, isNot(roomListCacheKey('https://other.example', 'IQ')));
    expect(iq, isNot(roomListCacheKey('https://voice.example', 'US')));
    expect(iq, isNot(roomListCacheKey('https://voice.example', 'FEATURED')));
  });

  test('room-list cache freshness is bounded to twelve hours', () {
    const saved = 1000000;
    expect(roomListCacheIsFresh(saved, saved), isTrue);
    expect(
      roomListCacheIsFresh(saved, saved + roomListCacheMaxAge.inMilliseconds),
      isTrue,
    );
    expect(
      roomListCacheIsFresh(
        saved,
        saved + roomListCacheMaxAge.inMilliseconds + 1,
      ),
      isFalse,
    );
    expect(roomListCacheIsFresh(0, saved), isFalse);
    expect(roomListCacheIsFresh(saved, saved - 1), isFalse);
  });
}
