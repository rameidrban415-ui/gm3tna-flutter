import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/dm_chat.dart';
import 'package:rooh_voice/voice_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadIgnoredRoomMembers();
  });

  test('ignore stores both member and device IDs and can be undone', () async {
    final member = Member.fromJson(<String, dynamic>{
      'id': 'member-1',
      'deviceId': 'device-1',
      'name': 'Test user',
    });

    expect(isRoomMemberIgnored(member), isFalse);
    expect(await toggleRoomMemberIgnored(member), isTrue);
    expect(isRoomMemberIgnored(member), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('rooh.room.ignored_members'),
      containsAll(<String>['member-1', 'device-1']),
    );

    await loadIgnoredRoomMembers();
    expect(isRoomMemberIgnored(member), isTrue);
    expect(await toggleRoomMemberIgnored(member), isFalse);
    expect(isRoomMemberIgnored(member), isFalse);
  });
}
