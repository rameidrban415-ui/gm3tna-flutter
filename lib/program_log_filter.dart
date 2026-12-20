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
    ].any((value) => (value ?? '').toString().toLowerCase().contains(needle));
  }).toList(growable: false);
}
