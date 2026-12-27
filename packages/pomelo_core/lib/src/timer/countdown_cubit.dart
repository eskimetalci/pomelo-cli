import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:clock/clock.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:uuid/uuid.dart';

import 'countdown_config.dart';
import 'timer_event.dart';
import 'timer_event_bus.dart';
import 'timer_phase.dart';

part 'countdown_cubit.freezed.dart';
part 'countdown_state.dart';

/// Pure countdown cubit with single dependency
/// Single Responsibility: Manages countdown state and timing logic only
/// Dependency Inversion: Depends on abstraction (event bus) not concrete services
class CountdownCubit extends Cubit<CountdownState> {
  CountdownCubit({required TimerEventBus eventBus})
    : _eventBus = eventBus,
      super(const CountdownState.idle(config: CountdownConfig()));

  final TimerEventBus _eventBus;
  Timer? _timer;
  DateTime? _sessionStartTime;
  String? _sessionId;

  /// The mode to go back to after a rest started from the saved rest. A rest runs as a Pomodoro break, even in free mode.
  TimerMode? _restReturnMode;

  // Total focus sessions completed today (persisted across stops/kills).
  // Set by [restoreDailyCyclePosition] on startup; incremented on each completion.
  int _completedTodayCount = 0;

  /// Called on app startup (and after each completion) with today's session
  /// count from persistent storage so cycle position survives app kills.
  void restoreDailyCyclePosition(int completedToday) {
    _completedTodayCount = completedToday;
  }

  /// Update configuration (durations, cycle length, etc.). A running or
  /// paused session keeps its mode until it ends.
  void updateConfig(CountdownConfig config) {
    // A rest keeps running as a break, then lands on the mode picked now.
    if (_restReturnMode != null) _restReturnMode = config.mode;
    emit(
      state.map(
        idle: (state) => state.copyWith(config: config),
        running: (state) =>
            state.copyWith(config: config.copyWith(mode: state.config.mode)),
        paused: (state) =>
            state.copyWith(config: config.copyWith(mode: state.config.mode)),
        completed: (state) => state.copyWith(config: config),
      ),
    );
  }

  /// Start a focus session
  void startFocus() {
    if (_restReturnMode != null) {
      emit(CountdownState.idle(config: _afterRest(state.config)));
    }
    _sessionStartTime = clock.now();
    _sessionId = const Uuid().v4();
    final config = state.config;
    // A free session's "phase" lasts until the cap.
    final duration = config.getDurationForPhase(TimerPhase.focus);
    final cycleLen = config.focusCycleLength;
    // Derive remaining cycles from how many sessions were done today so the
    // cycle position survives stops and app kills.
    final done = _completedTodayCount % cycleLen;
    final remaining = done == 0 ? cycleLen : cycleLen - done;
    _startPhase(
      phase: TimerPhase.focus,
      durationSeconds: duration,
      remainingFocusCycles: remaining,
    );
  }

  /// Start a short break, [extraSeconds] longer for saved rest spent with
  /// it.
  void startShortBreak({int extraSeconds = 0}) {
    _startPhase(
      phase: TimerPhase.shortBreak,
      durationSeconds: state.config.shortBreakDurationSeconds + extraSeconds,
    );
  }

  /// Start a long break, [extraSeconds] longer for saved rest spent with it.
  void startLongBreak({int extraSeconds = 0}) {
    _startPhase(
      phase: TimerPhase.longBreak,
      durationSeconds: state.config.longBreakDurationSeconds + extraSeconds,
      remainingFocusCycles: state.config.focusCycleLength,
    );
  }

  /// Spends [seconds] of saved rest as a break of its own, from the start. It runs as a Pomodoro break in either mode, then the
  /// timer goes back to its mode. Does nothing while a phase is going.
  void startRest(int seconds) {
    if (seconds <= 0 || state.isRunning || state.isPaused) return;
    final mode = state.config.mode;
    _restReturnMode = mode;
    _startPhase(
      phase: TimerPhase.shortBreak,
      durationSeconds: seconds,
      config: state.config.copyWith(mode: TimerMode.pomodoro),
    );
  }

