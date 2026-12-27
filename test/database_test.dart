import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pomelo_cli/src/errors.dart';
import 'package:pomelo_cli/src/storage/database.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late String path;
  setUp(() => path = tempFile('pomelo.db'));

  PomeloDatabase open() {
    final database = PomeloDatabase.open(path);
    addTearDown(database.close);
    return database;
  }

  void addSession(PomeloDatabase database, DateTime at) =>
      database.createSession(
        id: 's1',
        presetName: 'classic',
        timer: const CountdownConfig(),
        startedAt: at,
      );

  test('counts focus completions only from the given time', () {
    final today = DateTime(2026, 6, 10);
    final database = open();
    addSession(database, today);
    for (final hours in [-2, 9, 10]) {
      database.addFocusCompletion('s1', at: today.add(Duration(hours: hours)));
    }
    expect(database.focusCompletionsSince(today), 2);
  });

  test('gives back focus with its task, repo and branch', () {
    final at = DateTime(2026, 6, 10, 9);
    final database = open();
    addSession(database, at);
    final taskId = database.taskId('Fix login');
    final branchId = database.branchId(
      repoId: database.repoId(path: '/x/repo', name: 'repo'),
      name: 'main',
    );
    void log(TimerPhase phase, int minutes) => database.addLog(
      sessionId: 's1',
      phase: phase,
      cycleNumber: 1,
      startedAt: at,
      endedAt: at.add(Duration(minutes: minutes)),
      taskId: taskId,
      branchId: branchId,
    );
    log(TimerPhase.focus, 25);
    log(TimerPhase.shortBreak, 5);

    final record = database.focusSince(at).single;
    expect(record.log.durationSeconds, 25 * 60);
    expect(record.log.startedAt.toLocal(), at);
    expect(record.log.sessionId, 's1');
    expect(record.taskName, 'Fix login');
    expect((record.repoName, record.branchName), ('repo', 'main'));
    expect(database.focusSince(at.add(const Duration(seconds: 1))), isEmpty);
  });

  test('names are looked up, not added twice', () {
    final database = open();
    expect(database.taskId('Fix login'), database.taskId(' fix LOGIN'));
    final repo = database.repoId(path: '/x', name: 'x');
    expect(database.repoId(path: '/x', name: 'x'), repo);
    expect(
      database.branchId(repoId: repo, name: 'main'),
      database.branchId(repoId: repo, name: 'main'),
    );
  });

  group('a database from the Go version', () {
    const start = '2026-12-27 00:30:00.386069405 +0100 CET m=+0.009988523';
    const end = '2026-12-27 00:55:00.386069405 +0100 CET m=+1500.009988523';

    void seed({String startedAt = start}) {
      PomeloDatabase.open(path).close();
      final db = sqlite3.open(path)..userVersion = 0;
      db
        ..execute(
          'INSERT INTO sessions VALUES '
          "(1, 's1', 'classic', 25, 5, 15, 4, ?, NULL, 'running')",
          [startedAt],
        )
        ..execute(
          'INSERT INTO segments (session_uid, phase, cycle_number, '
          'started_at, ended_at, duration_seconds) '
          "VALUES ('s1', 'focus', 1, ?, ?, 1500)",
          [startedAt, end],
        )
        ..execute(
          'INSERT INTO focus_completions (session_uid, completed_at) '
          "VALUES ('s1', ?)",
          [end],
        )
        ..close();
    }

    File backup() => File(p.join(p.dirname(path), 'pomelo-before-dart.db'));

    test('keeps its times, with a copy of how it was', () {
      seed();
      final database = open();
      final since = DateTime.utc(2026, 12, 26, 23);
      final log = database.focusSince(since).single.log;
      expect(log.startedAt, DateTime.utc(2026, 12, 26, 23, 30, 0, 386));
      expect(log.durationSeconds, 1500);
      expect(database.focusCompletionsSince(since), 1);

      final before = sqlite3.open(backup().path);
      addTearDown(before.close);
      expect(
        before.select('SELECT started_at AS t FROM segments').first['t'],
        start,
      );
    });

    test('is converted once', () {
      seed();
      open();
      backup().deleteSync();
      open();
      expect(backup().existsSync(), isFalse);
    });

    test('is left alone when a time makes no sense', () {
      seed(startedAt: 'yesterday');
      expect(() => PomeloDatabase.open(path), throwsA(isA<PomeloException>()));
      final db = sqlite3.open(path);
      addTearDown(db.close);
      expect(db.userVersion, 0);
      expect(db.select('SELECT ended_at AS t FROM segments').first['t'], end);
    });
  });

  test('a new database needs no copy', () {
    open();
    expect(File(path).parent.listSync(), hasLength(1));
  });
}
