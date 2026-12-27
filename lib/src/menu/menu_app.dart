import 'dart:math';

import 'package:clock/clock.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:riverpod/riverpod.dart';

import '../config.dart';
import '../errors.dart';
import '../format.dart';
import '../providers.dart';
import '../session/focus_session.dart';
import '../session/launcher.dart';
import '../session/session_state.dart';
import '../stats/ranges.dart';
import '../stats/render.dart';
import '../stats/summary.dart';
import '../storage/saved_session.dart';
import '../terminal/big_text.dart';
import '../terminal/icon.dart';
import '../terminal/screen.dart';
import '../terminal/terminal.dart';
import '../version.dart';
import 'game_view.dart';

/// What `pomelo` by itself opens: a menu on the whole screen, like a console
/// game's, to start sessions from.
class MenuApp {
  MenuApp(this._ref)
    : _terminal = _ref.read(terminalProvider),
      _screen = Screen(_ref.read(terminalProvider)),
      _launcher = SessionLauncher(_ref);

  final ProviderContainer _ref;
  final Terminal _terminal;
  final Screen _screen;
  final SessionLauncher _launcher;

  /// Said once under the next menu that is shown.
  String _message = '';

  Config get _config => _ref.read(configProvider);

  Future<void> run() async {
    // Anything wrong with these is told under the prompt, not on a screen
    // that goes away.
    _ref
      ..read(configProvider)
      ..read(databaseProvider);
    _terminal.open(fullScreen: true);
    try {
      await _home();
    } on TerminalClosed {
      return;
    } finally {
      _terminal.close();
    }
  }

  Future<void> _home() async {
    final pages = {
      'NEW SESSION': _newSession,
      'LOAD SESSION': _loadSession,
      'STATS': _stats,
      'SETTINGS': _settings,
      'ABOUT': _about,
    };
    var selected = 0;
    while (true) {
      final repo = await repoHere();
      final picked = await _pick(
        () => [
          if (_screen.fits(width: 72, height: 22)) ...[
            ...bigText('POMELO').map(_screen.pink),
            '',
          ] else
            _screen.bold(_screen.pink('POMELO')),
          _screen.dim(
            repo == null
                ? 'not in a git repo'
                : '${repo.name} · ${repo.branch}',
          ),
        ],
        [for (final name in pages.keys) _Item(name), const _Item('QUIT')],
        selected: selected,
        width: 14,
        beside: icon(_screen),
        hints: '↑↓ choose   enter select   q quit',
      );
      if (picked == null || picked == pages.length) return;
      selected = picked;
      try {
        await pages.values.elementAt(picked)();
      } on PomeloException catch (error) {
        _message = error.message;
      }
    }
  }

  Future<void> _newSession() async {
    await _launcher.refuseSecond();
    const free = 'free';
    final timers = [..._config.presets.keys, free];
    var timer = _config.defaultPreset;
    var task = '';
    var selected = 0;
    while (true) {
      final items = [
        const _Item('START'),
        _Item(
          'TIMER',
          value: () => timer,
          change: (step) => timer = _next(timers, timer, step),
        ),
        _Item('TASK', value: () => task.isEmpty ? 'none' : task),
      ];
      final picked = await _pick(
        () => _title('NEW SESSION'),
        items,
        selected: selected,
        about: () => timer == free
            ? 'Counts up until you stop it, 8 hours at most'
            : _describe(_config.preset(timer)),
        hints: '↑↓ choose   ←→ change   enter select   esc back',
      );
      if (picked == null) return;
      if (picked == 0) break;
      task = await _type('What are you working on?', task) ?? task;
      selected = 0;
    }

    await _play(
      _launcher.newSession(
        presetName: timer,
        timer: timer == free
            ? CountdownConfig(
                mode: TimerMode.free,
                freeReminderMinutes: _config.freeRemindAfterMinutes,
              )
            : timerFor(_config.preset(timer), _config),
        taskName: task.isEmpty ? null : task,
        repo: await repoHere(),
      ),
    );
  }

  Future<void> _loadSession() async {
    await _launcher.refuseSecond();
    final saved = _ref.read(databaseProvider).savedSessions();
    if (saved.isEmpty) {
      throw const PomeloException(
        'Nothing to load yet. A session you stop is kept here.',
      );
    }
    final now = clock.now();
    final names = block(saved.map(_nameOf));
    final places = block(saved.map(_placeOf));
    final picked = await _pick(
      () => _title('LOAD SESSION'),
      [
        for (final (i, session) in saved.indexed)
          _Item(
            '${names[i]}   ${_screen.dim(places[i])}   '
            '${_screen.dim(formatAgo(now.difference(session.savedAt)))}',
          ),
      ],
      hints: '↑↓ choose   enter load   esc back',
      about: null,
    );
    if (picked != null) await _play(SessionSetup.load(saved[picked]));
  }

