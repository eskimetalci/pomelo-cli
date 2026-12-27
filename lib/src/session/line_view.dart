import 'package:clock/clock.dart';

import '../format.dart';
import 'focus_session.dart';
import 'session_state.dart';
import 'session_view.dart';

/// A session under the prompt it was started from, on one line that counts.
class LineView extends SessionView {
  LineView(
    super.session,
    super.terminal,
    this._out, {
    required this.quickStats,
  });

  final StringSink _out;

  /// A line about today so far, for the `s` key.
  final String Function() quickStats;

  @override
  void begin() {
    _out.writeln(_header());
    _out.writeln(switch ((terminal.hasKeyboard, isFree)) {
      (true, true) => '[space] pause/resume   [s] stats   [q] stop',
      (true, false) => '[space] pause/resume   [n] skip   [s] stats   [q] stop',
      (false, _) =>
        '(no TTY detected — control this session with '
            '`pomelo pause|resume|skip|stop|switch` from another terminal)',
    });
  }

  @override
  void showProblem(String message) => _out.write('\n$message\n');

  @override
  void showStats() => _out.write('\n${quickStats()}\n');

  @override
  void showConfirming() =>
      _out.write(confirming ? '\n\x1b[KStop session? [y/N] ' : '\n');

  @override
  void end(SessionEnd how) => _out.writeln(switch (how) {
    SessionEnd.stopped => '\nStopped.',
    SessionEnd.stoppedElsewhere => '\nStopped (from another terminal).',
    SessionEnd.capped => '\nFree session reached 8 hours and was stopped.',
  });

  @override
  void draw() {
    if (confirming) return;
    final state = session.state;
    if (state.isIdle) return;
    final now = clock.now();
    final suffix = state.isPaused
        ? '  [PAUSED]'
        : state.isCompleted
        ? '  [complete — press n or run `pomelo skip`]'
        : '';
    final line = isFree
        ? 'Free  ${formatElapsed(state.elapsedAt(now))}'
        : '${phaseLabel(state.phase)}  '
              '${formatCountdown(state.remainingAt(now))}  '
              'cycle ${state.cycleNumber}/${state.config.focusCycleLength}';
    _out.write('\r\x1b[K$line$suffix');
  }

  String _header() {
    final setup = session.setup;
    final cycle = session.state.cycleNumber;
    return [
      if (isFree)
        'Starting a free session (counts up until you stop it, 8h at most)'
      else
        'Starting "${setup.presetName}" session',
      if (!isFree && cycle > 1)
        'continuing today at cycle $cycle/${setup.timer.focusCycleLength}',
      if (setup.branchName != null)
        'branch ${setup.branchName} (${setup.repoName})',
      if (setup.taskName != null) 'task "${setup.taskName}"',
    ].join(' — ');
  }
}
