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
  /// Runs [body] with a cubit on fake time and the names of the phases that
  /// started, in order.
  void run(
    CountdownConfig config,
    void Function(FakeAsync, CountdownCubit, List<String>) body,
  ) {
    fakeAsync((async) {
      final bus = TimerEventBus();
      final started = <String>[];
      bus.on<TimerPhaseStarted>().listen((e) => started.add(e.phase.name));
      final cubit = CountdownCubit(eventBus: bus)..updateConfig(config);
      body(async, cubit, started);
      cubit.close();
      async.flushMicrotasks();
    });
  }

  group('with breaks and focus starting by themselves', () {
    final auto = _short.copyWith(autoStartBreak: true, autoStartFocus: true);

    test('the long break comes at the end of each cycle', () {
      run(auto, (async, cubit, started) {
        cubit.startFocus();
        async.elapse(const Duration(seconds: 2 * (60 + 10 + 60 + 30)));
        expect(started.take(8), [
          for (var i = 0; i < 2; i++) ...[
            'focus',
            'shortBreak',
            'focus',
            'longBreak',
          ],
        ]);
      });
    });

    test('the cycle number follows the rounds', () {
      run(auto, (async, cubit, _) {
        cubit.startFocus();
        expect(cubit.state.cycleNumber, 1);
        async.elapse(const Duration(seconds: 62)); // in the short break
        expect(cubit.state.cycleNumber, 1);
        async.elapse(const Duration(seconds: 10)); // second round
        expect(cubit.state.cycleNumber, 2);
        async.elapse(const Duration(seconds: 60)); // long break
        expect(cubit.state.cycleNumber, 2);
        async.elapse(const Duration(seconds: 30)); // next cycle
        expect(cubit.state.cycleNumber, 1);
      });
    });

    test('with long breaks off, breaks stay short and the count wraps', () {
      run(auto.copyWith(longBreakEnabled: false), (async, cubit, started) {
        cubit.startFocus();
        final cycles = <int>[];
        for (var i = 0; i < 4; i++) {
          cycles.add(cubit.state.cycleNumber);
          async.elapse(const Duration(seconds: 70));
        }
        expect(started, isNot(contains('longBreak')));
        expect(cycles, [1, 2, 1, 2]);
      });
    });

    test('every round has a session id of its own', () {
      fakeAsync((async) {
        final bus = TimerEventBus();
        final ids = <String?>[];
        bus
            .on<TimerPhaseStarted>()
            .where((e) => e.phase == TimerPhase.focus)
            .listen((e) => ids.add(e.sessionId));
        final cubit = CountdownCubit(eventBus: bus)
          ..updateConfig(auto)
          ..startFocus();
        async.elapse(const Duration(seconds: 75));
        expect(ids, hasLength(2));
        expect(ids, everyElement(isNotNull));
        expect(ids.toSet(), hasLength(2));
        cubit.close();
      });
    });
  });

  test('a break picked by hand keeps the place in the cycle', () {
    run(_short.copyWith(autoStartFocus: true), (async, cubit, started) {
      cubit.startFocus();
      async.elapse(const Duration(seconds: 60));
      expect(cubit.state.isCompleted, isTrue);
      cubit.startShortBreak();
      async.elapse(const Duration(seconds: 10));
      expect(cubit.state.cycleNumber, 2);
      async.elapse(const Duration(seconds: 60));
      expect(
        cubit.state.mapOrNull(completed: (s) => s.isCycleComplete),
        isTrue,
      );
    });
  });

  group('skip', () {
    test('goes through the cycle, whatever starts by itself', () {
      for (final auto in [true, false]) {
        run(_short.copyWith(autoStartBreak: auto, autoStartFocus: auto), (
          async,
          cubit,
          started,
        ) {
          cubit.startFocus();
          for (var i = 0; i < 4; i++) {
            async.elapse(const Duration(seconds: 3));
            expect(cubit.skip(), isTrue);
          }
          async.flushMicrotasks();
          expect(started, [
            'focus',
            'shortBreak',
            'focus',
            'longBreak',
            'focus',
          ]);
          expect(cubit.state.cycleNumber, 1);
        });
      }
    });

    test('says the phase was cut short, and when', () {
      fakeAsync((async) {
        final bus = TimerEventBus();
        final ended = <TimerPhaseCompleted>[];
        bus.on<TimerPhaseCompleted>().listen(ended.add);
        final cubit = CountdownCubit(eventBus: bus)
          ..updateConfig(_short)
          ..startFocus();
        async.elapse(const Duration(seconds: 20));
        cubit.skip();
        async.flushMicrotasks();
        expect(ended.single.endedEarly, isTrue);
        expect(ended.single.remainingSeconds, 40);
        cubit.close();
      });
    });

    test('works from a pause and from a finished phase', () {
      run(_short, (async, cubit, _) {
        cubit
          ..startFocus()
          ..pause();
        expect(cubit.skip(), isTrue);
        expect(cubit.state.isRunning, isTrue);
        async.elapse(const Duration(seconds: 10));
        expect(cubit.state.isCompleted, isTrue);
        expect(cubit.skip(), isTrue);
        expect(cubit.state.cycleNumber, 2);
      });
    });

    test('does nothing at rest or in a free session', () {
      run(_short, (async, cubit, _) {
        expect(cubit.skip(), isFalse);
        cubit
          ..updateConfig(_short.copyWith(mode: TimerMode.free))
          ..startFocus();
        expect(cubit.skip(), isFalse);
        expect(cubit.state.isRunning, isTrue);
      });
    });
  });
}
