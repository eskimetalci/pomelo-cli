import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

/// Spending saved rest, on a real event bus.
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

  TimerPhase? phase() =>
      cubit.state.mapOrNull(running: (s) => s.phase, paused: (s) => s.phase);

  test('a break with saved rest runs that much longer', () async {
    cubit.startShortBreak(extraSeconds: 600);
    await settle();
    final started = events.whereType<TimerPhaseStarted>().single;
    expect(started.phase, TimerPhase.shortBreak);
    expect(started.duration, const Duration(minutes: 15));
  });

  test('a long break with saved rest runs that much longer', () async {
    cubit.startLongBreak(extraSeconds: 300);
    await settle();
    expect(
      events.whereType<TimerPhaseStarted>().single.duration,
      const Duration(minutes: 20),
    );
  });

  test('a rest on its own is a break of the saved length', () async {
    cubit.startRest(420);
    await settle();
    final started = events.whereType<TimerPhaseStarted>().single;
    expect(phase(), TimerPhase.shortBreak);
    expect(started.duration, const Duration(minutes: 7));
  });

  test(
    'in free mode a rest counts down, then the timer is free again',
    () async {
      cubit.updateConfig(const CountdownConfig(mode: TimerMode.free));
      cubit.startRest(300);
      await settle();
      expect(cubit.state.config.isFree, isFalse);
      expect(events.whereType<TimerPhaseStarted>().single.isFree, isFalse);

      // Ended early: back to idle, still in free mode.
      cubit.discard();
      await settle();
      expect(cubit.state.isIdle, isTrue);
      expect(cubit.state.config.isFree, isTrue);

      // A free session starts as a free session.
      cubit.startFocus();
      await settle();
      expect(events.whereType<TimerPhaseStarted>().last.isFree, isTrue);
      cubit.stop();
    },
  );

  test('a rest does nothing while a round is going', () async {
    cubit.startFocus();
    cubit.startRest(300);
    await settle();
    expect(phase(), TimerPhase.focus);
    cubit.stop();
  });

  test('Undo after ending a free-mode rest early brings it back', () async {
    cubit.updateConfig(const CountdownConfig(mode: TimerMode.free));
    cubit.startRest(300);
    final round = cubit.discard()!;
    cubit.undoDiscard(round);
    expect(phase(), TimerPhase.shortBreak);
    cubit.stop();
    expect(cubit.state.config.isFree, isTrue);
  });
}
