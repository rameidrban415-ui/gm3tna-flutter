import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/music_library.dart';

void main() {
  group('withNowPlayingTrack', () {
    test('adds another member’s active song to the visible library', () {
      final tracks = withNowPlayingTrack(
        const [],
        currentId: 'track-7',
        title: 'أغنية مشتركة',
        by: 'زيد',
        active: true,
      );

      expect(tracks, hasLength(1));
      expect(tracks.single['id'], 'track-7');
      expect(tracks.single['title'], 'أغنية مشتركة');
      expect(tracks.single['by'], 'زيد');
      expect(tracks.single['sharedNowPlaying'], isTrue);
    });

    test('does not duplicate a song already in this member’s library', () {
      final tracks = withNowPlayingTrack(
        const [
          <String, dynamic>{'id': 'track-7', 'title': 'أغنية'},
        ],
        currentId: 'track-7',
        title: 'أغنية',
        by: 'زيد',
        active: true,
      );

      expect(tracks, hasLength(1));
    });

    test('does not expose a stopped song in the visible library', () {
      final tracks = withNowPlayingTrack(
        const [],
        currentId: 'track-7',
        title: 'أغنية',
        by: 'زيد',
        active: false,
      );

      expect(tracks, isEmpty);
    });
  });

  group('adjacentMusicTrackIndex', () {
    const tracks = <Map<String, dynamic>>[
      {'id': 'one'},
      {'id': 'two'},
      {'id': 'three'},
    ];

    test('moves to the next and previous track', () {
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'two', direction: 1),
        2,
      );
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'two', direction: -1),
        0,
      );
    });

    test('wraps from the first and last tracks', () {
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'three', direction: 1),
        0,
      );
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'one', direction: -1),
        2,
      );
    });

    test('selects an end when the active track is not in the library', () {
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'missing', direction: 1),
        0,
      );
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'missing', direction: -1),
        2,
      );
    });

    test('returns -1 for an empty library or zero direction', () {
      expect(
        adjacentMusicTrackIndex(const [], currentId: null, direction: 1),
        -1,
      );
      expect(
        adjacentMusicTrackIndex(tracks, currentId: 'one', direction: 0),
        -1,
      );
    });
  });
}