  /// [config] in the mode it had before a rest, which is then over.
  CountdownConfig _afterRest(CountdownConfig config) {
    final mode = _restReturnMode;
    _restReturnMode = null;
    return mode == null ? config : config.copyWith(mode: mode);
  }

  /// Resume a paused timer
  void resume() {
    state.mapOrNull(
      paused: (pausedState) {
        _sessionStartTime ??= clock.now();
        _startPhase(
          phase: pausedState.phase,
          durationSeconds: pausedState.remainingSeconds,
          totalSeconds: pausedState.phaseTotalSeconds,
          remainingFocusCycles: pausedState.remainingFocusCycles,
          isResume: true,
        );
      },
    );
  }

  /// Pause the running timer
  void pause() {
    state.mapOrNull(
      running: (runningState) {
        _timer?.cancel();

        // Calculate remaining seconds from endTime before pausing
        final remainingSeconds = runningState.endTime
            .difference(clock.now())
            .inSeconds
            .clamp(0, 999999);

        emit(
          CountdownState.paused(
            config: runningState.config,
            phase: runningState.phase,
            remainingSeconds: remainingSeconds,
            remainingFocusCycles: runningState.remainingFocusCycles,
            totalSeconds: runningState.phaseTotalSeconds,
          ),
        );
        _eventBus.publish(
          TimerPaused(
            remainingSeconds: remainingSeconds,
            phase: runningState.phase,
          ),
        );
      },
    );
  }

  /// Stop and reset the timer. A free session is not thrown away: it ends
  /// here and its time is logged.
  void stop() {
    if (state.config.isFree && (state.isRunning || state.isPaused)) {
      _finishFree();
      return;
    }
    _timer?.cancel();
    _sessionStartTime = null;
    _sessionId = null;
    emit(CountdownState.idle(config: _afterRest(state.config)));
    _eventBus.publish(const TimerStopped());
  }

  /// The focus time a session's End session would save: a free session's
  /// time so far, or how much of a Pomodoro focus round has run. 0 in a
  /// break, at rest, or after a phase ended.
  int get focusedSeconds {
    if (!(state.isRunning || state.isPaused)) return 0;
    if (state.config.isFree) return state.elapsedSeconds;
    final phase = state.mapOrNull(
      running: (s) => s.phase,
      paused: (s) => s.phase,
    );
    if (phase != TimerPhase.focus) return 0;
    final total = state.phaseTotalSeconds;
    return (total - state.remainingSeconds).clamp(0, total);
  }

  /// End session, keeping the time: a free session ends as [stop] ends it,
  /// and a Pomodoro focus round is logged for the minutes it ran, without
  /// counting as a finished round. A break just ends. Does nothing at rest.
  void saveAndEnd() {
    if (!(state.isRunning || state.isPaused)) return;
    if (state.config.isFree) {
      _finishFree();
      return;
    }
    final seconds = focusedSeconds;
    if (seconds == 0) {
      stop();
      return;
    }
    _timer?.cancel();
    final remaining = state.remainingSeconds;
    final total = state.phaseTotalSeconds;
    final config = state.config;
    _sessionStartTime = null;
    _sessionId = null;
    emit(CountdownState.idle(config: config));
    _eventBus.publish(
      TimerPhaseCompleted(
        completedPhase: TimerPhase.focus,
        isFocusCycleComplete: false,
        focusCyclesDone: 0,
        focusDurationSeconds: total,
        endedAt: clock.now(),
        remainingSeconds: remaining,
        endedEarly: true,
      ),
    );
    _eventBus.publish(const TimerStopped());
  }

  /// End session, throwing the time away, in either mode. A running session
  /// is paused first. Returns the round so [undoDiscard] can put it back,
  /// paused where it was; null, doing nothing, at rest.
  DiscardedRound? discard() {
    if (state.isRunning) pause();
    if (!state.isPaused) return null;
    final round = DiscardedRound(
      paused: state,
      sessionId: _sessionId,
      sessionStartTime: _sessionStartTime,
      restReturnMode: _restReturnMode,
    );
    _timer?.cancel();
    _sessionStartTime = null;
    _sessionId = null;
    emit(CountdownState.idle(config: _afterRest(state.config)));
    _eventBus.publish(const TimerStopped());
    return round;
  }

