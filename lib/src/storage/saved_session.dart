import 'package:pomelo_core/pomelo_core.dart';

/// A session that was stopped or cut off, and where it got to.
class SavedSession {
  const SavedSession({
    required this.id,
    required this.presetName,
    required this.position,
    required this.savedAt,
    this.taskId,
    this.taskName,
    this.branchId,
    this.repoName,
    this.branchName,
  });

  final String id;
  final String presetName;

  /// A paused state, with the session's timer settings.
  final CountdownState position;
  final DateTime savedAt;
  final int? taskId;
  final String? taskName;
  final int? branchId;
  final String? repoName;
  final String? branchName;
}
