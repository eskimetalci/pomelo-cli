import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pomelo_core/pomelo_core.dart';
import 'package:sqlite3/sqlite3.dart';

import '../errors.dart';
import 'focus_record.dart';
import 'saved_session.dart';
import 'stored_time.dart';

/// Pomelo's SQLite database: repos, branches, tasks, sessions and the
/// stretches of time that tie them together.
class PomeloDatabase {
  PomeloDatabase._(this._db);

  /// Opens the database at [path], creating it if needed.
  factory PomeloDatabase.open(String path) {
    final db = sqlite3.open(path);
    try {
      db
        // `pomelo stats` can read while a session writes.
        ..execute('PRAGMA busy_timeout = 2000')
        ..execute('PRAGMA foreign_keys = ON')
        ..execute(_schema);
      _upgrade(db, path);
    } catch (_) {
      db.close();
      rethrow;
    }
    return PomeloDatabase._(db);
  }

  final Database _db;

  void close() => _db.close();

  int repoId({required String path, required String name}) => _idOf(
    'SELECT id FROM repos WHERE path = ?',
    [path],
    'INSERT INTO repos (path, name) VALUES (?, ?)',
    [path, name],
  );

  int branchId({required int repoId, required String name}) => _idOf(
    'SELECT id FROM branches WHERE repo_id = ? AND name = ?',
    [repoId, name],
    'INSERT INTO branches (repo_id, name) VALUES (?, ?)',
    [repoId, name],
  );

  /// The task called [name], whatever its case. [reminderId] is kept with a
  /// task made here.
  int taskId(String name, {String? reminderId}) {
    final normalized = name.trim().toLowerCase();
    return _idOf(
      'SELECT id FROM tasks WHERE name_normalized = ?',
      [normalized],
      'INSERT INTO tasks (name, name_normalized, reminder_id) VALUES (?, ?, ?)',
      [name, normalized, reminderId],
    );
  }

  int _idOf(
    String find,
    List<Object?> findArgs,
    String insert,
    List<Object?> insertArgs,
  ) {
    final rows = _db.select(find, findArgs);
    if (rows.isNotEmpty) return rows.first['id'] as int;
    _db.execute(insert, insertArgs);
    return _db.lastInsertRowId;
  }

  void createSession({
    required String id,
    required String presetName,
    required CountdownConfig timer,
    required DateTime startedAt,
  }) {
    // A free session has no phases to give a length.
    int minutes(int seconds) => timer.isFree ? 0 : seconds ~/ 60;
    _db.execute(
      '''
      INSERT INTO sessions
        (session_uid, preset_name, focus_minutes, short_break_minutes,
         long_break_minutes, cycle_length, started_at, status)
      VALUES (?, ?, ?, ?, ?, ?, ?, 'running')''',
      [
        id,
        presetName,
        minutes(timer.focusDurationSeconds),
        minutes(timer.shortBreakDurationSeconds),
        minutes(timer.longBreakDurationSeconds),
        timer.isFree ? 0 : timer.focusCycleLength,
        toStoredTime(startedAt),
      ],
    );
  }

  /// Closes a session with [status], `completed` or `stopped`.
  void endSession(String id, {required DateTime at, required String status}) =>
      _db.execute(
        'UPDATE sessions SET ended_at = ?, status = ? WHERE session_uid = ?',
        [toStoredTime(at), status, id],
      );

  /// Opens a session again that ended, or that was cut off.
  void reopenSession(String id) => _db.execute(
    "UPDATE sessions SET ended_at = NULL, status = 'running' "
    'WHERE session_uid = ?',
    [id],
  );

