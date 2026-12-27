import 'dart:convert';
import 'dart:io';

import 'package:pomelo_core/pomelo_core.dart';

/// Time in the running phase, to more than the whole seconds the timer
/// itself counts in.
extension PreciseTime on CountdownState {
  Duration remainingAt(DateTime now) => map(
    idle: (_) => Duration.zero,
    completed: (_) => Duration.zero,
    paused: (state) => Duration(seconds: state.remainingSeconds),
    running: (state) {
      final left = state.endTime.difference(now);
      return left.isNegative ? Duration.zero : left;
    },
  );

  /// A free session's time so far, pauses left out.
  Duration elapsedAt(DateTime now) => isRunning || isPaused
      ? const Duration(seconds: kFreeSessionCapSeconds) - remainingAt(now)
      : Duration.zero;

  /// The phase running, paused or just finished.
  TimerPhase get phase => map(
    idle: (_) => TimerPhase.focus,
    running: (state) => state.phase,
    paused: (state) => state.phase,
    completed: (state) => state.completedPhase,
  );

  String get statusName => map(
    idle: (_) => 'stopped',
    running: (_) => 'running',
    paused: (_) => 'paused',
    completed: (_) => 'completed',
  );
}

/// A running session as `pomelo status` sees it from another terminal,
/// written to a file whenever something changes.
class SessionSnapshot {
  const SessionSnapshot({
    required this.pid,
    required this.sessionId,
    required this.presetName,
    required this.timer,
    this.taskName,
    this.repoName,
    this.branchName,
  });

  final int pid;
  final String sessionId;
  final String presetName;
  final CountdownState timer;
  final String? taskName;
  final String? repoName;
  final String? branchName;

  Map<String, Object?> toJson() => {
    'pid': pid,
    'session_uid': sessionId,
    'preset_name': presetName,
    'mode': timer.config.mode.name,
    'phase': timer.phase.name,
    'status': timer.statusName,
    'cycle_number': timer.cycleNumber,
    'cycle_length': timer.config.focusCycleLength,
    'task_name': ?taskName,
    'repo_name': ?repoName,
    'branch_name': ?branchName,
    'phase_ends_at': ?timer
        .mapOrNull(running: (state) => state.endTime)
        ?.toUtc()
        .toIso8601String(),
    'remaining_seconds': ?timer.mapOrNull(
      paused: (state) => state.remainingSeconds,
    ),
  };
}

/// What [SessionSnapshot] wrote, read back.
class SavedSnapshot {
  SavedSnapshot._(this._json);

  final Map<String, dynamic> _json;

  int get pid => _json['pid'] as int;
  bool get isFree => _json['mode'] == TimerMode.free.name;
  TimerPhase get phase => TimerPhase.values.byName(_json['phase'] as String);
  String get status => _json['status'] as String;
  int get cycleNumber => _json['cycle_number'] as int;
  int get cycleLength => _json['cycle_length'] as int;
  String? get taskName => _json['task_name'] as String?;
  String? get repoName => _json['repo_name'] as String?;
  String? get branchName => _json['branch_name'] as String?;

  Duration remainingAt(DateTime now) {
    final seconds = _json['remaining_seconds'] as int?;
    if (seconds != null) return Duration(seconds: seconds);
    final endsAt = _json['phase_ends_at'] as String?;
    if (endsAt == null || status != 'running') return Duration.zero;
    final left = DateTime.parse(endsAt).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  Duration elapsedAt(DateTime now) =>
      const Duration(seconds: kFreeSessionCapSeconds) - remainingAt(now);
}

/// The file a running session keeps its snapshot in.
class SnapshotFile {
  const SnapshotFile(this.path);

  final String path;

  /// Null when no session left one, or it can't be read.
  SavedSnapshot? read() {
    try {
      final json = jsonDecode(File(path).readAsStringSync());
      return json is Map<String, dynamic> ? SavedSnapshot._(json) : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Writes beside the file and renames over it, so a reader never sees half
  /// of it.
  void write(SessionSnapshot snapshot) {
    File('$path.tmp')
      ..writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(snapshot.toJson()),
      )
      ..renameSync(path);
  }

  void clear() {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  }
}