  /// What a saved session was for: its task, or else its branch.
  static String _nameOf(SavedSession session) {
    final SavedSession(:taskName, :repoName, :branchName) = session;
    final where = branchName == null ? null : '$repoName · $branchName';
    final name = [?taskName, ?where].join('  ');
    if (name.isEmpty) return 'no task';
    final letters = name.runes.toList();
    return letters.length <= 44
        ? name
        : '${String.fromCharCodes(letters.take(43))}…';
  }

  /// Where a saved session got to.
  static String _placeOf(SavedSession session) {
    final position = session.position;
    if (position.config.isFree) {
      return 'Free ${formatElapsed(Duration(seconds: position.elapsedSeconds))}';
    }
    final left = Duration(seconds: position.remainingSeconds);
    return '${phaseLabel(position.phase)} ${formatCountdown(left)} left  '
        '${position.cycleNumber}/${position.config.focusCycleLength}';
  }

  /// Runs a session, then says on the menu how it went.
  Future<void> _play(SessionSetup setup) async {
    final session = await _launcher.run(
      setup,
      (session) => GameView(session, _terminal, quickStats: _todayLine),
      keepAwake: _config.keepAwake,
    );
    _message = switch (await session.ended) {
      SessionEnd.capped => 'Free session reached 8 hours and was stopped.',
      _ when session.canLoad => 'Stopped. LOAD SESSION goes on from there.',
      _ => 'Stopped. Less than a minute isn\'t logged.',
    };
  }

  String _todayLine() {
    final summary = _summary('today');
    return 'today: ${formatTotal(summary.seconds)} of focus in '
        '${summary.sessions} session${summary.sessions == 1 ? '' : 's'}';
  }

  Summary _summary(String range) => Summary.of(
    _ref.read(databaseProvider).focusSince(rangeStart(range, clock.now())),
  );

  Future<void> _stats() async {
    var range = ranges.first;
    var top = 0;
    while (true) {
      final text = StringBuffer();
      renderSummary(text, range, _summary(range));
      final lines = text.toString().trimRight().split('\n');
      final height = max(_terminal.rows - 7, 1);
      top = top.clamp(0, max(lines.length - height, 0));
      _screen.draw([
        _screen.bold(_screen.pink('STATS')),
        '${_screen.pink('◀')} $range ${_screen.pink('▶')}',
        '',
        ...block(lines).skip(top).take(height),
      ], hints: '←→ today, week, month   ↑↓ scroll   esc back');
      switch (await _terminal.nextKey()) {
        case 'left':
          range = _next(ranges, range, -1);
        case 'right' || 'enter':
          range = _next(ranges, range, 1);
        case 'up':
          top--;
        case 'down':
          top++;
        case final key when _isBack(key):
          return;
      }
    }
  }

  Future<void> _settings() async {
    _Item flag(String label, String key) => _Item(
      label,
      value: () => _config.get(key) == 'true' ? 'on' : 'off',
      change: (_) => _set(key, '${_config.get(key) != 'true'}'),
    );
    const reminder = 'free.remind_after_minutes';
    await _pick(
      () => _title('SETTINGS'),
      [
        _Item(
          'TIMER',
          value: () => _config.defaultPreset,
          change: (step) => _set(
            'default_preset',
            _next([..._config.presets.keys], _config.defaultPreset, step),
          ),
        ),
        flag('START BREAKS BY THEMSELVES', 'auto_start_break'),
        flag('START FOCUS BY ITSELF', 'auto_start_focus'),
        flag('LONG BREAKS', 'long_break_enabled'),
        _Item(
          'REMIND ME IN A FREE SESSION',
          value: () => switch (_config.freeRemindAfterMinutes) {
            0 => 'never',
            final minutes =>
              'after ${formatMinutes(Duration(minutes: minutes))}',
          },
          change: (step) {
            final now = _config.freeRemindAfterMinutes;
            final choices = {0, 15, 30, 45, 60, 90, 120, now}.toList()..sort();
            _set(reminder, '${_next(choices, now, step)}');
          },
        ),
        flag('KEEP THE MAC AWAKE', 'keep_awake'),
        flag('NOTIFICATIONS', 'notifications.enabled'),
      ],
      about: () => 'More in ${_short(_ref.read(configFileProvider).path)}',
      hints: '↑↓ choose   ←→ change   esc back',
    );
  }

