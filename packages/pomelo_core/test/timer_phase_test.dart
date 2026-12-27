import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

void main() {
  group('TimerPhase', () {
    group('enum values', () {
      test('should have focus value', () {
        expect(TimerPhase.focus, isNotNull);
      });

      test('should have shortBreak value', () {
        expect(TimerPhase.shortBreak, isNotNull);
      });

      test('should have longBreak value', () {
        expect(TimerPhase.longBreak, isNotNull);
      });
    });
  });

  group('TimerPhaseX extension', () {
    group('isBreak', () {
      test('should return false for focus phase', () {
        expect(TimerPhase.focus.isBreak, isFalse);
      });

      test('should return true for short break phase', () {
        expect(TimerPhase.shortBreak.isBreak, isTrue);
      });

      test('should return true for long break phase', () {
        expect(TimerPhase.longBreak.isBreak, isTrue);
      });
    });

    group('isLongBreak', () {
      test('should return false for focus phase', () {
        expect(TimerPhase.focus.isLongBreak, isFalse);
      });

      test('should return false for short break phase', () {
        expect(TimerPhase.shortBreak.isLongBreak, isFalse);
      });

      test('should return true for long break phase', () {
        expect(TimerPhase.longBreak.isLongBreak, isTrue);
      });
    });

    group('storageKey', () {
      test('should return "focus" for focus phase', () {
        expect(TimerPhase.focus.storageKey, equals('focus'));
      });

      test('should return "break" for short break phase', () {
        expect(TimerPhase.shortBreak.storageKey, equals('break'));
      });

      test('should return "long_break" for long break phase', () {
        expect(TimerPhase.longBreak.storageKey, equals('long_break'));
      });
    });

    group('fromStorage', () {
      test('should parse "focus" to focus phase', () {
        expect(TimerPhaseX.fromStorage('focus'), equals(TimerPhase.focus));
      });

      test('should parse "break" to short break phase', () {
        expect(TimerPhaseX.fromStorage('break'), equals(TimerPhase.shortBreak));
      });

      test('should parse "short_break" to short break phase', () {
        expect(
          TimerPhaseX.fromStorage('short_break'),
          equals(TimerPhase.shortBreak),
        );
      });

      test('should parse "long_break" to long break phase', () {
        expect(
          TimerPhaseX.fromStorage('long_break'),
          equals(TimerPhase.longBreak),
        );
      });

      test('should parse "longBreak" to long break phase', () {
        expect(
          TimerPhaseX.fromStorage('longBreak'),
          equals(TimerPhase.longBreak),
        );
      });

      test('should default to focus for null', () {
        expect(TimerPhaseX.fromStorage(null), equals(TimerPhase.focus));
      });

      test('should default to focus for empty string', () {
        expect(TimerPhaseX.fromStorage(''), equals(TimerPhase.focus));
      });

      test('should default to focus for invalid value', () {
        expect(TimerPhaseX.fromStorage('invalid'), equals(TimerPhase.focus));
      });

      test('should default to focus for unknown value', () {
        expect(
          TimerPhaseX.fromStorage('some_random_value'),
          equals(TimerPhase.focus),
        );
      });
    });

    group('roundtrip storage', () {
      test('focus should survive storage roundtrip', () {
        final phase = TimerPhase.focus;
        final key = phase.storageKey;
        final restored = TimerPhaseX.fromStorage(key);

        expect(restored, equals(phase));
      });

      test('short break should survive storage roundtrip', () {
        final phase = TimerPhase.shortBreak;
        final key = phase.storageKey;
        final restored = TimerPhaseX.fromStorage(key);

        expect(restored, equals(phase));
      });

      test('long break should survive storage roundtrip', () {
        final phase = TimerPhase.longBreak;
        final key = phase.storageKey;
        final restored = TimerPhaseX.fromStorage(key);

        expect(restored, equals(phase));
      });
    });
  });
}
