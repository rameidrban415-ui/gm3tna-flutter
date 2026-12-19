import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_audit.dart';

void main() {
  test('moderator reports include only requested room actions', () {
    for (final entry in [
      {'type': 'account', 'auditAction': 'create'},
      {'type': 'account', 'auditAction': 'delete'},
      // v6.59.61: تعديل الحساب والإيقاف وفكّه هم.
      {'type': 'account', 'auditAction': 'update'},
      {'type': 'stop', 'auditAction': 'stop', 'audit': true},
      {'type': 'unstop', 'auditAction': 'unstop', 'audit': true},
      {'type': 'account', 'text': 'أضاف حساب عضو'},
      {'type': 'ban', 'auditAction': 'room-ban', 'targetOffline': true},
      {'type': 'ban'},
      {'type': 'unban', 'auditAction': 'room-unban'},
      {'kind': 'settings', 'auditAction': 'settings'},
      {'kind': 'settings', 'auditAction': 'room-colors'},
      {'kind': 'style'},
    ]) {
      expect(isRoomModeratorAuditEntry(entry), isTrue, reason: '$entry');
    }
  });

  test('moderator reports exclude other actions and server-wide bans', () {
    for (final entry in [
      {'type': 'chat'},
      {'type': 'join'},
      {'type': 'leave'},
      {'type': 'member-report', 'audit': true},
      {'type': 'kick', 'audit': true},
      {'type': 'stop'},
      {'type': 'unstop', 'audit': true},
      {'type': 'mic', 'audit': true},
      {'type': 'camera', 'audit': true},
      {'type': 'moderator-audit', 'audit': true},
      {'type': 'stop', 'auditAction': 'panel-stop', 'audit': true},
      {'type': 'account', 'auditAction': 'free'},
      {'type': 'ban', 'auditAction': 'server-ban', 'scope': 'server'},
      {'type': 'unban', 'auditAction': 'server-unban', 'scope': 'server'},
      {'kind': 'panel', 'text': 'تغيّر اسم الغرفة'},
    ]) {
      expect(isRoomModeratorAuditEntry(entry), isFalse, reason: '$entry');
    }
  });

  test('presence log contains join, leave and network disconnect only', () {
    for (final entry in [
      {'type': 'join'},
      {'type': 'leave'},
      {'type': 'disconnect'},
    ]) {
      expect(isRoomPresenceLogEntry(entry), isTrue, reason: '$entry');
    }
    for (final entry in [
      {'type': 'ban'},
      {'type': 'account'},
      {'type': 'mic'},
      {'type': 'chat'},
    ]) {
      expect(isRoomPresenceLogEntry(entry), isFalse, reason: '$entry');
    }
  });
}
