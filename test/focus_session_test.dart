import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:path/path.dart' as p;
import 'package:pomelo_cli/src/config.dart';
import 'package:pomelo_cli/src/errors.dart';
import 'package:pomelo_cli/src/paths.dart';
import 'package:pomelo_cli/src/providers.dart';
import 'package:pomelo_cli/src/session/control.dart';
import 'package:pomelo_cli/src/session/focus_session.dart';
import 'package:pomelo_cli/src/session/session_state.dart';
import 'package:pomelo_cli/src/storage/database.dart';
import 'package:pomelo_cli/src/storage/saved_session.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:riverpod/riverpod.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support.dart';

final _start = DateTime(2027, 1, 4, 9);

const _pomodoro = CountdownConfig(autoStartBreak: true, autoStartFocus: true);
const _free = CountdownConfig(mode: TimerMode.free);

/// A session on fake time, with its own home folder and what it sent.
class _Fixture {
  _Fixture(
    this.async, {
    required CountdownConfig timer,
    Config? config,
    int completedToday = 0,
    String? reminderId,
    Paths? paths,
    bool load = false,
  }) : paths = paths ?? Paths(tempFolder().path) {
    final ref = ProviderContainer(
      overrides: [
        pathsProvider.overrideWithValue(this.paths),
        configProvider.overrideWithValue(config ?? Config()),
        notificationsProvider.overrideWithValue(notifications),
        remindersProvider.overrideWithValue(reminders),
      ],
    );
    addTearDown(ref.dispose);
    cubit = ref.read(countdownCubitProvider);
    final database = ref.read(databaseProvider);
    session = ref.read(
      focusSessionProvider(
        load
            ? SessionSetup.load(database.savedSessions().single)
            : SessionSetup(
                id: 's1',
                presetName: 'test',
                timer: timer,
                completedToday: completedToday,
                taskId: database.taskId('first'),
                taskName: 'first',
                reminderId: reminderId,
              ),
      ),
    );
    session.ended.then((how) => end = how);
    session.start();
    async.flushMicrotasks();
  }

  /// The same session loaded again, by another run of the program.
  _Fixture loadAgain() =>
      _Fixture(async, timer: const CountdownConfig(), paths: paths, load: true);

  List<SavedSession> get saved {
    final database = PomeloDatabase.open(paths.databaseFile);
    try {
      return database.savedSessions();
    } finally {
      database.close();
    }
  }

  final FakeAsync async;
  final Paths paths;
  final notifications = RecordedNotifications();
  final reminders = FakeReminders();
  late final CountdownCubit cubit;
  late final FocusSession session;
  SessionEnd? end;

  void wait({int hours = 0, int minutes = 0, int seconds = 0}) =>
      async.elapse(Duration(hours: hours, minutes: minutes, seconds: seconds));

  void stop() {
    session.stop();
    async.flushMicrotasks();
  }

  List<Row> _select(String sql) {
    final db = sqlite3.open(paths.databaseFile);
    try {
      return db.select(sql).toList();
    } finally {
      db.close();
    }
  }

  /// What was logged: phase, cycle, whole minutes and task.
  List<(String, int, int, String?)> get logged => [
    for (final row in _select(
      'SELECT phase, cycle_number, duration_seconds, name FROM segments '
      'LEFT JOIN tasks ON tasks.id = task_id ORDER BY segments.id',
    ))
      (
        row['phase'] as String,
        row['cycle_number'] as int,
        ((row['duration_seconds'] as int) / 60).round(),
        row['name'] as String?,
      ),
  ];

  Row get row => _select('SELECT * FROM sessions').single;

  int get completions =>
      _select('SELECT COUNT(*) AS n FROM focus_completions').single['n'] as int;

  Map<String, dynamic>? get snapshot {
    final file = File(p.join(paths.stateFile));
    return file.existsSync()
        ? jsonDecode(file.readAsStringSync()) as Map<String, dynamic>
        : null;
  }
}

