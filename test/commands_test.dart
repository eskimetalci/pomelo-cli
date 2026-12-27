import 'dart:io';

import 'package:pomelo_cli/pomelo_cli.dart';
import 'package:pomelo_cli/src/paths.dart';
import 'package:pomelo_cli/src/platform/reminders.dart';
import 'package:pomelo_cli/src/providers.dart';
import 'package:pomelo_cli/src/session/control.dart';
import 'package:pomelo_cli/src/session/session_state.dart';
import 'package:pomelo_cli/src/storage/database.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late Paths paths;
  setUp(() => paths = Paths(tempFolder().path));

  Future<(int, String, String)> pomelo(
    List<String> args, {
    List<Reminder> reminders = const [],
  }) async {
    final (out, errors) = (StringBuffer(), StringBuffer());
    final code = await runPomelo(
      args,
      errors: errors,
      overrides: [
        outputProvider.overrideWithValue(out),
        pathsProvider.overrideWithValue(paths),
        remindersProvider.overrideWithValue(FakeReminders(reminders)),
      ],
    );
    return (code, out.toString(), errors.toString());
  }

  group('stats', () {
    setUp(() {
      final at = DateTime.now().subtract(const Duration(days: 2));
      final database = PomeloDatabase.open(paths.databaseFile);
      final repo = database.repoId(path: '/x/repo', name: 'repo');
      void log(String session, String? task, String? branch, int seconds) =>
          database.addLog(
            sessionId: session,
            phase: TimerPhase.focus,
            cycleNumber: 1,
            startedAt: at,
            endedAt: at.add(Duration(seconds: seconds)),
            taskId: task == null ? null : database.taskId(task),
            branchId: branch == null
                ? null
                : database.branchId(repoId: repo, name: branch),
          );
      for (final id in ['s1', 's2']) {
        database.createSession(
          id: id,
          presetName: 'classic',
          timer: const CountdownConfig(),
          startedAt: at,
        );
      }
      log('s1', 'fix login bug', 'main', 1500);
      log('s2', null, 'feature/x', 3900);
      log('s2', null, null, 60);
      database.close();
    });

    test('adds up a range, by branch and task', () async {
      expect(await pomelo(['stats', 'week']), (
        0,
        '''
Focus time (week)
  Total:    1h 31m
  Sessions: 2
  Avg:      45m
  Longest:  1h 05m

By branch:
┌────────────────┬────────┬──────────┐
│     LABEL      │  TIME  │ SESSIONS │
├────────────────┼────────┼──────────┤
│ repo:feature/x │ 1h 05m │ 1        │
│ repo:main      │ 25m    │ 1        │
│ (no branch)    │ 1m     │ 1        │
└────────────────┴────────┴──────────┘

By task:
┌───────────────┬────────┬──────────┐
│     LABEL     │  TIME  │ SESSIONS │
├───────────────┼────────┼──────────┤
│ (no task)     │ 1h 06m │ 1        │
│ fix login bug │ 25m    │ 1        │
└───────────────┴────────┴──────────┘
''',
        '',
      ));
    });

    test('can be one breakdown of one repo, and `st`', () async {
      final (code, out, _) = await pomelo([
        'st',
        'month',
        '--by',
        'task',
        '--repo',
        'repo',
      ]);
      expect(code, 0);
      expect(out, startsWith('Focus time (month): 1h 30m across 2 sessions\n'));
      expect(out, isNot(contains('By branch')));
    });

    test('says when there is nothing', () async {
      final (_, out, _) = await pomelo(['stats', 'today']);
      expect(out, contains('(no focus segments logged)'));
    });

    test('refuses what it does not know', () async {
      expect((await pomelo(['stats', 'year'])).$1, 1);
      expect((await pomelo(['stats', '--by', 'mood'])).$1, 1);
      expect((await pomelo(['stats', 'today', 'week'])).$1, 64);
    });
  });

  group('config', () {
    test('a value set is a value got', () async {
      for (final (key, value) in [
        ('default_preset', 'sprint'),
        ('auto_start_break', 'false'),
        ('auto_start_focus', 'false'),
        ('long_break_enabled', 'false'),
        ('keep_awake', 'true'),
        ('free.remind_after_minutes', '90'),
        ('reminders.enabled', 'false'),
        ('reminders.complete_on_session_end', 'false'),
        ('notifications.enabled', 'false'),
      ]) {
        expect(await pomelo(['config', 'set', key, value]), (0, '', ''));
        expect(await pomelo(['config', 'get', key]), (0, '$value\n', ''));
      }
      expect((await pomelo(['config', 'get', 'auto_advance'])).$2, 'false\n');
    });

    test('a bad value changes nothing', () async {
      for (final args in [
        ['default_preset', 'nope'],
        ['free.remind_after_minutes', 'soon'],
        ['keep_awake', 'perhaps'],
        ['nope', 'true'],
      ]) {
        final (code, _, error) = await pomelo(['config', 'set', ...args]);
        expect(code, 1);
        expect(error, startsWith('Error: '));
      }
      expect((await pomelo(['config', 'get', 'keep_awake'])).$2, 'false\n');
    });

    test('presets marks the default one', () async {
      await pomelo(['config', 'set', 'default_preset', 'deepWork']);
      final (_, out, _) = await pomelo(['presets']);
      expect(
        out.split('\n').firstWhere((line) => line.startsWith('*')),
        '* deepWork   focus=50m short_break=10m long_break=30m cycle=3',
      );
    });
  });

  test('start refuses options that do not go together', () async {
    for (final (args, why) in [
      (['--free', '--focus', '3'], "--focus doesn't apply to a free session"),
      (['--remind-after', '3'], '--remind-after only applies with --free'),
      (['--free', '--remind-after', '-1'], '--remind-after must be'),
      (['--focus', '0'], '--focus must be a whole number, 1 or more'),
      (['--preset', 'nope'], 'unknown preset "nope"'),
    ]) {
      final (code, _, error) = await pomelo(['start', ...args]);
      expect(code, 1, reason: '$args');
      expect(error, contains(why));
    }
  });

  test('lists reminders', () async {
    final (_, out, _) = await pomelo(
      ['reminders', 'list'],
      reminders: [const Reminder(id: '1', title: 'Milk', list: 'Home')],
    );
    expect(out, '${'Milk'.padRight(40)} [Home]\n');
  });

  group('with a session in another terminal', () {
    late List<String> received;
    setUp(() async {
      received = [];
      final server = await ControlServer.start(paths.socketFile, (
        command,
      ) async {
        received.add('${command.name} ${command.task}');
        return 'skipped to Focus';
      });
      addTearDown(server.close);
      SnapshotFile(paths.stateFile).write(
        SessionSnapshot(
          pid: 42,
          sessionId: 's1',
          presetName: 'classic',
          timer: const CountdownState.paused(
            config: CountdownConfig(),
            phase: TimerPhase.focus,
            remainingSeconds: 754,
            remainingFocusCycles: 3,
          ),
          taskName: 'fix it',
          repoName: 'repo',
          branchName: 'main',
        ),
      );
    });

    test('status shows it', () async {
      expect(await pomelo(['status']), (
        0,
        'Phase:     focus (cycle 2/4)\n'
            'Status:    paused\n'
            'Remaining: 12:34\n'
            'Task:      fix it\n'
            'Branch:    main (repo)\n',
        '',
      ));
    });

    test('commands reach it', () async {
      expect((await pomelo(['pause'])).$2, 'Paused.\n');
      expect((await pomelo(['resume'])).$2, 'Resumed.\n');
      expect((await pomelo(['skip'])).$2, 'skipped to Focus\n');
      expect(
        (await pomelo(['switch', 'new', 'task'])).$2,
        'Switched to task "new task".\n',
      );
      expect((await pomelo(['stop'])).$2, 'Stopped.\n');
      expect(received, [
        'pause null',
        'resume null',
        'skip null',
        'switch new task',
        'stop null',
      ]);
    });

    test('a second one is refused', () async {
      final (code, _, error) = await pomelo(['start']);
      expect(code, 1);
      expect(error, contains('already running (pid 42)'));
    });
  });

  test('what a killed session left is cleared away', () async {
    File(paths.stateFile).writeAsStringSync(
      '{"pid": 1, "mode": "pomodoro", "phase": "focus", "status": "running"}',
    );
    expect((await pomelo(['status'])).$2, 'No session running.\n');
    expect(File(paths.stateFile).existsSync(), isFalse);
    final (code, _, error) = await pomelo(['pause']);
    expect(code, 1);
    expect(error, contains('no focus session is currently running'));
  });
}
