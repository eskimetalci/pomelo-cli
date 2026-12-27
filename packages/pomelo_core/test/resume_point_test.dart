import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

const _short = CountdownConfig(
  focusDurationSeconds: 60,
  shortBreakDurationSeconds: 10,
  longBreakDurationSeconds: 30,
  focusCycleLength: 2,
);

void main() {
  /// Runs [before] on one timer, stops it, and [after] on a fresh one that
  /// goes on from where the first was.
  void resumed(
    CountdownConfig config,
    void Function(FakeAsync, CountdownCubit) before,
    void Function(FakeAsync, CountdownCubit, List<TimerPhaseStarted>) after,
  ) => fakeAsync((async) {
    final first = CountdownCubit(eventBus: TimerEventBus())
      ..updateConfig(config)
      ..startFocus();
    before(async, first);
    final point = first.state.resumePoint!;
    first.stop();
    async.elapse(const Duration(hours: 5));

    final bus = TimerEventBus();
    final started = <TimerPhaseStarted>[];
    bus.on<TimerPhaseStarted>().listen(started.add);
    final second = CountdownCubit(eventBus: bus)
      ..updateConfig(config)
      ..restorePaused(point)
      ..resume();
    async.flushMicrotasks();
    after(async, second, started);
    second.close();
  });

  test('a phase goes on with what was left of it', () {
    resumed(
      _short,
      (async, cubit) => async.elapse(const Duration(seconds: 45)),
      (async, cubit, started) {
        expect(cubit.state.isRunning, isTrue);
        expect(cubit.state.remainingSeconds, 15);
        expect(cubit.state.phaseTotalSeconds, 60);
        expect(started.single.duration, const Duration(seconds: 15));
        expect(started.single.endTime.difference(clock.now()).inSeconds, 15);
      },
    );
  });

  test('a paused phase does too', () {
    resumed(_short, (async, cubit) {
      async.elapse(const Duration(seconds: 20));
      cubit.pause();
      async.elapse(const Duration(minutes: 9));
    }, (async, cubit, _) => expect(cubit.state.remainingSeconds, 40));
  });

  test('the place in the cycle is kept', () {
    final auto = _short.copyWith(autoStartBreak: true, autoStartFocus: true);
    resumed(
      auto,
      (async, cubit) => async.elapse(const Duration(seconds: 60 + 10 + 30)),
      (async, cubit, _) {
        expect(cubit.state.cycleNumber, 2);
        async.elapse(const Duration(seconds: 31));
        expect(
          cubit.state.mapOrNull(running: (s) => s.phase),
          TimerPhase.longBreak,
        );
      },
    );
  });

  test('after a finished phase it is the whole next one', () {
    // What each finished phase leads to, in order: the short break, the last
    // round of the cycle, the long break, and the next cycle.
    const next = [
      (TimerPhase.shortBreak, 10, 1),
      (TimerPhase.focus, 60, 2),
      (TimerPhase.longBreak, 30, 2),
      (TimerPhase.focus, 60, 1),
    ];
    for (var finished = 1; finished <= next.length; finished++) {
      resumed(
        _short,
        (async, cubit) {
          for (var i = 1; i < finished; i++) {
            async.elapse(const Duration(minutes: 2));
            cubit.skip();
          }
          async.elapse(const Duration(minutes: 2));
          expect(cubit.state.isCompleted, isTrue);
        },
        (async, cubit, started) {
          final (phase, seconds, cycle) = next[finished - 1];
          expect(started.single.phase, phase, reason: 'after $finished');
          expect(cubit.state.remainingSeconds, seconds);
          expect(cubit.state.cycleNumber, cycle);
        },
      );
    }
  });

  test('a free session goes on counting', () {
    resumed(
      _short.copyWith(mode: TimerMode.free),
      (async, cubit) => async.elapse(const Duration(minutes: 30)),
      (async, cubit, _) {
        async.elapse(const Duration(minutes: 5));
        expect(cubit.state.elapsedSeconds, 35 * 60);
      },
    );
  });

  test('nothing to go on from at rest, and never over a running timer', () {
    fakeAsync((async) {
      final cubit = CountdownCubit(eventBus: TimerEventBus())
        ..updateConfig(_short);
      expect(cubit.state.resumePoint, isNull);
      cubit.startFocus();
      async.elapse(const Duration(seconds: 5));
      final running = cubit.state;
      cubit.restorePaused(
        const CountdownState.paused(
          config: _short,
          phase: TimerPhase.focus,
          remainingSeconds: 1,
          remainingFocusCycles: 1,
        ),
      );
      expect(cubit.state, running);
      cubit.close();
    });
  });
}
