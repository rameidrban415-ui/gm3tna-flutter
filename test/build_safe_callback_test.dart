import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/build_safe_callback.dart';

void main() {
  testWidgets('build notifications are coalesced until after build', (tester) async {
    final updates = BuildSafeCallback();
    var builds = 0;
    var changes = 0;
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
      builds++;
      if (changes == 0) {
        void update() => setState(() => changes++);
        updates.run(update);
        updates.run(update);
        expect(changes, 0);
      }
      return const SizedBox();
    }));
    expect(tester.takeException(), isNull);
    expect(changes, 1);
    await tester.pump();
    expect(builds, 2);
    expect(tester.takeException(), isNull);
    updates.dispose();
  });

  testWidgets('dispose cancels a pending UI callback', (tester) async {
    final updates = BuildSafeCallback();
    var called = false;
    await tester.pumpWidget(Builder(builder: (_) {
      updates.run(() => called = true);
      updates.dispose();
      return const SizedBox();
    }));
    expect(called, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications outside build run immediately', (tester) async {
    final updates = BuildSafeCallback();
    var called = false;
    updates.run(() => called = true);
    expect(called, isTrue);
    updates.dispose();
  });

  testWidgets('a burst outside build is merged into one callback', (
    tester,
  ) async {
    final updates = BuildSafeCallback(
      coalesceWindow: const Duration(milliseconds: 16),
    );
    var calls = 0;
    for (var i = 0; i < 25; i++) {
      updates.run(() => calls++);
    }
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 20));
    expect(calls, 1);
    updates.run(() => calls++);
    await tester.pump(const Duration(milliseconds: 20));
    expect(calls, 2);
    updates.dispose();
  });
}
