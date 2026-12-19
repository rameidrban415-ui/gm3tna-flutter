/// Produces the tracks visible in a member's library while keeping each
/// member's uploaded library private, but exposing the room's active track.
List<Map<String, dynamic>> withNowPlayingTrack(
  Iterable<Map<String, dynamic>> tracks, {
  required String? currentId,
  required String title,
  required String by,
  required bool active,
}) {
  final result = tracks.map(Map<String, dynamic>.from).toList();
  final id = (currentId ?? '').trim();
  if (!active || id.isEmpty || result.any((track) => track['id'] == id)) {
    return result;
  }
  result.insert(0, <String, dynamic>{
    'id': id,
    'title': title,
    'by': by,
    'sharedNowPlaying': true,
  });
  return result;
}

/// Returns the wrapped index of the previous/next track, or -1 for an empty
/// library. If the active track is not in the list, forward starts at the
/// first track and backward starts at the last one.
int adjacentMusicTrackIndex(
  Iterable<Map<String, dynamic>> tracks, {
  required String? currentId,
  required int direction,
}) {
  final list = tracks.toList(growable: false);
  if (list.isEmpty || direction == 0) return -1;
  final step = direction < 0 ? -1 : 1;
  final id = (currentId ?? '').trim();
  final currentIndex = list.indexWhere(
    (track) => (track['id'] ?? '').toString() == id,
  );
  if (currentIndex < 0) return step > 0 ? 0 : list.length - 1;
  return (currentIndex + step + list.length) % list.length;
}
