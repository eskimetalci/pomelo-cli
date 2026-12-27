enum TimerPhase { focus, shortBreak, longBreak }

extension TimerPhaseX on TimerPhase {
  bool get isBreak => this != TimerPhase.focus;

  bool get isLongBreak => this == TimerPhase.longBreak;

  String get storageKey {
    switch (this) {
      case TimerPhase.focus:
        return 'focus';
      case TimerPhase.shortBreak:
        return 'break';
      case TimerPhase.longBreak:
        return 'long_break';
    }
  }

  static TimerPhase fromStorage(String? raw) {
    switch (raw) {
      case 'focus':
        return TimerPhase.focus;
      case 'break':
      case 'short_break':
        return TimerPhase.shortBreak;
      case 'long_break':
      case 'longBreak':
        return TimerPhase.longBreak;
      default:
        return TimerPhase.focus;
    }
  }
}
