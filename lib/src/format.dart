import 'package:pomelo_core/pomelo_core.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// Time left in a phase: `24:59`, and minutes past an hour as `90:00`.
String formatCountdown(Duration time) {
  final seconds = time.isNegative ? 0 : time.inSeconds;
  return '${_two(seconds ~/ 60)}:${_two(seconds % 60)}';
}

/// A free session's time so far: `0:00`, then `1:00:00` from an hour.
String formatElapsed(Duration time) {
  final seconds = time.isNegative ? 0 : time.inSeconds;
  final (h, m, s) = (seconds ~/ 3600, seconds % 3600 ~/ 60, seconds % 60);
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '$m:${_two(s)}';
}

/// Whole minutes in words: `45 minutes`, `1 hour`, `1 hour 30 minutes`.
String formatMinutes(Duration time) {
  String count(int n, String unit) => n == 1 ? '$n $unit' : '$n ${unit}s';
  final (h, m) = (time.inHours, time.inMinutes % 60);
  return [
    if (h > 0) count(h, 'hour'),
    if (m > 0 || h == 0) count(m, 'minute'),
  ].join(' ');
}

/// How long ago something was: `just now`, `5 min ago`, `3 h ago`,
/// `2 days ago`.
String formatAgo(Duration time) => switch (time) {
  Duration(inMinutes: < 1) => 'just now',
  Duration(inHours: < 1) => '${time.inMinutes} min ago',
  Duration(inDays: < 1) => '${time.inHours} h ago',
  Duration(inDays: 1) => 'yesterday',
  _ => '${time.inDays} days ago',
};

/// A total of logged time: `1h 05m`, `42m`, or `35s` under a minute.
String formatTotal(int seconds) {
  final (h, m) = (seconds ~/ 3600, seconds % 3600 ~/ 60);
  if (h > 0) return '${h}h ${_two(m)}m';
  return m > 0 ? '${m}m' : '${seconds}s';
}

String phaseLabel(TimerPhase phase) => switch (phase) {
  TimerPhase.focus => 'Focus',
  TimerPhase.shortBreak => 'Short Break',
  TimerPhase.longBreak => 'Long Break',
};
