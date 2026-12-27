import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

/// Thrown to a screen waiting for a key when its terminal is gone, or the
/// program was told to end.
class TerminalClosed implements Exception {
  const TerminalClosed();
}

/// The terminal pomelo runs in: its keys, its size and what is on it.
///
/// A key is the character it types, or one of `up`, `down`, `left`, `right`,
/// `enter`, `esc`, `backspace`, `tab` and `ctrl-c`. `resize` comes as a key
/// too when the window changes.
abstract class Terminal {
  /// Whether there is a person at it, and not a script.
  bool get hasKeyboard;

  /// Whether what is written shows on a screen, and not in a file or pipe.
  bool get hasScreen;

  int get columns;
  int get rows;

  /// Whether to use colors.
  bool get hasColor;

  /// Whether those can be any color, and not only the usual 256.
  bool get hasTrueColor;

  void write(String text);

  /// Starts listening for keys. A [fullScreen] program gets an empty screen,
  /// and what was there is back after [close].
  void open({bool fullScreen = false});

  void close();

  final Queue<String> _unread = Queue();
  Completer<String>? _waiting;
  final Completer<void> _closed = Completer();

  /// Gets each key as it comes while set, instead of [nextKey].
  void Function(String key)? onKey;

  /// Completes when the window closes or the program is told to end.
  Future<void> get closed => _closed.future;

  Future<String> nextKey() {
    if (_closed.isCompleted) throw const TerminalClosed();
    if (_unread.isNotEmpty) return Future.value(_unread.removeFirst());
    return (_waiting = Completer()).future;
  }

  /// Takes in a key that was pressed.
  void press(String key) {
    final waiting = _waiting;
    if (onKey case final listener?) {
      listener(key);
    } else if (waiting != null) {
      _waiting = null;
      waiting.complete(key);
    } else {
      _unread.add(key);
    }
  }

  /// Takes in that the terminal is gone.
  void hangUp() {
    if (_closed.isCompleted) return;
    _closed.complete();
    _waiting?.completeError(const TerminalClosed());
    _waiting = null;
  }
}

/// The terminal of this process.
class ProcessTerminal extends Terminal {
  bool _fullScreen = false;
  final List<StreamSubscription<void>> _subscriptions = [];

  /// [Stdin.hasTerminal] says yes to /dev/null too, which then has no
  /// settings to read.
  @override
  late final bool hasKeyboard = () {
    if (!stdin.hasTerminal) return false;
    try {
      stdin.echoMode;
      return true;
    } on StdinException {
      return false;
    }
  }();

  // Not [Stdout.hasTerminal]: that says no when the size isn't known.
  @override
  late final bool hasScreen = stdioType(stdout) == StdioType.terminal;

  @override
  int get columns => _size(() => stdout.terminalColumns, 80);

  @override
  int get rows => _size(() => stdout.terminalLines, 24);

  static int _size(int Function() read, int fallback) {
    try {
      final size = read();
      return size > 0 ? size : fallback;
    } on StdoutException {
      return fallback;
    }
  }

  // https://no-color.org
  @override
  late final bool hasColor =
      hasScreen && (Platform.environment['NO_COLOR'] ?? '').isEmpty;

  @override
  late final bool hasTrueColor = const {
    'truecolor',
    '24bit',
  }.contains(Platform.environment['COLORTERM']);

  @override
  void write(String text) => stdout.write(text);

  @override
  void open({bool fullScreen = false}) {
    _fullScreen = fullScreen;
    if (fullScreen) write('\x1b[?1049h\x1b[?25l');
    _subscriptions.addAll([
      ProcessSignal.sigterm.watch().listen((_) => hangUp()),
      ProcessSignal.sighup.watch().listen((_) => hangUp()),
      ProcessSignal.sigint.watch().listen(
        (_) => hasKeyboard ? press('ctrl-c') : hangUp(),
      ),
      ProcessSignal.sigwinch.watch().listen((_) => press('resize')),
    ]);
    if (!hasKeyboard) return;
    stdin
      ..echoMode = false
      ..lineMode = false;
    _subscriptions.add(
      stdin
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(
            (text) => parseKeys(text).forEach(press),
            // Reading from a window that has closed fails.
            onError: (_) => hangUp(),
            onDone: hangUp,
          ),
    );
  }

  @override
  void close() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    if (hasKeyboard) {
      try {
        stdin
          ..lineMode = true
          ..echoMode = true;
      } on StdinException {
        // The terminal is gone, and its settings with it.
      }
    }
    if (_fullScreen) write('\x1b[?25h\x1b[?1049l');
  }
}

final _keySequence = RegExp(
  r'\x1b\[[0-9;]*[A-Za-z~]|\x1bO[A-Za-z]|[\s\S]',
  unicode: true,
);

const _namedKeys = {
  '\x1b[A': 'up',
  '\x1b[B': 'down',
  '\x1b[C': 'right',
  '\x1b[D': 'left',
  '\x1bOA': 'up',
  '\x1bOB': 'down',
  '\x1bOC': 'right',
  '\x1bOD': 'left',
  '\r': 'enter',
  '\n': 'enter',
  '\x1b': 'esc',
  '\x7f': 'backspace',
  '\b': 'backspace',
  '\t': 'tab',
};

/// The keys in what a terminal sent. Ones pomelo has no name for are left
/// out.
Iterable<String> parseKeys(String text) sync* {
  for (final match in _keySequence.allMatches(text)) {
    final sequence = match[0]!;
    final name = _namedKeys[sequence];
    if (name != null) {
      yield name;
    } else if (sequence.runes.length == 1 && sequence.runes.first >= 0x20) {
      yield sequence;
    }
  }
}
