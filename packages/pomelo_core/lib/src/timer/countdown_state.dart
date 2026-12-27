part of 'countdown_cubit.dart';

@freezed
class CountdownState with _$CountdownState {
  const CountdownState._();

  /// Timer is idle, not started
  const factory CountdownState.idle({required CountdownConfig config}) = _Idle;

  /// A phase just completed — shows action buttons before the next phase starts.
  const factory CountdownState.completed({
    required CountdownConfig config,
    required TimerPhase completedPhase,

    /// How many focus sessions are done in the current cycle.
    required int completedInCycle,

    /// True when the last focus session of a cycle just finished.
    @Default(false) bool isCycleComplete,
  }) = _Completed;

  /// Timer is actively counting down
  const factory CountdownState.running({
    required CountdownConfig config,
    required TimerPhase phase,
    required DateTime endTime,
    required int remainingFocusCycles,

    /// How long the whole phase is, set when it starts: the settings can
    /// change under it, and a rest is as long as what was saved. Read it through [phaseTotalSeconds].
    int? totalSeconds,
  }) = _Running;

  /// Timer is paused
  const factory CountdownState.paused({
    required CountdownConfig config,
    required TimerPhase phase,
    required int remainingSeconds,
    required int remainingFocusCycles,

    /// See the running state's.
    int? totalSeconds,
  }) = _Paused;

  bool get isRunning => this is _Running;

  bool get isPaused => this is _Paused;

  bool get isIdle => this is _Idle;

  bool get isCompleted => this is _Completed;

  @override
  CountdownConfig get config => map(
    idle: (state) => state.config,
    running: (state) => state.config,
    paused: (state) => state.config,
    completed: (state) => state.config,
  );

  /// Calculate remaining seconds based on state
  /// - Running: Calculate from endTime
  /// - Paused: Return stored snapshot
  /// - Idle/Completed: Return default focus duration
  int get remainingSeconds => map(
    idle: (state) => state.config.focusDurationSeconds,
    running: (state) {
      final remaining = state.endTime.difference(clock.now()).inSeconds;
      return remaining.clamp(0, 999999);
    },
    paused: (state) => state.remainingSeconds,
    completed: (state) => state.config.focusDurationSeconds,
  );

  /// How long the phase in progress is from start to end, pauses aside.
  /// At rest, the next focus round's length.
  int get phaseTotalSeconds => map(
    idle: (state) => state.config.getDurationForPhase(TimerPhase.focus),
    running: (state) =>
        state.totalSeconds ?? state.config.getDurationForPhase(state.phase),
    paused: (state) =>
        state.totalSeconds ?? state.config.getDurationForPhase(state.phase),
    completed: (state) =>
        state.config.getDurationForPhase(state.completedPhase),
  );

  /// A free session's time so far, counting up: the cap
  /// minus what is left of it. 0 when idle or completed.
  int get elapsedSeconds => map(
    idle: (_) => 0,
    running: (state) => kFreeSessionCapSeconds - remainingSeconds,
    paused: (state) => kFreeSessionCapSeconds - state.remainingSeconds,
    completed: (_) => 0,
  );

  /// Which focus round of the cycle this is, from 1: the one running, or for
  /// a break the one it follows.
  int get cycleNumber {
    final phase = map(
      idle: (_) => TimerPhase.focus,
      running: (state) => state.phase,
      paused: (state) => state.phase,
      completed: (state) => state.completedPhase,
    );
    final length = config.focusCycleLength;
    if (phase.isLongBreak) return length;
    final inRound = phase == TimerPhase.focus && !isCompleted;
    return (inRound ? focusCyclesDone + 1 : focusCyclesDone).clamp(1, length);
  }

  /// Where to go on from later, as a paused state: the phase in progress with
  /// what is left of it, or after a finished phase the whole next one. Null
  /// at rest. `CountdownCubit.restorePaused` takes it back.
  CountdownState? get resumePoint => map(
    idle: (_) => null,
    paused: (state) => state,
    running: (state) => CountdownState.paused(
      config: state.config,
      phase: state.phase,
      remainingSeconds: remainingSeconds,
      remainingFocusCycles: state.remainingFocusCycles,
      totalSeconds: phaseTotalSeconds,
    ),
    completed: (state) {
      final length = state.config.focusCycleLength;
      final left = length - state.completedInCycle;
      final (phase, cycles) = state.isCycleComplete
          ? (TimerPhase.longBreak, length)
          : state.completedPhase == TimerPhase.focus
          ? (TimerPhase.shortBreak, left)
          : (TimerPhase.focus, left > 0 ? left : length);
      final seconds = state.config.getDurationForPhase(phase);
      return CountdownState.paused(
        config: state.config,
        phase: phase,
        remainingSeconds: seconds,
        remainingFocusCycles: cycles,
        totalSeconds: seconds,
      );
    },
  );

  int get focusCyclesDone => map(
    idle: (_) => 0,
    running: (state) =>
        state.config.focusCycleLength - state.remainingFocusCycles,
    paused: (state) =>
        state.config.focusCycleLength - state.remainingFocusCycles,
    completed: (state) => state.completedInCycle,
  );
}
