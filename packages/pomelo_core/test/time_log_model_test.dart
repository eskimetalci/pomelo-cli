import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

void main() {
  final log = TimeLogModel(
    id: '1',
    taskId: 'task',
    sessionId: 'session',
    startedAt: DateTime.utc(2026, 1, 1, 9),
    endedAt: DateTime.utc(2026, 1, 1, 9, 25),
  );

  test('its duration comes from its start and end', () {
    expect(log.durationSeconds, 25 * 60);
  });

  test('survives JSON', () {
    expect(TimeLogModel.fromJson(log.toJson()), log);
  });
}
