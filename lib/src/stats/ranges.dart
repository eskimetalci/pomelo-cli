import '../errors.dart';

/// The ranges stats can cover.
const ranges = ['today', 'week', 'month'];

/// The start of a range, from [now].
DateTime rangeStart(String range, DateTime now) => switch (range) {
  'today' => DateTime(now.year, now.month, now.day),
  'week' => DateTime(now.year, now.month, now.day - 7, now.hour, now.minute),
  'month' => DateTime(now.year, now.month, now.day - 30, now.hour, now.minute),
  _ => throw PomeloException(
    'unknown range "$range" (expected today, week, or month)',
  ),
};
