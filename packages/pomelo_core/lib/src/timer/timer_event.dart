import 'timer_phase.dart';

/// Base class for all timer-related events
/// Following Open/Closed Principle: sealed for type safety, extensible via subtypes
sealed class TimerEvent {
  const TimerEvent();
}

/// Event fired when a timer phase starts (focus, short break, or long break)
class TimerPhaseStarted extends TimerEvent {
  const TimerPhaseStarted({
    required this.phase,
    required this.duration,
    required this.endTime,
    required this.remainingFocusCycles,
    this.sessionId,
    this.isResume = false,
    this.isFree = false,
    this.freeReminderMinutes,
  });

  final TimerPhase phase;

  /// From now to [endTime]: on a resume, only what was left of the phase.
  final Duration duration;
  final DateTime endTime;
  final int remainingFocusCycles;

  /// UUID shared by all `TimeLogModel` entries produced within one Pomodoro.
  final String? sessionId;

  /// A paused phase going on, not a new one: the time before the pause still
  /// belongs to the current stretch.
  final bool isResume;

  /// A free session: [endTime] is its 8-hour cap, and
  /// [duration] is what is left of it.
  final bool isFree;

  /// "Remind me after" for a free session, in minutes since it started;
  /// null when off.
  final int? freeReminderMinutes;
}

/// Event fired every second during countdown
class TimerTicked extends TimerEvent {
  const TimerTicked({required this.remainingSeconds, required this.endTime});

  final int remainingSeconds;
  final DateTime endTime;
}

/// Event fired when a timer phase completes naturally
class TimerPhaseCompleted extends TimerEvent {
  const TimerPhaseCompleted({
    required this.completedPhase,
    required this.isFocusCycleComplete,
    required this.focusCyclesDone,
    required this.focusDurationSeconds,
    required this.endedAt,
    this.remainingSeconds = 0,
    this.endedEarly = false,
  });

  final TimerPhase completedPhase;
  final bool isFocusCycleComplete;
  final int focusCyclesDone;
  final int focusDurationSeconds;

  /// The actual wall-clock time the phase ended (from the running state),
  /// not clock.now() — so timestamps stay accurate when logging after a
  /// background resume.
  final DateTime endedAt;

  /// Seconds the phase still had when it ended: 0 for a phase that ran out;
  /// more for a free session stopped by hand.
  final int remainingSeconds;

  /// The phase was cut short: a free session the user stopped, rather than one
  /// that reached its cap, or a phase left by `CountdownCubit.skip`.
  final bool endedEarly;
}

/// Event fired when user pauses the timer
class TimerPaused extends TimerEvent {
  const TimerPaused({required this.remainingSeconds, required this.phase});

  final int remainingSeconds;
  final TimerPhase phase;
}

/// Event fired when user stops/resets the timer
class TimerStopped extends TimerEvent {
  const TimerStopped();
}

/// Event fired when user resumes a paused timer
class TimerResumed extends TimerEvent {
  const TimerResumed({
    required this.phase,
    required this.duration,
    required this.endTime,
  });

  final TimerPhase phase;
  final Duration duration;
  final DateTime endTime;
}
