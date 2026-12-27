class TimerPreset {
  const TimerPreset({
    required this.id,
    required this.name,
    required this.description,
    required this.focusDurationSeconds,
    required this.shortBreakDurationSeconds,
    required this.longBreakDurationSeconds,
    required this.cycleLength,
  });

  final String id;
  final String name;
  final String description;
  final int focusDurationSeconds;
  final int shortBreakDurationSeconds;
  final int longBreakDurationSeconds;
  final int cycleLength;

  static const classic = TimerPreset(
    id: 'classic',
    name: 'Classic',
    description:
        'The original Pomodoro Technique. Short, focused bursts with regular short breaks.',
    focusDurationSeconds: 1500, // 25 min
    shortBreakDurationSeconds: 300, // 5 min
    longBreakDurationSeconds: 900, // 15 min
    cycleLength: 4,
  );

  static const deepWork = TimerPreset(
    id: 'deep_work',
    name: 'Deep Work',
    description:
        'Longer sessions for complex tasks that need sustained concentration.',
    focusDurationSeconds: 3000, // 50 min
    shortBreakDurationSeconds: 600, // 10 min
    longBreakDurationSeconds: 1800, // 30 min
    cycleLength: 3,
  );

  static const sprint = TimerPreset(
    id: 'sprint',
    name: 'Sprint',
    description:
        'Short, high-intensity bursts. Great for quick tasks or warming up.',
    focusDurationSeconds: 900, // 15 min
    shortBreakDurationSeconds: 120, // 2 min
    longBreakDurationSeconds: 900, // 15 min
    cycleLength: 5,
  );

  static const beginner = TimerPreset(
    id: 'beginner',
    name: 'Beginner',
    description:
        'Gentle sessions with longer breaks. A great starting point for building the habit.',
    focusDurationSeconds: 900, // 15 min
    shortBreakDurationSeconds: 480, // 8 min
    longBreakDurationSeconds: 1200, // 20 min
    cycleLength: 3,
  );

  static const hardcore = TimerPreset(
    id: 'hardcore',
    name: 'Hardcore',
    description:
        'Extended deep work blocks for maximum output. Not for the faint-hearted.',
    focusDurationSeconds: 5400, // 90 min
    shortBreakDurationSeconds: 900, // 15 min
    longBreakDurationSeconds: 1800, // 30 min
    cycleLength: 2,
  );

  static const all = [classic, deepWork, sprint, beginner, hardcore];

  /// The preset these durations are exactly, if any. A preset always has
  /// its long break on.
  static TimerPreset? matching({
    required int focusSeconds,
    required int shortBreakSeconds,
    required int longBreakSeconds,
    required int cycleLength,
    required bool longBreakEnabled,
  }) {
    if (!longBreakEnabled) return null;
    for (final preset in all) {
      if (preset.focusDurationSeconds == focusSeconds &&
          preset.shortBreakDurationSeconds == shortBreakSeconds &&
          preset.longBreakDurationSeconds == longBreakSeconds &&
          preset.cycleLength == cycleLength) {
        return preset;
      }
    }
    return null;
  }
}
