import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/join_error_policy.dart';

void main() {
  test(
    'registered identity errors remain terminal and require registered mode',
    () {
      for (final code in [
        'bad_registered',
        'registered_name_required',
        'bad_permission',
      ]) {
        expect(isTerminalJoinErrorCode(code), isTrue);
        expect(isRegisteredCredentialJoinError(code), isTrue);
      }
    },
  );

  test(
    'room and account errors end the pending join without registered fallback',
    () {
      for (final code in [
        'bad_login',
        'room_closed',
        'room_expired',
        'room_not_started',
        'name_reserved',
        'panel_only',
      ]) {
        expect(isTerminalJoinErrorCode(code), isTrue);
        expect(isRegisteredCredentialJoinError(code), isFalse);
      }
    },
  );

  test('program and room bans are terminal and distinct from credentials', () {
    for (final code in ['server_banned', 'room_banned']) {
      expect(isTerminalJoinErrorCode(code), isTrue);
      expect(isBanJoinErrorCode(code), isTrue);
      expect(isRegisteredCredentialJoinError(code), isFalse);
    }
    expect(isBanJoinErrorCode('unknown_code'), isFalse);
  });

  test('error code matching is case insensitive and trims whitespace', () {
    expect(isTerminalJoinErrorCode(' BAD_REGISTERED '), isTrue);
    expect(isRegisteredCredentialJoinError(' Bad_Permission '), isTrue);
    expect(isTerminalJoinErrorCode('unknown_code'), isFalse);
  });
}
