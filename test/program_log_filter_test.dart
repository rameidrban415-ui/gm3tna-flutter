// CI verification trigger for the isolated GM3TNA test branch.
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/program_log_filter.dart';

void main() {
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
