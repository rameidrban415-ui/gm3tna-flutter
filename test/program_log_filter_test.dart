import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/program_log_filter.dart';

void main() {
  test('presence and administrator events are kept separate', () {
    final entries = <Map<String, dynamic>>[
      {'type': 'login', 'name': 'guest'},
      {'type': 'server-ban', 'byName': 'admin'},
      {'type': 'logout', 'name': 'guest'},
      {'type': 'support-team-edit', 'name': 'staff'},
    ];
    expect(programLogSection(entries, administrative: false), [entries[0], entries[2]]);
    expect(programLogSection(entries, administrative: true), [entries[1], entries[3]]);
    expect(filterProgramLogEntries(entries, 'ADMIN'), [entries[1]]);
  });

  test('protected and unknown program-log targets cannot be banned', () {
    final entry = <String, dynamic>{'type': 'login', 'deviceId': 'user-device'};
    expect(isSafeProgramBanTarget(entry), isFalse);
    expect(isSafeProgramBanTarget({...entry, 'protectedTarget': false}), isTrue);
    expect(isSafeProgramBanTarget({...entry, 'rank': 8, 'protectedTarget': false}), isFalse);
    expect(isSafeProgramBanTarget({...entry, 'isAppOwner': true, 'rank': 1}), isFalse);
    expect(isSafeProgramBanTarget({...entry, 'rank': 1, 'protectedTarget': true}), isFalse);
  });
  test('filters program logs by username, IP and device ID', () {
    final entries = <Map<String, dynamic>>[
      {'name': 'Thaer', 'ip': '203.0.113.7', 'deviceId': 'device-aaa'},
      {'name': 'Guest', 'ip': '198.51.100.4', 'deviceId': 'device-bbb'},
      {'name': 'Another Guest', 'ip': '203.0.113.7', 'deviceId': 'device-ccc'},
    ];

    expect(filterProgramLogEntries(entries, 'thaer'), [entries[0]]);
    expect(filterProgramLogEntries(entries, '198.51'), [entries[1]]);
    expect(filterProgramLogEntries(entries, 'CCC'), [entries[2]]);
    expect(filterProgramLogEntries(entries, '  '), entries);
    expect(filterProgramLogEntries(entries, 'not-found'), isEmpty);
  });
}
