import 'package:clock/clock.dart';

import '../format.dart';
import 'pomelo_command.dart';

class StatusCommand extends PomeloCommand {
  StatusCommand(super.ref);

  @override
  final name = 'status';

  @override
  final description =
      'Show the current focus session, if any (safe to run from any '
      'terminal).';

  @override
  Future<void> run() async {
    arguments(max: 0);
    final session = await launcher.findRunning();
    if (session == null) {
      out.writeln('No session running.');
      return;
    }
    final now = clock.now();
    if (session.isFree) {
      out
        ..writeln('Mode:      free')
        ..writeln('Status:    ${session.status}')
        ..writeln('Elapsed:   ${formatElapsed(session.elapsedAt(now))}');
    } else {
      out
        ..writeln(
          'Phase:     ${session.phase.name} '
          '(cycle ${session.cycleNumber}/${session.cycleLength})',
        )
        ..writeln('Status:    ${session.status}')
        ..writeln('Remaining: ${formatCountdown(session.remainingAt(now))}');
    }
    if (session.taskName case final task?) out.writeln('Task:      $task');
    if (session.branchName case final branch?) {
      out.writeln('Branch:    $branch (${session.repoName})');
    }
  }
}
