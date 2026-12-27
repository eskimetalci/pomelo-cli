import 'package:clock/clock.dart';

import '../errors.dart';
import '../format.dart';
import '../providers.dart';
import '../stats/ranges.dart';
import '../stats/render.dart';
import '../stats/summary.dart';
import 'pomelo_command.dart';

class StatsCommand extends PomeloCommand {
  StatsCommand(super.ref) {
    argParser
      ..addOption(
        'by',
        help: 'Restrict output to one breakdown: branch or task.',
      )
      ..addOption('repo', help: 'Filter to segments from one repo.');
  }

  @override
  final name = 'stats';

  @override
  final aliases = ['st'];

  @override
  final description = 'Show focus-time statistics (default: today).';

  @override
  String get invocation => 'pomelo stats [today|week|month]';

  @override
  void run() {
    final range = arguments(max: 1).firstOrNull ?? 'today';
    final since = rangeStart(range, clock.now());
    final by = argResults!.option('by')?.toLowerCase() ?? '';
    if (!const ['', 'branch', 'task'].contains(by)) {
      throw PomeloException(
        'unknown --by value "$by" (expected branch or task)',
      );
    }

    final repo = argResults!.option('repo');
    final summary = Summary.of([
      for (final record in ref.read(databaseProvider).focusSince(since))
        if (repo == null || repo.isEmpty || record.repoName == repo) record,
    ]);
    if (by.isEmpty) {
      renderSummary(out, range, summary);
      return;
    }
    out
      ..writeln(
        'Focus time ($range): ${formatTotal(summary.seconds)} across '
        '${summary.sessions} sessions',
      )
      ..writeln();
    by == 'branch'
        ? renderBreakdown(out, 'By branch', summary.byBranch)
        : renderBreakdown(out, 'By task', summary.byTask);
  }
}
