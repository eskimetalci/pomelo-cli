import '../storage/focus_record.dart';

/// One row of a breakdown: a branch or a task, and the time that went to it.
class Breakdown {
  const Breakdown(this.label, this.seconds, this.sessions);

  final String label;
  final int seconds;
  final int sessions;
}

/// Focus time added up, in total and by branch and task.
class Summary {
  const Summary({
    required this.seconds,
    required this.sessions,
    required this.longestSeconds,
    required this.byBranch,
    required this.byTask,
  });

  factory Summary.of(List<FocusRecord> records) {
    var seconds = 0;
    var longest = 0;
    for (final record in records) {
      final duration = record.log.durationSeconds;
      seconds += duration;
      if (duration > longest) longest = duration;
    }
    return Summary(
      seconds: seconds,
      sessions: _sessions(records),
      longestSeconds: longest,
      byBranch: _breakdown(records, _branchLabel),
      byTask: _breakdown(records, (r) => r.taskName ?? '(no task)'),
    );
  }

  final int seconds;
  final int sessions;
  final int longestSeconds;
  final List<Breakdown> byBranch;
  final List<Breakdown> byTask;

  int get averageSeconds => sessions == 0 ? 0 : seconds ~/ sessions;

  static int _sessions(Iterable<FocusRecord> records) =>
      {for (final r in records) r.log.sessionId}.length;

  static String _branchLabel(FocusRecord record) {
    final FocusRecord(:repoName, :branchName) = record;
    if (branchName == null) return '(no branch)';
    return repoName == null ? branchName : '$repoName:$branchName';
  }

  /// The most time first.
  static List<Breakdown> _breakdown(
    List<FocusRecord> records,
    String Function(FocusRecord) labelOf,
  ) {
    final groups = <String, List<FocusRecord>>{};
    for (final record in records) {
      groups.putIfAbsent(labelOf(record), () => []).add(record);
    }
    return [
      for (final MapEntry(key: label, value: group) in groups.entries)
        Breakdown(
          label,
          group.fold(0, (sum, r) => sum + r.log.durationSeconds),
          _sessions(group),
        ),
    ]..sort((a, b) {
      final byTime = b.seconds.compareTo(a.seconds);
      return byTime != 0 ? byTime : a.label.compareTo(b.label);
    });
  }
}