  /// Puts back a round that [discard] threw away, paused where it was, as
  /// long as nothing has started since.
  void undoDiscard(DiscardedRound round) {
    if (!state.isIdle) return;
    _sessionId = round.sessionId;
    _sessionStartTime = round.sessionStartTime;
    _restReturnMode = round.restReturnMode;
    emit(round.paused);
  }

  /// Toggle between running and paused
  void toggle() {
    state.map(
      idle: (_) => startFocus(),
      running: (_) => pause(),
      paused: (_) => resume(),
      completed: (_) => startFocus(),
    );
  }

  /// Ends a running or paused free session now, logging the time so far.
  void _finishFree() {
    _timer?.cancel();
    final remaining = state.remainingSeconds;
    final config = state.config;
    _completedTodayCount++;
    _sessionStartTime = null;
    _sessionId = null;
    emit(CountdownState.idle(config: config));
    _eventBus.publish(
      TimerPhaseCompleted(
        completedPhase: TimerPhase.focus,
        isFocusCycleComplete: false,
        focusCyclesDone: 0,
        focusDurationSeconds: kFreeSessionCapSeconds,
        endedAt: clock.now(),
        remainingSeconds: remaining,
        endedEarly: true,
      ),
    );
    // Cancels the reminder and cap notifications, and the saved session.
    _eventBus.publish(const TimerStopped());
  }

  /// Puts the timer where [point] says, a [CountdownState.resumePoint] from
  /// an earlier run, in either mode. It stays paused until [resume]. Does
  /// nothing unless the timer is idle.
  void restorePaused(CountdownState point) {
    if (!state.isIdle || !point.isPaused) return;
    _sessionId = const Uuid().v4();
    emit(point);
  }

  /// Brings back a free session that was running or paused when the app was
  /// killed. [endTime] is when it reaches the cap;
  /// [pausedRemainingSeconds] is set when it was paused. Does nothing unless
  /// the timer is idle.
  void restoreFreeSession({
    required DateTime endTime,
    required String? sessionId,
    int? pausedRemainingSeconds,
  }) {
    if (!state.isIdle) return;
    final config = state.config.copyWith(mode: TimerMode.free);
    _sessionId = sessionId;
    _sessionStartTime = endTime.subtract(
      const Duration(seconds: kFreeSessionCapSeconds),
    );
    if (pausedRemainingSeconds != null) {
      emit(
        CountdownState.paused(
          config: config,
          phase: TimerPhase.focus,
          remainingSeconds: pausedRemainingSeconds,
          remainingFocusCycles: config.focusCycleLength,
        ),
      );
      return;
    }
    emit(
      CountdownState.running(
        config: config,
        phase: TimerPhase.focus,
        endTime: endTime,
        remainingFocusCycles: config.focusCycleLength,
      ),
    );
    _startTicking();
  }

  /// Brings back a Pomodoro focus round that was running or paused when the
  /// app was killed, so it shows as running again with the time left counted
  /// from its real start. [endTime] is when the round ends;
  /// [pausedRemainingSeconds] is set when it was paused, and [totalSeconds]
  /// is how long the whole round is. Only the round in progress comes back,
  /// not breaks. Does nothing unless the timer is idle.
  /// Nothing is published: what listens to the round heard of it when it
  /// started.
  void restorePomodoroRound({
    required DateTime endTime,
    required String? sessionId,
    int? pausedRemainingSeconds,
    int? totalSeconds,
  }) {
    if (!state.isIdle) return;
    final config = state.config.copyWith(mode: TimerMode.pomodoro);
    final total = totalSeconds ?? config.focusDurationSeconds;
    final cycleLen = config.focusCycleLength;
    final done = _completedTodayCount % cycleLen;
    final cycles = done == 0 ? cycleLen : cycleLen - done;
    _sessionId = sessionId;
    _sessionStartTime = endTime.subtract(Duration(seconds: total));
    if (pausedRemainingSeconds != null) {
      emit(
        CountdownState.paused(
          config: config,
          phase: TimerPhase.focus,
          remainingSeconds: pausedRemainingSeconds,
          remainingFocusCycles: cycles,
          totalSeconds: total,
        ),
      );
      return;
    }
    emit(
      CountdownState.running(
        config: config,
        phase: TimerPhase.focus,
        endTime: endTime,
        remainingFocusCycles: cycles,
        totalSeconds: total,
      ),
    );
    _startTicking();
  }

