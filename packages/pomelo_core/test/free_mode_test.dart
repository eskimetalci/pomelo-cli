import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

/// The Free timer mode, on a real event bus.
void main() {
  late TimerEventBus bus;
  late CountdownCubit cubit;
  late List<TimerEvent> events;

  const free = CountdownConfig(mode: TimerMode.free);

  setUp(() {
    bus = TimerEventBus();
    events = [];
    bus.events.listen(events.add);
    cubit = CountdownCubit(eventBus: bus)..updateConfig(free);
  });

  tearDown(() => cubit.close());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('a free session counts up from zero, up to the 8-hour cap', () async {
    cubit.startFocus();
    await settle();

    expect(cubit.state.isRunning, isTrue);
    expect(cubit.state.elapsedSeconds, inInclusiveRange(0, 1));
    final started = events.whereType<TimerPhaseStarted>().single;
    expect(started.duration, const Duration(seconds: kFreeSessionCapSeconds));
    expect(started.isFree, isTrue);
  });

  test('the start carries the reminder, for its notification', () async {
    cubit
      ..updateConfig(free.copyWith(freeReminderMinutes: 45))
      ..startFocus();
    await settle();

    expect(
      events.whereType<TimerPhaseStarted>().single.freeReminderMinutes,
      45,
    );
  });

  test(
    'Stop ends a free session and reports what is left of the cap',
    () async {
      cubit
        ..startFocus()
        ..stop();
      await settle();

      expect(cubit.state.isIdle, isTrue);
      final completed = events.whereType<TimerPhaseCompleted>().single;
      expect(completed.endedEarly, isTrue);
      expect(completed.completedPhase, TimerPhase.focus);
      expect(
        completed.remainingSeconds,
        inInclusiveRange(kFreeSessionCapSeconds - 1, kFreeSessionCapSeconds),
      );
      // Cancels the cap notification and the saved session.
      expect(events.last, isA<TimerStopped>());
    },
  );

  test('Stop on a paused free session reports the paused time', () async {
    cubit.restoreFreeSession(
      endTime: DateTime.now().add(const Duration(hours: 7)),
      sessionId: 's1',
      pausedRemainingSeconds: kFreeSessionCapSeconds - 2700,
    );
    expect(cubit.state.isPaused, isTrue);
    expect(cubit.state.elapsedSeconds, 2700);

    cubit.stop();
    await settle();

    final completed = events.whereType<TimerPhaseCompleted>().single;
    expect(completed.remainingSeconds, kFreeSessionCapSeconds - 2700);
  });

  test('a free session restored as running keeps counting from its start', () {
    final endTime = DateTime.now().add(
      const Duration(seconds: kFreeSessionCapSeconds - 600),
    );
    cubit.restoreFreeSession(endTime: endTime, sessionId: 's1');

    expect(cubit.state.isRunning, isTrue);
    expect(cubit.state.config.isFree, isTrue);
    expect(cubit.state.elapsedSeconds, inInclusiveRange(599, 601));
  });

  test(
    'reaching the cap logs and goes back to idle, never to a break',
    () async {
      cubit.updateConfig(free.copyWith(autoStartBreak: true));
      cubit.restoreFreeSession(
        endTime: DateTime.now().subtract(const Duration(seconds: 1)),
        sessionId: 's1',
      );
      cubit.checkExpiredOnResume();
      await settle();

      expect(cubit.state.isIdle, isTrue);
      final completed = events.whereType<TimerPhaseCompleted>().single;
      expect(completed.endedEarly, isFalse);
      expect(events.whereType<TimerPhaseStarted>(), isEmpty);
    },
  );

  test('a running session keeps its mode when the setting changes', () {
    cubit.startFocus();
    cubit.updateConfig(const CountdownConfig());
    expect(cubit.state.config.isFree, isTrue);

    cubit.stop();
    cubit.updateConfig(const CountdownConfig());
    expect(cubit.state.config.isFree, isFalse);
  });

  test('a resume is marked as one', () async {
    cubit
      ..startFocus()
      ..pause()
      ..resume();
    await settle();

    final starts = events.whereType<TimerPhaseStarted>().toList();
    expect(starts.map((e) => e.isResume), [false, true]);
  });
}
