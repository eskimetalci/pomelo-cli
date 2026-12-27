import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';

import '../errors.dart';
import '../format.dart';
import 'focus_session.dart';
import 'session_state.dart';

/// The terminal a session runs in: the live countdown and its keys.
class SessionScreen {
  SessionScreen(this._session, this._out, {required this.quickStats});

  final FocusSession _session;
  final StringSink _out;

  /// A line about today so far, for the `s` key.
  final String Function() quickStats;

  /// Whether `Stop session?` waits for an answer. Only the q key and Ctrl-C
  /// ask: `pomelo stop` and a closing terminal mean it.
  bool _confirming = false;

  bool get _isFree => _session.setup.timer.isFree;

  /// Shows the running session until it ends.
  Future<void> show() async {
    final keys = _hasKeyboard();
    _session
      ..onProblem = ((message) => _out.write('\n$message\n'))
      ..onChange = _draw;

    _out.writeln(_header());
    _out.writeln(switch ((keys, _isFree)) {
      (true, true) => '[space] pause/resume   [s] stats   [q] stop',
      (true, false) => '[space] pause/resume   [n] skip   [s] stats   [q] stop',
      (false, _) =>
        '(no TTY detected — control this session with '
            '`pomelo pause|resume|skip|stop|switch` from another terminal)',
    });

    final subscriptions = <StreamSubscription<void>>[
      ProcessSignal.sigterm.watch().listen((_) => _session.stop()),
      ProcessSignal.sighup.watch().listen((_) => _session.stop()),
      ProcessSignal.sigint.watch().listen(
        (_) => keys ? _onKey('q') : _session.stop(),
      ),
    ];
    if (keys) {
      stdin
        ..echoMode = false
        ..lineMode = false;
      subscriptions.add(
        stdin
            .transform(const Utf8Decoder(allowMalformed: true))
            .listen((text) => text.split('').forEach(_onKey)),
      );
    }
    final redraw = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _draw(),
    );

    final SessionEnd end;
    try {
      _draw();
      end = await _session.ended;
    } finally {
      redraw.cancel();
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
      if (keys) {
        try {
          stdin
            ..lineMode = true
            ..echoMode = true;
        } on StdinException {
          // The terminal is gone, and its settings with it.
        }
      }
    }
    _out.writeln(switch (end) {
      SessionEnd.stopped => '\nStopped.',
      SessionEnd.stoppedElsewhere => '\nStopped (from another terminal).',
      SessionEnd.capped => '\nFree session reached 8 hours and was stopped.',
    });
  }

  /// Whether there is a terminal to read keys from. [Stdin.hasTerminal] says
  /// yes to /dev/null too, which then has no settings to read.
  static bool _hasKeyboard() {
    if (!stdin.hasTerminal) return false;
    try {
      stdin.echoMode;
      return true;
    } on StdinException {
      return false;
    }
  }

  void _onKey(String key) {
    if (_confirming) {
      _confirming = false;
      if (key.toLowerCase() == 'y') {
        _session.stop();
      } else {
        _out.writeln();
        _draw();
      }
      return;
    }
    switch (key.toLowerCase()) {
      case ' ':
        _session.togglePause();
      case 'n':
        try {
          _session.skip();
        } on PomeloException {
          // Nothing to skip to: the key does nothing.
        }
      case 's':
        _out.write('\n${quickStats()}\n');
      case 'q':
        _out.write('\n\x1b[KStop session? [y/N] ');
        _confirming = true;
        return;
    }
    _draw();
  }

  void _draw() {
    if (_confirming) return;
    final state = _session.state;
    if (state.isIdle) return;
    final now = clock.now();
    final suffix = state.isPaused
        ? '  [PAUSED]'
        : state.isCompleted
        ? '  [complete — press n or run `pomelo skip`]'
        : '';
    final line = _isFree
        ? 'Free  ${formatElapsed(state.elapsedAt(now))}'
        : '${phaseLabel(state.phase)}  '
              '${formatCountdown(state.remainingAt(now))}  '
              'cycle ${state.cycleNumber}/${state.config.focusCycleLength}';
    _out.write('\r\x1b[K$line$suffix');
  }

  String _header() {
    final setup = _session.setup;
    final cycle = _session.state.cycleNumber;
    return [
      if (_isFree)
        'Starting a free session (counts up until you stop it, 8h at most)'
      else
        'Starting "${setup.presetName}" session',
      if (!_isFree && cycle > 1)
        'continuing today at cycle $cycle/${setup.timer.focusCycleLength}',
      if (setup.branchName != null)
        'branch ${setup.branchName} (${setup.repoName})',
      if (setup.taskName != null) 'task "${setup.taskName}"',
    ].join(' — ');
  }
}
