List<Map<String, dynamic>> assignablePanelAccounts(
  Iterable<Map<String, dynamic>> accounts,
) {
  final seen = <int>{};
  final eligible = accounts.where((account) {
    final panelId = account['panelId'];
    final id = panelId is num ? panelId.toInt() : int.tryParse('$panelId') ?? 0;
    return account['rank'] == 'panel' &&
        account['enabled'] != false &&
        account['active'] == true &&
        id >= 2 &&
        seen.add(id);
  }).toList();
  eligible.sort((a, b) {
    final aId = a['panelId'] is num
        ? (a['panelId'] as num).toInt()
        : int.tryParse('${a['panelId']}') ?? 0;
    final bId = b['panelId'] is num
        ? (b['panelId'] as num).toInt()
        : int.tryParse('${b['panelId']}') ?? 0;
    return aId.compareTo(bId);
  });
  return eligible;
}

int? panelIdOf(Map<String, dynamic> account) {
  final raw = account['panelId'];
  final value = raw is num ? raw.toInt() : int.tryParse('$raw');
  return value != null && value >= 2 ? value : null;
}
