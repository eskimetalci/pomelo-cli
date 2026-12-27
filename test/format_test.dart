import 'package:pomelo_cli/src/format.dart';
import 'package:test/test.dart';

void main() {
  void check(
    String name,
    String Function(Duration) format,
    Map<Duration, String> cases,
  ) => cases.forEach(
    (time, text) => test('$name $time', () => expect(format(time), text)),
  );

  check('elapsed', formatElapsed, {
    Duration.zero: '0:00',
    const Duration(seconds: 59): '0:59',
    const Duration(minutes: 12, seconds: 5): '12:05',
    const Duration(hours: 1): '1:00:00',
    const Duration(hours: 7, minutes: 59, seconds: 59): '7:59:59',
    const Duration(seconds: -1): '0:00',
  });
  check('minutes', formatMinutes, {
    const Duration(minutes: 1): '1 minute',
    const Duration(minutes: 45): '45 minutes',
    const Duration(minutes: 60): '1 hour',
    const Duration(minutes: 90): '1 hour 30 minutes',
    const Duration(hours: 2): '2 hours',
  });
  check('countdown', formatCountdown, {
    const Duration(minutes: 25): '25:00',
    const Duration(minutes: 90): '90:00',
    const Duration(seconds: 5): '00:05',
  });
  check('total', (time) => formatTotal(time.inSeconds), {
    const Duration(seconds: 35): '35s',
    const Duration(minutes: 42, seconds: 10): '42m',
    const Duration(hours: 1, minutes: 5): '1h 05m',
  });
}
