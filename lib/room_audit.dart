const Set<String> _roomPresenceLogTypes = {'join', 'leave', 'disconnect'};

bool isRoomModeratorAuditEntry(Map<String, dynamic> entry) {
  final type = (entry['type'] ?? entry['kind'] ?? '').toString();
  final action = (entry['auditAction'] ?? '').toString();
  final scope = (entry['scope'] ?? 'room').toString();

  switch (type) {
    case 'account':
      // v6.59.61 «تعديل على لون شخص» هم بالتقارير.
      if (action == 'create' || action == 'delete' || action == 'update') {
        return true;
      }
      if (action.isNotEmpty) return false;
      // Keep compatible with older persisted account-add/delete records.
      final text = (entry['text'] ?? '').toString();
      return text.contains('أضاف حساب') || text.contains('حذف حساب');
    // v6.59.61 «وقفت او فكيت ايقاف شخص»: الإيقاف وفكّه من داخل الغرفة.
    case 'stop':
      return action == 'stop';
    case 'unstop':
      return action == 'unstop';
    case 'ban':
      return scope != 'server' && (action.isEmpty || action == 'room-ban');
    case 'unban':
      return scope != 'server' && (action.isEmpty || action == 'room-unban');
    case 'settings':
      return action.isEmpty || action == 'settings' || action == 'room-colors';
    case 'style':
      return action.isEmpty || action == 'style' || action == 'room-colors';
    default:
      return false;
  }
}

bool isRoomPresenceLogEntry(Map<String, dynamic> entry) {
  final type = (entry['type'] ?? entry['kind'] ?? '').toString();
  return _roomPresenceLogTypes.contains(type);
}
