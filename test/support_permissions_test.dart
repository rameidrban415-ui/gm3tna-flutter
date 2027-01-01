import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/support_permissions.dart';

void main() {
  test('new support accounts get no privileges by default', () {
    final permissions = normalizeSupportPermissions(null, defaultValue: false);
    expect(permissions.values.every((value) => !value), isTrue);
  });

  test('legacy accounts without a map retain old permissions', () {
    final permissions = normalizeSupportPermissions(null, defaultValue: true);
    expect(permissions.values.every((value) => value), isTrue);
  });

  test('partial server permission maps do not grant missing access', () {
    final permissions = normalizeSupportPermissions({'viewLogs': true}, defaultValue: false);
    expect(permissions['viewLogs'], isTrue);
    expect(permissions['manageSupportTeam'], isFalse);
    expect(permissions['addSupport'], isFalse);
  });

  test('explicit account permissions are normalized and unknown keys ignored', () {
    final permissions = normalizeSupportPermissions(
      {'serverBan': true, 'viewLogs': false, 'unknown': true},
      defaultValue: false,
    );
    expect(permissions['serverBan'], isTrue);
    expect(permissions['viewLogs'], isFalse);
    expect(permissions['manageRooms'], isFalse);
    expect(permissions.containsKey('unknown'), isFalse);
  });
}
