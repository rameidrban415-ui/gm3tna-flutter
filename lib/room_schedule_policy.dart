/// Local-calendar date helpers for room schedules.
/// The selected start date begins at local midnight; the selected end date is
/// represented as the exclusive midnight after the last included local day.
bool isSameLocalCalendarDate(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

int roomStartEpochMillisForDate(DateTime selectedDate) => DateTime(
  selectedDate.year,
  selectedDate.month,
  selectedDate.day,
).millisecondsSinceEpoch;

int roomExclusiveEndEpochMillisForDate(DateTime lastIncludedDate) => DateTime(
  lastIncludedDate.year,
  lastIncludedDate.month,
  lastIncludedDate.day + 1,
).millisecondsSinceEpoch;

/// Convert an exclusive end timestamp back to the inclusive calendar date for
/// human-readable labels. One millisecond before next midnight is still the
/// final day selected by the support operator.
int roomInclusiveEndLabelEpochMillis(int exclusiveEndEpochMillis) =>
    exclusiveEndEpochMillis > 0 ? exclusiveEndEpochMillis - 1 : 0;
