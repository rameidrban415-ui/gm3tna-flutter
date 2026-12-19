import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/panel_room_selection.dart';

void main() {
  test(
    'active panel accounts can be reused across multiple room creations',
    () {
      final accounts = <Map<String, dynamic>>[
        {
          'rank': 'panel',
          'panelId': 9,
          'pendingAssignment': true,
          'enabled': true,
          'active': true,
        },
        {
          'rank': 'panel',
          'panelId': 4,
          'pendingAssignment': true,
          'enabled': true,
          'active': true,
        },
        {
          'rank': 'panel',
          'panelId': 5,
          'pendingAssignment': false,
          'roomCount': 3,
          'enabled': true,
          'active': true,
        },
        {
          'rank': 'panel',
          'panelId': 5,
          'pendingAssignment': false,
          'roomCount': 3,
          'enabled': true,
          'active': true,
        },
        {
          'rank': 'panel',
          'panelId': 6,
          'pendingAssignment': true,
          'enabled': false,
          'active': false,
        },
        {
          'rank': 'support',
          'panelId': 7,
          'pendingAssignment': true,
          'enabled': true,
          'active': true,
        },
      ];

      final selected = assignablePanelAccounts(accounts);
      expect(selected.map(panelIdOf), [4, 5, 9]);
    },
  );
}
