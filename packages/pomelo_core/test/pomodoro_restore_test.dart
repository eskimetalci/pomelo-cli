import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

/// A Pomodoro focus round the app was killed in the middle of.
void main() {
  late TimerEventBus bus;
  late CountdownCubit cubit;
  late List<TimerEvent> events;

  setUp(() {
    bus = TimerEventBus();
    events = [];
    bus.events.listen(events.add);
    cubit = CountdownCubit(eventBus: bus);
  });

  tearDown(() => cubit.close());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('a running round comes back running with the time left', () async {
    cubit.restorePomodoroRound(
      endTime: DateTime.now().add(const Duration(minutes: 10)),
      sessionId: 's1',
    );
    await settle();

    expect(cubit.state.isRunning, isTrue);
    expect(cubit.state.config.isFree, isFalse);
    expect(cubit.state.remainingSeconds, inInclusiveRange(599, 600));
    expect(cubit.sessionId, 's1');
    expect(
      cubit.sessionStartTime,
      isNotNull,
      reason: 'the round counts from its real start',
    );
    expect(events, isEmpty, reason: 'its notification is still scheduled');
  });

  test('a paused round comes back paused with the time left', () {
    cubit.restorePomodoroRound(
      endTime: DateTime.now().add(const Duration(minutes: 10)),
      sessionId: 's1',
      pausedRemainingSeconds: 420,
    );

    expect(cubit.state.isPaused, isTrue);
    expect(cubit.state.remainingSeconds, 420);
  });

  test('the cycle position comes from the sessions done today', () {
    cubit.restoreDailyCyclePosition(2);
    cubit.restorePomodoroRound(
      endTime: DateTime.now().add(const Duration(minutes: 10)),
      sessionId: 's1',
    );

    // Two of four done: this is the third, so two rounds remain.
    expect(cubit.state.mapOrNull(running: (s) => s.remainingFocusCycles), 2);
  });

  test('a restored round runs out like any other', () async {
    cubit.restorePomodoroRound(
      endTime: DateTime.now().subtract(const Duration(seconds: 1)),
      sessionId: 's1',
    );
    cubit.checkExpiredOnResume();
    await settle();

    expect(cubit.state.isCompleted, isTrue);
    final done = events.whereType<TimerPhaseCompleted>().single;
    expect(done.completedPhase, TimerPhase.focus);
    expect(done.endedEarly, isFalse);
  });

  test('a restored paused round resumes for what was left', () async {
    cubit.restorePomodoroRound(
      endTime: DateTime.now().add(const Duration(minutes: 10)),
      sessionId: 's1',
      pausedRemainingSeconds: 420,
    );
    cubit.resume();
    await settle();

    expect(cubit.state.isRunning, isTrue);
    expect(cubit.state.remainingSeconds, inInclusiveRange(419, 420));
    final started = events.whereType<TimerPhaseStarted>().single;
    expect(started.isResume, isTrue);
    expect(started.sessionId, 's1');
  });

  test('does nothing unless the timer is idle', () {
    cubit.startFocus();
    final before = cubit.state;
    cubit.restorePomodoroRound(
      endTime: DateTime.now().add(const Duration(minutes: 1)),
      sessionId: 'other',
    );

    expect(cubit.state, before);
  });

  test('a round restored in Free mode settings still runs as Pomodoro', () {
    cubit.updateConfig(const CountdownConfig(mode: TimerMode.free));
    cubit.restorePomodoroRound(
      endTime: DateTime.now().add(const Duration(minutes: 10)),
      sessionId: 's1',
    );

    expect(cubit.state.config.isFree, isFalse);
  });
}
