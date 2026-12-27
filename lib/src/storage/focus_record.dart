import 'package:pomelo_core/pomelo_core.dart';

/// A stretch of focus time with the names of what it went to.
class FocusRecord {
  const FocusRecord({
    required this.log,
    this.taskName,
    this.repoName,
    this.branchName,
  });

  final TimeLogModel log;
  final String? taskName;
  final String? repoName;
  final String? branchName;
}