  /// Keeps where a session is, so it can go on later. [position] is a paused
  /// state.
  void savePosition(
    String sessionId, {
    required CountdownState position,
    required DateTime at,
    int? taskId,
    int? branchId,
  }) {
    final timer = position.config;
    final (phase, cycles) = position.maybeMap(
      paused: (state) => (state.phase, state.remainingFocusCycles),
      orElse: () => throw ArgumentError.value(position, 'position'),
    );
    _db.execute(
      '''
      INSERT OR REPLACE INTO saved_positions
        (session_uid, phase, remaining_seconds, phase_seconds,
         remaining_focus_cycles, long_break_enabled, auto_start_break,
         auto_start_focus, remind_after_minutes, task_id, branch_id, saved_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        sessionId,
        phase.name,
        position.remainingSeconds,
        position.phaseTotalSeconds,
        cycles,
        timer.longBreakEnabled ? 1 : 0,
        timer.autoStartBreak ? 1 : 0,
        timer.autoStartFocus ? 1 : 0,
        timer.freeReminderMinutes,
        taskId,
        branchId,
        toStoredTime(at),
      ],
    );
  }

  void forgetPosition(String sessionId) => _db.execute(
    'DELETE FROM saved_positions WHERE session_uid = ?',
    [sessionId],
  );

  /// The sessions that can go on, the latest first.
  List<SavedSession> savedSessions({int limit = 8}) {
    final rows = _db.select(
      '''
      SELECT p.*, s.preset_name, s.focus_minutes, s.short_break_minutes,
             s.long_break_minutes, s.cycle_length,
             t.name AS task, r.name AS repo, b.name AS branch
      FROM saved_positions p
      JOIN sessions s ON s.session_uid = p.session_uid
      LEFT JOIN tasks t ON t.id = p.task_id
      LEFT JOIN branches b ON b.id = p.branch_id
      LEFT JOIN repos r ON r.id = b.repo_id
      ORDER BY p.saved_at DESC
      LIMIT ?''',
      [limit],
    );
    return [for (final row in rows) _savedSession(row)];
  }

  static SavedSession _savedSession(Row row) {
    int number(String column) => row[column] as int;
    // A free session has no phases, and so no cycle.
    final timer = number('cycle_length') == 0
        ? CountdownConfig(
            mode: TimerMode.free,
            freeReminderMinutes: row['remind_after_minutes'] as int?,
          )
        : CountdownConfig(
            focusDurationSeconds: 60 * number('focus_minutes'),
            shortBreakDurationSeconds: 60 * number('short_break_minutes'),
            longBreakDurationSeconds: 60 * number('long_break_minutes'),
            focusCycleLength: number('cycle_length'),
            longBreakEnabled: number('long_break_enabled') == 1,
            autoStartBreak: number('auto_start_break') == 1,
            autoStartFocus: number('auto_start_focus') == 1,
          );
    return SavedSession(
      id: row['session_uid'] as String,
      presetName: row['preset_name'] as String,
      position: CountdownState.paused(
        config: timer,
        phase: TimerPhase.values.byName(row['phase'] as String),
        remainingSeconds: number('remaining_seconds'),
        remainingFocusCycles: number('remaining_focus_cycles'),
        totalSeconds: number('phase_seconds'),
      ),
      savedAt: fromStoredTime(row['saved_at'] as String),
      taskId: row['task_id'] as int?,
      taskName: row['task'] as String?,
      branchId: row['branch_id'] as int?,
      repoName: row['repo'] as String?,
      branchName: row['branch'] as String?,
    );
  }

  /// Logs a stretch of time in [phase] of a session and returns its id.
  int addLog({
    required String sessionId,
    required TimerPhase phase,
    required int cycleNumber,
    required DateTime startedAt,
    required DateTime endedAt,
    int? taskId,
    int? branchId,
  }) {
    _db.execute(
      '''
      INSERT INTO segments
        (session_uid, task_id, branch_id, phase, cycle_number,
         started_at, ended_at, duration_seconds)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        sessionId,
        taskId,
        branchId,
        phase.name,
        cycleNumber,
        toStoredTime(startedAt),
        toStoredTime(endedAt),
        endedAt.difference(startedAt).inSeconds,
      ],
    );
    return _db.lastInsertRowId;
  }

  /// Moves the end of a stretch that is still going on.
  void extendLog(
    int id, {
    required DateTime startedAt,
    required DateTime endedAt,
  }) => _db.execute(
    'UPDATE segments SET ended_at = ?, duration_seconds = ? WHERE id = ?',
    [toStoredTime(endedAt), endedAt.difference(startedAt).inSeconds, id],
  );

  bool hasLogs(String sessionId) => _db.select(
    'SELECT 1 FROM segments WHERE session_uid = ? LIMIT 1',
    [sessionId],
  ).isNotEmpty;

  /// Every stretch of focus that started at or after [since], oldest first.
  List<FocusRecord> focusSince(DateTime since) {
    final rows = _db.select(
      '''
      SELECT s.id, s.session_uid, s.task_id, s.started_at, s.ended_at,
             t.name AS task, r.name AS repo, b.name AS branch
      FROM segments s
      LEFT JOIN tasks t ON t.id = s.task_id
      LEFT JOIN branches b ON b.id = s.branch_id
      LEFT JOIN repos r ON r.id = b.repo_id
      WHERE s.phase = 'focus' AND s.started_at >= ?
      ORDER BY s.started_at''',
      [toStoredTime(since)],
    );
    return [
      for (final row in rows)
        FocusRecord(
          log: TimeLogModel(
            id: '${row['id']}',
            sessionId: row['session_uid'] as String,
            taskId: row['task_id']?.toString(),
            startedAt: fromStoredTime(row['started_at'] as String),
            endedAt: fromStoredTime(row['ended_at'] as String),
          ),
          taskName: row['task'] as String?,
          repoName: row['repo'] as String?,
          branchName: row['branch'] as String?,
        ),
    ];
  }

  /// Notes that a focus phase of the session ran to its end, so the place in
  /// the cycle carries over to the day's next session.
  void addFocusCompletion(String sessionId, {required DateTime at}) =>
      _db.execute(
        'INSERT INTO focus_completions (session_uid, completed_at) '
        'VALUES (?, ?)',
        [sessionId, toStoredTime(at)],
      );

  int focusCompletionsSince(DateTime since) =>
      _db.select(
            'SELECT COUNT(*) AS n FROM focus_completions '
            'WHERE completed_at >= ?',
            [toStoredTime(since)],
          ).first['n']
          as int;

  /// Version 1 stores times as UTC text. Before it, the Go version wrote its
  /// own format in local time.
  static void _upgrade(Database db, String path) {
    if (db.userVersion >= 1) return;

    const columns = {
      'sessions': ['started_at', 'ended_at'],
      'segments': ['started_at', 'ended_at'],
      'focus_completions': ['completed_at'],
    };
    final updates = <(String, List<Object?>)>[];
    columns.forEach((table, names) {
      for (final name in names) {
        for (final row in db.select(
          'SELECT id, $name AS time FROM $table WHERE $name IS NOT NULL',
        )) {
          final time = row['time'] as String;
          final DateTime parsed;
          try {
            parsed = fromStoredTime(time);
          } on FormatException {
            throw PomeloException(
              "can't read the time \"$time\" in $table of $path; "
              'nothing was changed',
            );
          }
          updates.add((
            'UPDATE $table SET $name = ? WHERE id = ?',
            [toStoredTime(parsed), row['id']],
          ));
        }
      }
    });

    if (updates.isNotEmpty) {
      final backup = p.join(p.dirname(path), 'pomelo-before-dart.db');
      if (!File(backup).existsSync()) db.execute('VACUUM INTO ?', [backup]);
    }
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final (sql, args) in updates) {
        db.execute(sql, args);
      }
      db
        ..userVersion = 1
        ..execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}

