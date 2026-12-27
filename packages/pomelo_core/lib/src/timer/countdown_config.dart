import 'timer_phase.dart';

/// How the timer runs. Stored by index: append only.
enum TimerMode {
  /// Focus and break phases counting down, in cycles.
  pomodoro,

  /// One session counting up from zero, with no breaks, until stopped or
  /// [kFreeSessionCapSeconds].
  free,
}

/// A free session stops itself after this long, so a forgotten timer can't
/// run on: 8 hours.
const kFreeSessionCapSeconds = 8 * 60 * 60;

/// How the timer counts: durations, cycle length and what starts by itself.
/// Immutable settings, separate from runtime state.
class CountdownConfig {
  const CountdownConfig({
    this.focusDurationSeconds = 1500,
    this.shortBreakDurationSeconds = 300,
    this.longBreakDurationSeconds = 900,
    this.focusCycleLength = 4,
    this.longBreakEnabled = true,
    this.autoStartBreak = false,
    this.autoStartFocus = false,
    this.mode = TimerMode.pomodoro,
    this.freeReminderMinutes,
  });

  final int focusDurationSeconds;
  final int shortBreakDurationSeconds;
  final int longBreakDurationSeconds;

  /// How many focus phases come before a long break.
  final int focusCycleLength;

  /// False makes every break a short one.
  final bool longBreakEnabled;
  final bool autoStartBreak;
  final bool autoStartFocus;
  final TimerMode mode;

  /// In [TimerMode.free], one reminder after this many minutes; null for
  /// none (the default).
  final int? freeReminderMinutes;

  bool get isFree => mode == TimerMode.free;

  /// How long [phase] lasts. A free session's focus phase lasts until the
  /// cap.
  int getDurationForPhase(TimerPhase phase) {
    if (isFree && phase == TimerPhase.focus) return kFreeSessionCapSeconds;
    return switch (phase) {
      TimerPhase.focus => focusDurationSeconds,
      TimerPhase.shortBreak => shortBreakDurationSeconds,
      TimerPhase.longBreak => longBreakDurationSeconds,
    };
  }

  CountdownConfig copyWith({
    int? focusDurationSeconds,
    int? shortBreakDurationSeconds,
    int? longBreakDurationSeconds,
    int? focusCycleLength,
    bool? longBreakEnabled,
    bool? autoStartBreak,
    bool? autoStartFocus,
    TimerMode? mode,
    Object? freeReminderMinutes = _sentinel,
  }) {
    return CountdownConfig(
      focusDurationSeconds: focusDurationSeconds ?? this.focusDurationSeconds,
      shortBreakDurationSeconds:
          shortBreakDurationSeconds ?? this.shortBreakDurationSeconds,
      longBreakDurationSeconds:
          longBreakDurationSeconds ?? this.longBreakDurationSeconds,
      focusCycleLength: focusCycleLength ?? this.focusCycleLength,
      longBreakEnabled: longBreakEnabled ?? this.longBreakEnabled,
      autoStartBreak: autoStartBreak ?? this.autoStartBreak,
      autoStartFocus: autoStartFocus ?? this.autoStartFocus,
      mode: mode ?? this.mode,
      freeReminderMinutes: freeReminderMinutes == _sentinel
          ? this.freeReminderMinutes
          : freeReminderMinutes as int?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CountdownConfig &&
          other.focusDurationSeconds == focusDurationSeconds &&
          other.shortBreakDurationSeconds == shortBreakDurationSeconds &&
          other.longBreakDurationSeconds == longBreakDurationSeconds &&
          other.focusCycleLength == focusCycleLength &&
          other.longBreakEnabled == longBreakEnabled &&
          other.autoStartBreak == autoStartBreak &&
          other.autoStartFocus == autoStartFocus &&
          other.mode == mode &&
          other.freeReminderMinutes == freeReminderMinutes;

  @override
  int get hashCode => Object.hash(
    focusDurationSeconds,
    shortBreakDurationSeconds,
    longBreakDurationSeconds,
    focusCycleLength,
    longBreakEnabled,
    autoStartBreak,
    autoStartFocus,
    mode,
    freeReminderMinutes,
  );
}

const Object _sentinel = Object();
