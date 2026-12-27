import 'package:bloc_test/bloc_test.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';
import 'package:mocktail/mocktail.dart';

class MockTimerEventBus extends Mock implements TimerEventBus {}

void main() {
  setUpAll(() {
    // Register fallback value for TimerEvent (using a concrete implementation)
    registerFallbackValue(const TimerStopped());
  });
  group('CountdownCubit', () {
    late MockTimerEventBus mockEventBus;
    late CountdownCubit cubit;

    setUp(() {
      mockEventBus = MockTimerEventBus();
      cubit = CountdownCubit(eventBus: mockEventBus);
    });

    tearDown(() {
      cubit.close();
    });

    group('initial state', () {
      test('should be idle with default config', () {
        expect(cubit.state.isIdle, isTrue);
        expect(
          cubit.state.map(
            idle: (s) => s.config,
            completed: (_) => null,
            running: (_) => null,
            paused: (_) => null,
          ),
          isA<CountdownConfig>(),
        );
      });

      test('should have default config values', () {
        final config = cubit.state.map(
          idle: (s) => s.config,
          running: (s) => s.config,
          paused: (s) => s.config,
          completed: (s) => s.config,
        );

        expect(config.focusDurationSeconds, equals(1500));
        expect(config.shortBreakDurationSeconds, equals(300));
        expect(config.longBreakDurationSeconds, equals(900));
        expect(config.focusCycleLength, equals(4));
        expect(config.longBreakEnabled, isTrue);
      });
    });

    group('updateConfig', () {
      blocTest<CountdownCubit, CountdownState>(
        'should update config when idle',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.updateConfig(
          const CountdownConfig(
            focusDurationSeconds: 2500,
            shortBreakDurationSeconds: 500,
            longBreakDurationSeconds: 1500,
            focusCycleLength: 3,
            longBreakEnabled: false,
          ),
        ),
        expect: () => [
          isA<CountdownState>().having(
            (state) => state.map(
              idle: (s) => s.config.focusDurationSeconds,
              running: (s) => s.config.focusDurationSeconds,
              paused: (s) => s.config.focusDurationSeconds,
              completed: (s) => s.config.focusDurationSeconds,
            ),
            'focus duration',
            2500,
          ),
        ],
      );

      blocTest<CountdownCubit, CountdownState>(
        'should update config when running',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 100)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.updateConfig(
          const CountdownConfig(focusDurationSeconds: 3000),
        ),
        verify: (cubit) {
          final config = cubit.state.map(
            idle: (s) => s.config,
            running: (s) => s.config,
            paused: (s) => s.config,
            completed: (s) => s.config,
          );
          expect(config.focusDurationSeconds, equals(3000));
        },
      );
    });

    group('startFocus', () {
      blocTest<CountdownCubit, CountdownState>(
        'should transition to running state with focus phase',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.startFocus(),
        verify: (cubit) {
          expect(cubit.state.isRunning, isTrue);
          cubit.state.mapOrNull(
            running: (state) {
              expect(state.phase, equals(TimerPhase.focus));
              expect(state.remainingSeconds, _secondsLeft(1500));
              expect(state.remainingFocusCycles, equals(4));
            },
          );
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should publish TimerPhaseStarted event',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.startFocus(),
        verify: (_) {
          verify(
            () => mockEventBus.publish(
              any(
                that: isA<TimerPhaseStarted>()
                    .having((e) => e.phase, 'phase', TimerPhase.focus)
                    .having(
                      (e) => e.duration,
                      'duration',
                      const Duration(seconds: 1500),
                    )
                    .having(
                      (e) => e.remainingFocusCycles,
                      'remaining focus cycles',
                      4,
                    ),
              ),
            ),
          ).called(1);
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should set sessionStartTime',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.startFocus(),
        verify: (cubit) {
          expect(cubit.sessionStartTime, isNotNull);
        },
      );
    });

    group('startShortBreak', () {
      blocTest<CountdownCubit, CountdownState>(
        'should transition to running state with short break phase',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.startShortBreak(),
        verify: (cubit) {
          expect(cubit.state.isRunning, isTrue);
          cubit.state.mapOrNull(
            running: (state) {
              expect(state.phase, equals(TimerPhase.shortBreak));
              expect(state.remainingSeconds, _secondsLeft(300));
            },
          );
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should publish TimerPhaseStarted event with short break',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.startShortBreak(),
        verify: (_) {
          verify(
            () => mockEventBus.publish(
              any(
                that: isA<TimerPhaseStarted>()
                    .having((e) => e.phase, 'phase', TimerPhase.shortBreak)
                    .having(
                      (e) => e.duration,
                      'duration',
                      const Duration(seconds: 300),
                    ),
              ),
            ),
          ).called(1);
        },
      );
    });

    group('startLongBreak', () {
      blocTest<CountdownCubit, CountdownState>(
        'should transition to running state with long break phase',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.startLongBreak(),
        verify: (cubit) {
          expect(cubit.state.isRunning, isTrue);
          cubit.state.mapOrNull(
            running: (state) {
              expect(state.phase, equals(TimerPhase.longBreak));
              expect(state.remainingSeconds, _secondsLeft(900));
              expect(state.remainingFocusCycles, equals(4));
            },
          );
        },
      );
    });

    group('pause', () {
      blocTest<CountdownCubit, CountdownState>(
        'should transition from running to paused',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1200)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.pause(),
        verify: (cubit) {
          expect(cubit.state.isPaused, isTrue);
          cubit.state.mapOrNull(
            paused: (state) {
              expect(state.phase, equals(TimerPhase.focus));
              expect(state.remainingSeconds, _secondsLeft(1200));
              expect(state.remainingFocusCycles, equals(4));
            },
          );
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should publish TimerPaused event',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1200)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.pause(),
        verify: (_) {
          verify(
            () => mockEventBus.publish(
              any(
                that: isA<TimerPaused>()
                    .having(
                      (e) => e.remainingSeconds,
                      'remaining seconds',
                      _secondsLeft(1200),
                    )
                    .having((e) => e.phase, 'phase', TimerPhase.focus),
              ),
            ),
          ).called(1);
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should do nothing when idle',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.pause(),
        expect: () => [],
      );

      blocTest<CountdownCubit, CountdownState>(
        'should do nothing when already paused',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => const CountdownState.paused(
          config: CountdownConfig(),
          phase: TimerPhase.focus,
          remainingSeconds: 1200,
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.pause(),
        expect: () => [],
      );
    });

    group('resume', () {
      blocTest<CountdownCubit, CountdownState>(
        'should transition from paused to running',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => const CountdownState.paused(
          config: CountdownConfig(),
          phase: TimerPhase.focus,
          remainingSeconds: 800,
          remainingFocusCycles: 3,
        ),
        act: (cubit) => cubit.resume(),
        verify: (cubit) {
          expect(cubit.state.isRunning, isTrue);
          cubit.state.mapOrNull(
            running: (state) {
              expect(state.phase, equals(TimerPhase.focus));
              expect(state.remainingSeconds, _secondsLeft(800));
              expect(state.remainingFocusCycles, equals(3));
            },
          );
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should publish TimerPhaseStarted event on resume',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => const CountdownState.paused(
          config: CountdownConfig(),
          phase: TimerPhase.shortBreak,
          remainingSeconds: 150,
          remainingFocusCycles: 3,
        ),
        act: (cubit) => cubit.resume(),
        verify: (_) {
          verify(
            () => mockEventBus.publish(
              any(
                that: isA<TimerPhaseStarted>()
                    .having((e) => e.phase, 'phase', TimerPhase.shortBreak)
                    .having(
                      (e) => e.duration,
                      'duration',
                      const Duration(seconds: 150),
                    )
                    .having((e) => e.remainingFocusCycles, 'cycles', 3),
              ),
            ),
          ).called(1);
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should do nothing when idle',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.resume(),
        expect: () => [],
      );

      blocTest<CountdownCubit, CountdownState>(
        'should do nothing when already running',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1000)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.resume(),
        expect: () => [],
      );
    });

    group('stop', () {
      blocTest<CountdownCubit, CountdownState>(
        'should transition to idle from running',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1000)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.stop(),
        expect: () => [
          isA<CountdownState>().having((s) => s.isIdle, 'is idle', isTrue),
        ],
      );

      blocTest<CountdownCubit, CountdownState>(
        'should publish TimerStopped event',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1000)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.stop(),
        verify: (_) {
          verify(
            () => mockEventBus.publish(any(that: isA<TimerStopped>())),
          ).called(1);
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should clear sessionStartTime',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) async {
          cubit.startFocus();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          cubit.stop();
        },
        verify: (cubit) {
          expect(cubit.sessionStartTime, isNull);
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should preserve config when stopping',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(focusDurationSeconds: 2500),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1000)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.stop(),
        verify: (cubit) {
          final config = cubit.state.map(
            idle: (s) => s.config,
            running: (s) => s.config,
            paused: (s) => s.config,
            completed: (s) => s.config,
          );
          expect(config.focusDurationSeconds, equals(2500));
        },
      );
    });

    group('toggle', () {
      blocTest<CountdownCubit, CountdownState>(
        'should start focus when idle',
        build: () => CountdownCubit(eventBus: mockEventBus),
        act: (cubit) => cubit.toggle(),
        verify: (cubit) {
          expect(cubit.state.isRunning, isTrue);
          cubit.state.mapOrNull(
            running: (state) {
              expect(state.phase, equals(TimerPhase.focus));
            },
          );
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should pause when running',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => CountdownState.running(
          config: const CountdownConfig(),
          phase: TimerPhase.focus,
          endTime: DateTime.now().add(const Duration(seconds: 1000)),
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.toggle(),
        verify: (cubit) {
          expect(cubit.state.isPaused, isTrue);
        },
      );

      blocTest<CountdownCubit, CountdownState>(
        'should resume when paused',
        build: () => CountdownCubit(eventBus: mockEventBus),
        seed: () => const CountdownState.paused(
          config: CountdownConfig(),
          phase: TimerPhase.focus,
          remainingSeconds: 1000,
          remainingFocusCycles: 4,
        ),
        act: (cubit) => cubit.toggle(),
        verify: (cubit) {
          expect(cubit.state.isRunning, isTrue);
        },
      );
    });

    group('focusCyclesDone', () {
      test('should return 0 when idle', () {
        expect(cubit.state.focusCyclesDone, equals(0));
      });

      test('should calculate correctly when running', () {
        cubit.emit(
          CountdownState.running(
            config: const CountdownConfig(focusCycleLength: 4),
            phase: TimerPhase.focus,
            endTime: DateTime.now().add(const Duration(seconds: 1000)),
            remainingFocusCycles: 2,
          ),
        );
        expect(cubit.state.focusCyclesDone, equals(2)); // 4 - 2 = 2
      });

      test('should calculate correctly when paused', () {
        cubit.emit(
          const CountdownState.paused(
            config: CountdownConfig(focusCycleLength: 4),
            phase: TimerPhase.focus,
            remainingSeconds: 1000,
            remainingFocusCycles: 1,
          ),
        );
        expect(cubit.state.focusCyclesDone, equals(3)); // 4 - 1 = 3
      });
    });

    group('end session', () {
      void pauseRound() {
        cubit.startFocus();
        cubit.pause();
      }

      CountdownState pausedFocus({required int remaining}) =>
          CountdownState.paused(
            config: const CountdownConfig(focusDurationSeconds: 1500),
            phase: TimerPhase.focus,
            remainingSeconds: remaining,
            remainingFocusCycles: 4,
          );

      test('discard ends a paused round and Undo puts it back', () {
        pauseRound();
        final paused = cubit.state;
        final sessionId = cubit.sessionId;

        final round = cubit.discard();
        expect(round, isNotNull);
        expect(cubit.state.isIdle, isTrue);
        expect(cubit.sessionId, isNull);

        cubit.undoDiscard(round!);
        expect(cubit.state, paused);
        expect(cubit.sessionId, sessionId);
      });

      test('discard pauses a running session first, so Undo can return', () {
        cubit.startFocus();
        final round = cubit.discard();
        expect(round, isNotNull);
        expect(round!.paused.isPaused, isTrue);
        expect(cubit.state.isIdle, isTrue);
      });

      test('Undo does nothing once a new round has started', () {
        pauseRound();
        final round = cubit.discard()!;
        cubit.startFocus();
        final newSession = cubit.sessionId;

        cubit.undoDiscard(round);
        expect(cubit.state.isRunning, isTrue);
        expect(cubit.sessionId, newSession);
      });

      test('discard does nothing at rest', () {
        expect(cubit.discard(), isNull);
        expect(cubit.state.isIdle, isTrue);
      });

      test('focusedSeconds is how much of the focus round ran', () {
        expect(cubit.focusedSeconds, 0);
        cubit.emit(pausedFocus(remaining: 1500 - 12 * 60));
        expect(cubit.focusedSeconds, 12 * 60);
      });

      List<TimerEvent> published() => verify(
        () => mockEventBus.publish(captureAny()),
      ).captured.cast<TimerEvent>();

      test('saving a Pomodoro round logs the minutes it ran', () {
        cubit.emit(pausedFocus(remaining: 1500 - 12 * 60));
        clearInteractions(mockEventBus);

        cubit.saveAndEnd();
        final event = published().whereType<TimerPhaseCompleted>().single;

        expect(cubit.state.isIdle, isTrue);
        expect(event.completedPhase, TimerPhase.focus);
        expect(event.endedEarly, isTrue);
        expect(event.remainingSeconds, 1500 - 12 * 60);
        expect(event.isFocusCycleComplete, isFalse);
      });

      test('saving in a break just ends it', () {
        cubit.emit(
          const CountdownState.paused(
            config: CountdownConfig(),
            phase: TimerPhase.shortBreak,
            remainingSeconds: 100,
            remainingFocusCycles: 3,
          ),
        );
        expect(cubit.focusedSeconds, 0);
        clearInteractions(mockEventBus);
        cubit.saveAndEnd();
        expect(cubit.state.isIdle, isTrue);
        expect(published().whereType<TimerPhaseCompleted>(), isEmpty);
      });
    });
  });

  group('CountdownConfig', () {
    test('should have correct default values', () {
      const config = CountdownConfig();

      expect(config.focusDurationSeconds, equals(1500));
      expect(config.shortBreakDurationSeconds, equals(300));
      expect(config.longBreakDurationSeconds, equals(900));
      expect(config.focusCycleLength, equals(4));
      expect(config.longBreakEnabled, isTrue);
    });

    test('should allow custom values', () {
      const config = CountdownConfig(
        focusDurationSeconds: 2500,
        shortBreakDurationSeconds: 500,
        longBreakDurationSeconds: 1500,
        focusCycleLength: 3,
        longBreakEnabled: false,
      );

      expect(config.focusDurationSeconds, equals(2500));
      expect(config.shortBreakDurationSeconds, equals(500));
      expect(config.longBreakDurationSeconds, equals(1500));
      expect(config.focusCycleLength, equals(3));
      expect(config.longBreakEnabled, isFalse);
    });

    group('getDurationForPhase', () {
      const config = CountdownConfig(
        focusDurationSeconds: 2500,
        shortBreakDurationSeconds: 500,
        longBreakDurationSeconds: 1500,
      );

      test('should return focus duration for focus phase', () {
        expect(config.getDurationForPhase(TimerPhase.focus), equals(2500));
      });

      test('should return short break duration for short break phase', () {
        expect(config.getDurationForPhase(TimerPhase.shortBreak), equals(500));
      });

      test('should return long break duration for long break phase', () {
        expect(config.getDurationForPhase(TimerPhase.longBreak), equals(1500));
      });
    });

    test('should support copyWith for immutability', () {
      const config = CountdownConfig(focusDurationSeconds: 1500);
      final newConfig = config.copyWith(focusDurationSeconds: 2500);

      expect(config.focusDurationSeconds, equals(1500));
      expect(newConfig.focusDurationSeconds, equals(2500));
      expect(
        newConfig.shortBreakDurationSeconds,
        equals(config.shortBreakDurationSeconds),
      );
    });
  });
}

/// Running time counts down from the wall clock, truncated to whole
/// seconds, so a test sees [seconds] or one less.
Matcher _secondsLeft(int seconds) => inInclusiveRange(seconds - 1, seconds);
