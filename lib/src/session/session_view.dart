import 'dart:async';

import '../errors.dart';
import '../terminal/terminal.dart';
import 'focus_session.dart';

/// What a person sees of a running session, and the keys that control it.
/// How it looks is up to the kinds of view there are.
abstract class SessionView {
  SessionView(this.session, this.terminal);

  final FocusSession session;
  final Terminal terminal;

  /// Whether `Stop session?` waits for an answer. Only the q key and Ctrl-C
  /// ask: `pomelo stop` and a closing terminal mean it.
  bool get confirming => _confirming;
  bool _confirming = false;

  bool get isFree => session.setup.timer.isFree;

  void begin();
  void draw();

  /// Tells of something that couldn't be saved.
  void showProblem(String message);

  void showStats();

  /// Shows [confirming], which just changed.
  void showConfirming();

  void end(SessionEnd how);

  /// Shows the running session until it ends.
  Future<void> show() async {
    session
      ..onProblem = showProblem
      ..onChange = draw;
    terminal.onKey = _onKey;
    unawaited(terminal.closed.then((_) => session.stop()));
    final redraw = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => draw(),
    );
    try {
      begin();
      draw();
      final how = await session.ended;
      redraw.cancel();
      end(how);
    } finally {
      redraw.cancel();
      terminal.onKey = null;
    }
  }

  void _onKey(String key) {
    if (key == 'resize') {
      draw();
      return;
    }
    if (_confirming) {
      _confirming = false;
      if (key.toLowerCase() == 'y') {
        session.stop();
      } else {
        showConfirming();
        draw();
      }
      return;
    }
    switch (key.toLowerCase()) {
      case ' ':
        session.togglePause();
      case 'n':
        try {
          session.skip();
        } on PomeloException {
          // Nothing to skip to: the key does nothing.
        }
      case 's':
        showStats();
      case 'q' || 'ctrl-c':
        _confirming = true;
        showConfirming();
        return;
    }
    draw();
  }
}
