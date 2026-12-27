import 'package:clock/clock.dart';
import 'package:pomelo_core/pomelo_core.dart';

import '../format.dart';
import '../session/focus_session.dart';
import '../session/session_state.dart';
import '../session/session_view.dart';
import '../terminal/big_text.dart';
import '../terminal/screen.dart';

/// A session on the whole screen, as the menu runs it.
class GameView extends SessionView {
  GameView(super.session, super.terminal, {required this.quickStats})
    : _screen = Screen(terminal);

  final Screen _screen;

  /// A line about today so far, for the `s` key.
  final String Function() quickStats;

  static const _barWidth = 40;

  /// The line under the timer, until the next key.
  String _note = '';

  @override
  void begin() {}

  @override
  void showProblem(String message) => _note = _screen.yellow(message);

  @override
  void showStats() => _note = _note.isEmpty ? _screen.dim(quickStats()) : '';

  @override
  void showConfirming() {
    _note = confirming
        ? _screen.yellow('Stop? You can load it later.  [y] yes  [n] no')
        : '';
    draw();
  }

  @override
  void end(SessionEnd how) {}

  @override
  void draw() {
    final state = session.state;
    if (state.isIdle) return;
    final now = clock.now();
    final time = isFree
        ? formatElapsed(state.elapsedAt(now))
        : formatCountdown(state.remainingAt(now));
    final isBreak = state.phase != TimerPhase.focus;
    final color = state.isPaused || state.isCompleted
        ? _screen.dim
        : isBreak
        ? _screen.green
        : _screen.pink;
    final status = switch (state.statusName) {
      'paused' => 'PAUSED',
      'completed' => 'DONE — press n to go on',
      _ => '',
    };
    final title = isFree ? 'FREE' : phaseLabel(state.phase).toUpperCase();
    final setup = session.setup;

    _screen.draw(
      [
        _screen.bold(color(title)),
        '',
        if (_screen.fits(width: 70, height: 20))
          ...bigText(time).map(color)
        else
          _screen.bold(time),
        '',
        if (!isFree) ...[_bar(state, now, color), '', _cycle(state, color), ''],
        ?session.taskName,
        if (setup.branchName case final branch?)
          _screen.dim('${setup.repoName} · $branch'),
        '',
        _note.isEmpty ? _screen.yellow(status) : _note,
      ],
      hints: [
        'space ${state.isPaused ? 'resume' : 'pause'}',
        if (!isFree) 'n next',
        's today',
        'q stop',
      ].join('   '),
    );
  }

  String _bar(
    CountdownState state,
    DateTime now,
    String Function(String) color,
  ) {
    final total = state.phaseTotalSeconds;
    final left = state.remainingAt(now).inSeconds;
    final done = total == 0 ? 0 : (total - left) * _barWidth ~/ total;
    final filled = done.clamp(0, _barWidth);
    return color('━' * filled) + _screen.dim('─' * (_barWidth - filled));
  }

  /// A dot for each focus phase of the cycle, full once it is done.
  String _cycle(CountdownState state, String Function(String) color) {
    final length = state.config.focusCycleLength;
    final number = state.cycleNumber;
    final inFocus = state.phase == TimerPhase.focus && !state.isCompleted;
    final done = inFocus ? number - 1 : number;
    if (length > 12) return _screen.dim('$number / $length');
    return [
      for (var i = 1; i <= length; i++)
        i <= done
            ? color('●')
            : i == number
            ? color('◐')
            : _screen.dim('○'),
    ].join(' ');
  }
}