void _on(
  CountdownConfig timer,
  void Function(_Fixture) body, {
  Config? config,
  int completedToday = 0,
  String? reminderId,
}) => fakeAsync(
  (async) => body(
    _Fixture(
      async,
      timer: timer,
      config: config,
      completedToday: completedToday,
      reminderId: reminderId,
    ),
  ),
  initialTime: _start,
);

void main() {
  group('a Pomodoro session', () {
    test('logs each phase and takes the long break when it is due', () {
      _on(_pomodoro.copyWith(focusCycleLength: 2), (f) {
        f
          ..wait(minutes: 25 + 5 + 25 + 15 + 3)
          ..stop();
        expect(f.logged, [
          ('focus', 1, 25, 'first'),
          ('shortBreak', 1, 5, 'first'),
          ('focus', 2, 25, 'first'),
          ('longBreak', 2, 15, 'first'),
          ('focus', 1, 3, 'first'),
        ]);
        expect(f.completions, 2);
        expect(f.notifications.sent, [
          'Focus complete — starting Short Break',
          'Short Break complete — starting Focus',
          'Focus complete — starting Long Break',
          'Long Break complete — starting Focus',
        ]);
        expect(f.end, SessionEnd.stopped);
        expect(f.row['status'], 'stopped');
        expect(f.row['ended_at'], isNotNull);
      });
    });

    test('goes on from where earlier sessions of the day got to', () {
      _on(_pomodoro, completedToday: 7, (f) {
        expect(f.snapshot, containsPair('cycle_number', 4));
        f.wait(minutes: 26);
        expect(f.snapshot, containsPair('phase', 'longBreak'));
      });
    });

    test('waits for a key when phases do not start by themselves', () {
      _on(const CountdownConfig(), (f) {
        f.wait(minutes: 40);
        expect(f.snapshot, containsPair('status', 'completed'));
        expect(f.notifications.sent, [
          'Focus complete — press n or run `pomelo skip` to continue',
        ]);
        expect(f.session.skip(), 'advanced to Short Break');
        f
          ..wait(minutes: 2)
          ..stop();
        // The wait itself isn't logged.
        expect(f.logged, [
          ('focus', 1, 25, 'first'),
          ('shortBreak', 1, 2, 'first'),
        ]);
      });
    });

    test('a pause is not logged, before or after skipping from it', () {
      _on(_pomodoro, (f) {
        f
          ..wait(minutes: 10)
          ..session.togglePause()
          ..wait(minutes: 30);
        expect(f.snapshot, containsPair('remaining_seconds', 15 * 60));
        f
          ..session.togglePause()
          ..wait(minutes: 4)
          ..session.togglePause()
          ..wait(minutes: 30);
        expect(f.session.skip(), 'skipped to Short Break');
        f.stop();
        expect(f.logged, [('focus', 1, 10, 'first'), ('focus', 1, 4, 'first')]);
        expect(f.completions, 0, reason: 'the round was cut short');
      });
    });

    test('switching splits the time between the tasks', () {
      _on(_pomodoro, reminderId: 'r1', (f) {
        f
          ..wait(minutes: 10)
          ..session.switchTask('second')
          ..wait(seconds: 30)
          ..session.switchTask('third')
          ..wait(minutes: 5)
          ..stop();
        expect(f.logged, [('focus', 1, 10, 'first'), ('focus', 1, 5, 'third')]);
        expect(f.reminders.completed, isEmpty, reason: 'no longer its task');
      });
    });

    test('switching while paused logs nothing more', () {
      _on(_pomodoro, (f) {
        f
          ..wait(minutes: 10)
          ..session.togglePause()
          ..wait(minutes: 10)
          ..session.switchTask('second')
          ..wait(minutes: 10)
          ..stop();
        expect(f.logged, [('focus', 1, 10, 'first')]);
      });
    });

    test('a Mac that slept through the end logs only the round', () {
      var asleep = Duration.zero;
      fakeAsync((async) {
        final fake = clock;
        withClock(Clock(() => fake.now().add(asleep)), () {
          final f = _Fixture(async, timer: _pomodoro)..wait(minutes: 10);
          asleep = const Duration(hours: 3);
          f
            ..wait(minutes: 2)
            ..stop();
          expect(f.logged, [
            ('focus', 1, 25, 'first'),
            ('shortBreak', 1, 2, 'first'),
          ]);
        });
      }, initialTime: _start);
    });

    test('completes its reminder, unless that is off', () {
      for (final on in [true, false]) {
        final config = Config()..completeReminders = on;
        _on(_pomodoro, config: config, reminderId: 'r1', (f) {
          f.stop();
          expect(f.reminders.completed, on ? ['r1'] : isEmpty);
          expect(f.snapshot, isNull);
        });
      }
    });

    test('never sends the free reminder', () {
      _on(_pomodoro.copyWith(freeReminderMinutes: 10), (f) {
        f.wait(minutes: 15);
        expect(f.notifications.sent, isEmpty);
      });
    });
  });

  group('a free session', () {
    final reminding = _free.copyWith(freeReminderMinutes: 45);
    const reminder = "You've been focusing for 45 minutes";

    test('reminds once, and goes on', () {
      _on(reminding, (f) {
        f.wait(minutes: 44);
        expect(f.notifications.sent, isEmpty);
        f.wait(minutes: 2);
        expect(f.notifications.sent, [reminder]);
        f.wait(hours: 2);
        expect(f.notifications.sent, [reminder]);
        expect(f.cubit.state.isRunning, isTrue);
      });
    });

    test('paused time does not count towards the reminder', () {
      _on(reminding, (f) {
        f
          ..wait(minutes: 30)
          ..session.togglePause()
          ..wait(minutes: 60)
          ..session.togglePause()
          ..wait(minutes: 14);
        expect(f.notifications.sent, isEmpty);
        f.wait(minutes: 2);
        expect(f.notifications.sent, [reminder]);
      });
    });

    test('says nothing with the reminder at 0 or notifications off', () {
      final silent = Config()..notificationsEnabled = false;
      _on(_free.copyWith(freeReminderMinutes: 0), (f) {
        f.wait(hours: 3);
        expect(f.notifications.sent, isEmpty);
      });
      _on(reminding, config: silent, (f) {
        f.wait(hours: 3);
        expect(f.notifications.sent, isEmpty);
      });
    });

    test('ends itself at eight hours', () {
      _on(_free, (f) {
        f.wait(hours: 7, minutes: 59, seconds: 58);
        expect(f.end, isNull);
        f.wait(minutes: 10);
        expect(f.end, SessionEnd.capped);
        expect(f.logged, [('focus', 1, 8 * 60, 'first')]);
        expect(f.row['status'], 'completed');
        expect(
          DateTime.parse(f.row['ended_at'] as String).toLocal(),
          _start.add(const Duration(hours: 8)),
        );
        expect(f.snapshot, isNull);
        expect(f.notifications.sent, [
          'Free session reached 8 hours and was stopped',
        ]);
      });
    });

    test('stopped by hand, it logs the time so far', () {
      _on(_free, (f) {
        f
          ..wait(minutes: 12)
          ..stop();
        expect(f.logged, [('focus', 1, 12, 'first')]);
        expect(f.row['status'], 'stopped');
        expect(f.row['focus_minutes'], 0);
      });
    });

    test('has nothing to skip to', () {
      _on(_free, (f) {
        expect(f.session.skip, throwsA(isA<PomeloException>()));
        expect(f.cubit.state.isRunning, isTrue);
      });
    });
  });

  group('loading a session', () {
    test('goes on where it was stopped, as the same session', () {
      final timer = _pomodoro.copyWith(
        focusCycleLength: 2,
        autoStartFocus: false,
      );
      _on(timer, (f) {
        f
          ..wait(minutes: 25 + 5) // the break is over, and waits
          ..session.skip()
          ..wait(minutes: 10)
          ..stop();
        expect(f.session.canLoad, isTrue);
        f.wait(hours: 20);

        final again = f.loadAgain();
        expect(again.session.setup.timer, timer);
        expect(again.session.taskName, 'first');
        expect(again.snapshot, containsPair('cycle_number', 2));
        expect(again.row['status'], 'running');
        expect(again.row['ended_at'], isNull);
        again
          ..wait(minutes: 15 + 3)
          ..stop();
        expect(again.logged, [
          ('focus', 1, 25, 'first'),
          ('shortBreak', 1, 5, 'first'),
          ('focus', 2, 10, 'first'),
          ('focus', 2, 15, 'first'),
          ('longBreak', 2, 3, 'first'),
        ]);
        expect(again.row['status'], 'stopped');
        expect(again.completions, 2);
      });
    });

    test('works when the program was killed, losing a minute at most', () {
      _on(_pomodoro, (f) {
        f.wait(minutes: 10, seconds: 40);
        // Nothing ends it: this is what is on disk if the power goes.
        expect(f.logged, [('focus', 1, 10, 'first')]);
        final position = f.saved.single.position;
        expect(position.phase, TimerPhase.focus);
        expect(position.remainingSeconds, 15 * 60);
      });
    });

    test('keeps the task it was switched to', () {
      _on(_pomodoro, (f) {
        f
          ..wait(minutes: 5)
          ..session.switchTask('second')
          ..stop();
        expect(f.saved.single.taskName, 'second');
      });
    });

    test('a free session goes on counting, and does not remind twice', () {
      _on(_free.copyWith(freeReminderMinutes: 45), (f) {
        f
          ..wait(minutes: 50)
          ..stop();
        final again = f.loadAgain()..wait(minutes: 10);
        expect(again.session.state.elapsedSeconds, 60 * 60);
        expect(again.notifications.sent, isEmpty);
        again.stop();
      });
    });

    test('there is nothing to load from one that barely started', () {
      _on(_pomodoro, (f) {
        f
          ..wait(seconds: 30)
          ..stop();
        expect(f.session.canLoad, isFalse);
        expect(f.saved, isEmpty);
      });
    });

    test('or from a free one that reached its eight hours', () {
      _on(_free, (f) {
        f.wait(hours: 9);
        expect(f.end, SessionEnd.capped);
        expect(f.session.canLoad, isFalse);
        expect(f.saved, isEmpty);
      });
    });
  });

  test('stopping it from another terminal says so', () {
    _on(_pomodoro, (f) {
      var changes = 0;
      f.session.onChange = () => changes++;
      f.session.handle(const ControlCommand('pause'));
      f.async.flushMicrotasks();
      expect(changes, 1, reason: 'the screen follows at once');
      f.session.handle(const ControlCommand('stop'));
      f.async.flushMicrotasks();
      expect(f.end, SessionEnd.stoppedElsewhere);
      expect(f.row['status'], 'stopped');
    });
  });

  test('less than a minute is not logged', () {
    _on(_pomodoro, (f) {
      f
        ..wait(seconds: 59)
        ..stop();
      expect(f.logged, isEmpty);
    });
  });

  test('commands that do not fit are refused', () {
    _on(_pomodoro, (f) {
      void refused(ControlCommand command, String why) => expect(
        f.session.handle(command),
        throwsA(isA<PomeloException>().having((e) => e.message, '', why)),
      );
      refused(const ControlCommand('resume'), 'not paused');
      refused(const ControlCommand('switch', task: ' '), 'task name required');
      refused(const ControlCommand('dance'), 'unknown command: dance');
      f.session.togglePause();
      refused(const ControlCommand('pause'), 'not running');
      f.async.flushMicrotasks();
    });
  });
}
