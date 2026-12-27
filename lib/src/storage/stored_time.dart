/// [time] as the database keeps it: UTC, to the millisecond, always the same
/// length, so comparing the text compares the times.
String toStoredTime(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
  time.millisecondsSinceEpoch,
  isUtc: true,
).toIso8601String();

/// What the Go version of pomelo wrote, such as
/// `2026-12-27 10:59:40.386069405 +0100 CET m=+0.009988523`.
final _goTime = RegExp(
  r'^(\d{4}-\d\d-\d\d) (\d\d:\d\d:\d\d(?:\.\d+)?) ([+-]\d{4})(?: |$)',
);

/// Reads a time from the database, in either format.
DateTime fromStoredTime(String text) {
  final go = _goTime.firstMatch(text);
  return DateTime.parse(
    go == null ? text : '${go[1]}T${go[2]}${go[3]}',
  ).toUtc();
}