  /// [durationSeconds] is how long is left to run; [totalSeconds] how long
  /// the whole phase is, when some of it ran before a pause.
  void _startPhase({
    required TimerPhase phase,
    required int durationSeconds,
    int? totalSeconds,
    int? remainingFocusCycles,
    bool isResume = false,
    CountdownConfig? config,
  }) {
    _timer?.cancel();

    config ??= state.config;

    final int cycles =
        remainingFocusCycles ??
        state.map(
          idle: (s) => s.config.focusCycleLength,
          running: (s) => s.remainingFocusCycles,
          paused: (s) => s.remainingFocusCycles,
          completed: (s) => s.config.focusCycleLength - s.completedInCycle,
        );

    final endTime = clock.now().add(Duration(seconds: durationSeconds));

    emit(
      CountdownState.running(
        config: config,
        phase: phase,
        endTime: endTime,
        remainingFocusCycles: cycles,
        totalSeconds: totalSeconds ?? durationSeconds,
      ),
    );

    _eventBus.publish(
      TimerPhaseStarted(
        phase: phase,
        duration: Duration(seconds: durationSeconds),
        endTime: endTime,
        remainingFocusCycles: cycles,
        sessionId: _sessionId,
        isResume: isResume,
        isFree: config.isFree,
        freeReminderMinutes: config.freeReminderMinutes,
      ),
    );

    _startTicking();
  }