const _schema = '''
CREATE TABLE IF NOT EXISTS repos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  path TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS branches (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  repo_id INTEGER NOT NULL REFERENCES repos(id),
  name TEXT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(repo_id, name)
);

CREATE TABLE IF NOT EXISTS tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  name_normalized TEXT NOT NULL UNIQUE,
  reminder_id TEXT,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_uid TEXT NOT NULL UNIQUE,
  preset_name TEXT NOT NULL,
  focus_minutes INTEGER NOT NULL,
  short_break_minutes INTEGER NOT NULL,
  long_break_minutes INTEGER NOT NULL,
  cycle_length INTEGER NOT NULL,
  started_at DATETIME NOT NULL,
  ended_at DATETIME,
  status TEXT NOT NULL DEFAULT 'running'
);

CREATE TABLE IF NOT EXISTS segments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_uid TEXT NOT NULL REFERENCES sessions(session_uid),
  task_id INTEGER REFERENCES tasks(id),
  branch_id INTEGER REFERENCES branches(id),
  phase TEXT NOT NULL,
  cycle_number INTEGER NOT NULL,
  started_at DATETIME NOT NULL,
  ended_at DATETIME NOT NULL,
  duration_seconds INTEGER NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- One row per Pomodoro focus phase that ran to its end, so the position
-- in the cycle can carry over from one session to the next within a day.
CREATE TABLE IF NOT EXISTS focus_completions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_uid TEXT NOT NULL REFERENCES sessions(session_uid),
  completed_at DATETIME NOT NULL
);

-- Where a session that isn't over got to, so it can be loaded and go on.
CREATE TABLE IF NOT EXISTS saved_positions (
  session_uid TEXT PRIMARY KEY REFERENCES sessions(session_uid),
  phase TEXT NOT NULL,
  remaining_seconds INTEGER NOT NULL,
  phase_seconds INTEGER NOT NULL,
  remaining_focus_cycles INTEGER NOT NULL,
  long_break_enabled INTEGER NOT NULL,
  auto_start_break INTEGER NOT NULL,
  auto_start_focus INTEGER NOT NULL,
  remind_after_minutes INTEGER,
  task_id INTEGER REFERENCES tasks(id),
  branch_id INTEGER REFERENCES branches(id),
  saved_at DATETIME NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_focus_completions_at ON focus_completions(completed_at);
CREATE INDEX IF NOT EXISTS idx_segments_session ON segments(session_uid);
CREATE INDEX IF NOT EXISTS idx_segments_task    ON segments(task_id);
CREATE INDEX IF NOT EXISTS idx_segments_branch  ON segments(branch_id);
CREATE INDEX IF NOT EXISTS idx_segments_started ON segments(started_at);
''';