  void _set(String key, String value) {
    _config.set(key, value);
    _ref.read(configFileProvider).save(_config);
  }

  Future<void> _about() async {
    while (true) {
      _screen.draw([
        if (_screen.fits(width: 40, height: 20)) ...[...icon(_screen), ''],
        'pomelo $pomeloVersion',
        _screen.dim('A git-aware Pomodoro focus timer'),
        '',
        'Everything stays on this computer, in',
        _screen.dim(_short(_ref.read(pathsProvider).databaseFile)),
        '',
        'github.com/eskimetalci/pomelo-cli',
        _screen.dim('MIT license'),
      ], hints: 'esc back');
      final key = await _terminal.nextKey();
      if (key == 'enter' || _isBack(key)) return;
    }
  }

  List<String> _title(String text) => [_screen.bold(_screen.pink(text)), ''];

  String _short(String path) =>
      path.replaceFirst(_ref.read(pathsProvider).home, '~');

  static String _describe(Preset preset) =>
      '${preset.focus} min focus, ${preset.shortBreak} min break, '
      '${preset.longBreak} min after ${preset.cycleLength} rounds';

  static T _next<T>(List<T> choices, T now, int step) =>
      choices[(choices.indexOf(now) + step) % choices.length];

  static bool _isBack(String key) =>
      const {'esc', 'backspace', 'q', 'Q', 'ctrl-c'}.contains(key);

  /// Shows [items] under [top] and returns the one entered, or null to go
  /// back. Items that can change do so in place. [beside] is a picture as
  /// high as the items, for a window with room for it.
  Future<int?> _pick(
    List<String> Function() top, // drawn again when the window changes
    List<_Item> items, {
    required String hints,
    int selected = 0,
    int width = 0,
    List<String> beside = const [],
    String Function()? about,
  }) async {
    final hasValues = items.any((item) => item.value != null);
    final labels = hasValues
        ? block([for (final item in items) item.label])
        : [for (final item in items) item.label];
    // Wide enough that a longer value doesn't move the lines.
    if (hasValues) width = visibleLength(labels.first) + 26;
    while (true) {
      final rows = block([
        for (final (i, item) in items.indexed)
          _row(labels[i], item, isSelected: i == selected),
      ], width: width);
      _screen.draw([
        ...top(),
        '',
        if (beside.length == rows.length && _screen.fits(width: 40, height: 1))
          for (final (i, row) in rows.indexed) '${beside[i]}     $row'
        else
          ...rows,
        '',
        _screen.dim(about?.call() ?? ''),
        _screen.yellow(_message),
      ], hints: hints);

      final key = await _terminal.nextKey();
      if (key == 'resize') continue;
      _message = '';
      final change = items[selected].change;
      switch (key) {
        case 'up' || 'k':
          selected = (selected - 1) % items.length;
        case 'down' || 'j' || 'tab':
          selected = (selected + 1) % items.length;
        case 'left':
          change?.call(-1);
        case 'right':
          change?.call(1);
        case 'enter' || ' ':
          if (change == null) return selected;
          change(1);
        case final key when _isBack(key):
          return null;
      }
    }
  }

  String _row(String label, _Item item, {required bool isSelected}) {
    final value = item.value?.call();
    final text = isSelected ? _screen.bold(label) : label;
    final marker = isSelected ? _screen.pink('▶') : ' ';
    if (value == null) return '$marker $text';
    return isSelected && item.change != null
        ? '$marker $text   ${_screen.pink('◀')} $value ${_screen.pink('▶')}'
        : '$marker $text     ${_screen.dim(value)}  ';
  }

  /// Asks for a line of text, starting from [text]. Null when it was left
  /// with esc.
  Future<String?> _type(String question, String text) async {
    while (true) {
      _screen.draw([
        ..._title('TASK'),
        question,
        '',
        '$text${_screen.pink('█')}',
      ], hints: 'enter done   esc back');
      switch (await _terminal.nextKey()) {
        case 'enter':
          return text.trim();
        case 'esc' || 'ctrl-c':
          return null;
        case 'backspace' when text.isNotEmpty:
          text = String.fromCharCodes(text.runes.take(text.runes.length - 1));
        case final key when key.runes.length == 1:
          text += key;
      }
    }
  }
}

/// A line of a menu. [change] makes it a setting that left and right step
/// through.
class _Item {
  const _Item(this.label, {this.value, this.change});

  final String label;
  final String Function()? value;
  final void Function(int step)? change;
}