  void _startTicking() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      state.mapOrNull(
        running: (runningState) {
          // Calculate remaining seconds from endTime
          final remainingSeconds = runningState.endTime
              .difference(clock.now())
              .inSeconds;

          if (remainingSeconds <= 0) {
            _timer?.cancel();
            _onPhaseCompleted(runningState);
            return;
          }

          // No state emission - UI will calculate remainingSeconds on-the-fly
        },
      );
    });
  }

  void _onPhaseCompleted(CountdownState state, {bool skipAutoStart = false}) {
    state.mapOrNull(
      running: (runningState) {
        final isFocus = runningState.phase == TimerPhase.focus;
        final cyclesRemaining = isFocus
            ? (runningState.remainingFocusCycles > 0
                  ? runningState.remainingFocusCycles - 1
                  : 0)
            : runningState.remainingFocusCycles;

        final isFocusCycleComplete =
            isFocus &&
            runningState.config.longBreakEnabled &&
            cyclesRemaining == 0;

        final cyclesForNextPhase = isFocusCycleComplete
            ? runningState.config.focusCycleLength
            : cyclesRemaining;

        if (isFocus) _completedTodayCount++;

        final completedInCycle =
            runningState.config.focusCycleLength - cyclesRemaining;

        final event = TimerPhaseCompleted(
          completedPhase: runningState.phase,
          isFocusCycleComplete: isFocusCycleComplete,
          focusCyclesDone:
              runningState.config.focusCycleLength - cyclesForNextPhase,
          focusDurationSeconds: isFocus
              ? runningState.phaseTotalSeconds
              : runningState.config.focusDurationSeconds,
          endedAt: runningState.endTime,
        );

        _sessionStartTime = null;
        _sessionId = null;

        // Auto-start next phase if configured — skip the completed state.
        // skipAutoStart is true when the session expired in background; in
        // that case always land on completed so the user can decide what to do.
        final config = runningState.config;
        if (_restReturnMode != null) {
          // A rest spent from the saved rest is over: back to the mode the
          // timer was in, ready to start.
          emit(CountdownState.idle(config: _afterRest(config)));
          _eventBus.publish(event);
          _eventBus.publish(const TimerStopped());
        } else if (config.isFree) {
          // A free session reached its cap: logged, and back to the start.
          // No breaks, so no completed screen to pick one from.
          emit(CountdownState.idle(config: config));
          _eventBus.publish(event);
          _eventBus.publish(const TimerStopped());
        } else if (!skipAutoStart &&
            (isFocus ? config.autoStartBreak : config.autoStartFocus)) {
          _eventBus.publish(event);
          _startNext(
            after: runningState.phase,
            isCycleComplete: isFocusCycleComplete,
            remainingFocusCycles: cyclesForNextPhase,
          );
        } else {
          // Show the completed state so the user can choose what to do next.
          emit(
            CountdownState.completed(
              config: runningState.config,
              completedPhase: runningState.phase,
              completedInCycle: completedInCycle,
              isCycleComplete: isFocusCycleComplete,
            ),
          );
          _eventBus.publish(event);
        }
      },
    );
  }

  /// Goes on to the next phase now, cutting the one in progress short or
  /// leaving a finished one. A round cut short moves the cycle on but isn't
  /// one of today's completed rounds. Returns false, doing nothing, at rest,
  /// in a free session or in a rest from the saved rest: those have no next
  /// phase, and end with [stop].
  bool skip() {
    if (state.isIdle || state.config.isFree || _restReturnMode != null) {
      return false;
    }
    final finished = state.mapOrNull(completed: (s) => s);
    if (finished != null) {
      _startNext(
        after: finished.completedPhase,
        isCycleComplete: finished.isCycleComplete,
        remainingFocusCycles:
            finished.config.focusCycleLength - finished.completedInCycle,
      );
      return true;
    }

    _timer?.cancel();
    final config = state.config;
    final (phase, cycles) = state.maybeMap(
      running: (s) => (s.phase, s.remainingFocusCycles),
      paused: (s) => (s.phase, s.remainingFocusCycles),
      orElse: () => (TimerPhase.focus, config.focusCycleLength),
    );
    final isFocus = phase == TimerPhase.focus;
    final cyclesLeft = isFocus && cycles > 0 ? cycles - 1 : cycles;
    final isCycleComplete =
        isFocus && config.longBreakEnabled && cyclesLeft == 0;
    _eventBus.publish(
      TimerPhaseCompleted(
        completedPhase: phase,
        isFocusCycleComplete: isCycleComplete,
        focusCyclesDone: config.focusCycleLength - cyclesLeft,
        focusDurationSeconds: isFocus
            ? state.phaseTotalSeconds
            : config.focusDurationSeconds,
        endedAt: clock.now(),
        remainingSeconds: state.remainingSeconds,
        endedEarly: true,
      ),
    );
    _startNext(
      after: phase,
      isCycleComplete: isCycleComplete,
      remainingFocusCycles: cyclesLeft,
    );
    return true;
  }

  /// Starts what follows [after]: a break after a round, a round after a
  /// break. [remainingFocusCycles] is how many rounds of the cycle are left;
  /// at 0, with long breaks off, the count starts again.
  void _startNext({
    required TimerPhase after,
    required bool isCycleComplete,
    required int remainingFocusCycles,
  }) {
    if (isCycleComplete) {
      startLongBreak();
    } else if (after == TimerPhase.focus) {
      _startPhase(
        phase: TimerPhase.shortBreak,
        durationSeconds: state.config.shortBreakDurationSeconds,
        remainingFocusCycles: remainingFocusCycles,
      );
    } else {
      _sessionStartTime = clock.now();
      _sessionId = const Uuid().v4();
      _startPhase(
        phase: TimerPhase.focus,
        durationSeconds: state.config.focusDurationSeconds,
        remainingFocusCycles: remainingFocusCycles > 0
            ? remainingFocusCycles
            : state.config.focusCycleLength,
      );
    }
  }

  /// Call this when the app resumes from background. If the running phase
  /// expired while backgrounded, complete it immediately instead of waiting
  /// for the next [Timer.periodic] tick.
  void checkExpiredOnResume() {
    state.mapOrNull(
      running: (runningState) {
        if (runningState.endTime.isBefore(clock.now())) {
          _timer?.cancel();
          _onPhaseCompleted(state, skipAutoStart: true);
        }
      },
    );
  }

  DateTime? get sessionStartTime => _sessionStartTime;
  String? get sessionId => _sessionId;

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

/// A session End session threw away, kept for its Undo.
class DiscardedRound {
  const DiscardedRound({
    required this.paused,
    required this.sessionId,
    required this.sessionStartTime,
    this.restReturnMode,
  });

  final CountdownState paused;
  final String? sessionId;
  final DateTime? sessionStartTime;

  /// Set for a rest from the saved rest: the mode it goes back to.
  final TimerMode? restReturnMode;
}
