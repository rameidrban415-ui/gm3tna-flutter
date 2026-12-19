import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_schedule_policy.dart';

void main() {
  test('same local calendar day is treated as an immediate start date', () {
    final selected = DateTime(2026, 10, 25, 0, 0);
    final submitted = DateTime(2026, 10, 25, 13, 5);
    expect(isSameLocalCalendarDate(selected, submitted), isTrue);
    expect(isSameLocalCalendarDate(selected, DateTime(2026, 10, 26)), isFalse);
  });

  test('room start is local midnight on the selected date', () {
    final selected = DateTime(2026, 10, 25, 17, 42);
    final start = DateTime.fromMillisecondsSinceEpoch(
      roomStartEpochMillisForDate(selected),
    );
    expect(start.year, selected.year);
    expect(start.month, selected.month);
    expect(start.day, selected.day);
    expect(start.hour, 0);
    expect(start.minute, 0);
  });

  test('end timestamp is exclusive midnight after the last included date', () {
    final lastDate = DateTime(2026, 10, 31, 18);
    final end = DateTime.fromMillisecondsSinceEpoch(
      roomExclusiveEndEpochMillisForDate(lastDate),
    );
    expect(end, DateTime(2026, 11, 1));
    final inclusiveLabel = DateTime.fromMillisecondsSinceEpoch(
      roomInclusiveEndLabelEpochMillis(end.millisecondsSinceEpoch),
    );
    expect(inclusiveLabel.year, 2026);
    expect(inclusiveLabel.month, 10);
    expect(inclusiveLabel.day, 31);
  });

  test('exclusive end handles year rollover', () {
    final end = DateTime.fromMillisecondsSinceEpoch(
      roomExclusiveEndEpochMillisForDate(DateTime(2026, 12, 31)),
    );
    expect(end, DateTime(2027, 1, 1));
  });
}
