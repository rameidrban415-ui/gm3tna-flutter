List<Map<String, dynamic>> filterProgramLogEntries(
  Iterable<Map<String, dynamic>> entries,
  String query,
) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return entries.toList(growable: false);
  return entries.where((entry) {
    return [
      entry['name'],
      entry['ip'],
      entry['deviceId'],
      entry['byName'],
      entry['by'],
    ].any((value) => (value ?? '').toString().toLowerCase().contains(needle));
  }).toList(growable: false);
}

/// The program log uses login/logout; keep all other recorded events in admin history.
bool isProgramPresenceEntry(Map<String, dynamic> entry) =>
    const {'login', 'logout'}.contains(entry['type']);

List<Map<String, dynamic>> programLogSection(
  Iterable<Map<String, dynamic>> entries, {
  required bool administrative,
}) => entries.where((entry) =>
    isProgramPresenceEntry(entry) != administrative).toList(growable: false);

/// Older servers may not provide authoritative protected-target metadata.
/// In that case do not offer destructive actions from historical records.
bool isSafeProgramBanTarget(Map<String, dynamic> entry) {
  final rank = entry['rank'] ?? entry['role'] ?? entry['rankNum'];
  return isProgramPresenceEntry(entry) &&
      (entry['deviceId'] ?? '').toString().trim().isNotEmpty &&
      entry['protectedTarget'] != true &&
      entry['isAppOwner'] != true && entry['isSupport'] != true &&
      entry['support'] != true &&
      (rank is num ? rank >= 0 && rank < 8 : entry['protectedTarget'] == false);
}
