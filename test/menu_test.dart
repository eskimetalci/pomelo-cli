import 'dart:io';

import 'package:pomelo_cli/pomelo_cli.dart';
import 'package:pomelo_cli/src/config.dart';
import 'package:pomelo_cli/src/paths.dart';
import 'package:pomelo_cli/src/providers.dart';
import 'package:pomelo_cli/src/session/control.dart';
import 'package:pomelo_cli/src/session/session_state.dart';
import 'package:pomelo_cli/src/storage/database.dart';
import 'package:pomelo_cli/src/terminal/icon.dart';
import 'package:pomelo_cli/src/terminal/screen.dart';
import 'package:pomelo_cli/src/terminal/terminal.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late Paths paths;
  late FakeTerminal terminal;
  late StringBuffer out;
  late StringBuffer errors;

  setUp(() {
    paths = Paths(tempFolder().path);
    terminal = FakeTerminal();
    (out, errors) = (StringBuffer(), StringBuffer());
  });

  Future<int> pomelo() => runPomelo(
    [],
    errors: errors,
    overrides: [
      outputProvider.overrideWithValue(out),
      pathsProvider.overrideWithValue(paths),
      terminalProvider.overrideWithValue(terminal),
      notificationsProvider.overrideWithValue(RecordedNotifications()),
    ],
  );

  /// Opens the menu, and expects [body] to leave it again.
  Future<void> menu(Future<void> Function() body) async {
    final done = pomelo();
    await terminal.see('▶ NEW SESSION');
    await body();
    expect(await done, 0);
    expect(terminal.isOpen, isFalse);
  }

  /// Leaves a session that stopped 12:34 before the end of its focus phase.
  void leaveSession({String task = 'fix it'}) {
    final at = DateTime.now().subtract(const Duration(hours: 3));
    const timer = CountdownConfig();
    final database = PomeloDatabase.open(paths.databaseFile)
      ..createSession(
        id: 's1',
        presetName: 'classic',
        timer: timer,
        startedAt: at,
      );
    final taskId = database.taskId(task);
    final branchId = database.branchId(
      repoId: database.repoId(path: '/x/repo', name: 'repo'),
      name: 'main',
    );
    database
      ..addLog(
        sessionId: 's1',
        phase: TimerPhase.focus,
        cycleNumber: 2,
        startedAt: at,
        endedAt: at.add(const Duration(minutes: 12)),
        taskId: taskId,
        branchId: branchId,
      )
      ..savePosition(
        's1',
        position: const CountdownState.paused(
          config: timer,
          phase: TimerPhase.focus,
          remainingSeconds: 754,
          remainingFocusCycles: 3,
          totalSeconds: 1500,
        ),
        at: at,
        taskId: taskId,
        branchId: branchId,
      )
      ..close();
  }

  test('pomelo by itself opens the menu, and q leaves it', () async {
    await menu(() async {
      for (final item in ['LOAD SESSION', 'STATS', 'SETTINGS', 'ABOUT']) {
        expect(terminal.screen, contains(item));
      }
      terminal.press('q');
    });
    expect(out.toString(), isEmpty);
  });

  test('QUIT is one up from the top', () async {
    await menu(() => terminal.keys(['up', 'enter']));
  });

  test('without a keyboard it prints the help', () async {
    terminal = FakeTerminal(hasKeyboard: false);
    expect(await pomelo(), 0);
    expect(terminal.screen, isEmpty);
  });

  test('a new session starts with the timer and task picked', () async {
    await menu(() async {
      await terminal.keys(['enter', 'down', 'right']);
      await terminal.see('◀ deepWork ▶');
      expect(terminal.screen, contains('50 min focus, 10 min break'));
      await terminal.keys(['down', 'enter', ...'çay 1x'.split('')]);
      await terminal.keys(['backspace', 'enter']);
      await terminal.see(RegExp('TASK +çay 1'));
      terminal.press('enter');

      await terminal.see('space pause');
      expect(terminal.screen, contains('FOCUS'));
      expect(terminal.screen, contains('çay 1'));
      expect(await isSessionRunning(paths.socketFile), isTrue);
      final session = SnapshotFile(paths.stateFile).read()!;
      expect(session.taskName, 'çay 1');
      expect(session.remainingAt(DateTime.now()).inMinutes, 49);

      await terminal.keys([' ']);
      await terminal.see('PAUSED');
      await terminal.keys(['q']);
      await terminal.see('Stop?');
      await terminal.keys(['n', 'q', 'y']);
      await terminal.see('Stopped.');
      expect(await isSessionRunning(paths.socketFile), isFalse);
      terminal.press('q');
    });
  });

  test('a free session shows the time so far', () async {
    await menu(() async {
      await terminal.keys(['enter', 'down', 'left']);
      await terminal.see('◀ free ▶');
      await terminal.keys(['up', 'enter']);
      await terminal.see('FREE');
      expect(terminal.screen, isNot(contains('n next')));
      await terminal.keys(['ctrl-c', 'y']);
      await terminal.see('▶ NEW SESSION');
      terminal.press('q');
    });
  });

  test('a session that was stopped can be loaded', () async {
    leaveSession();
    await menu(() async {
      await terminal.keys(['down', 'enter']);
      await terminal.see('LOAD SESSION');
      expect(
        terminal.screen,
        contains('▶ fix it  repo · main   Focus 12:34 left  2/4   3 h ago'),
      );
      terminal.press('enter');
      await terminal.see('space pause');
      final session = SnapshotFile(paths.stateFile).read()!;
      expect(session.branchName, 'main');
      expect(session.cycleNumber, 2);
      expect(session.remainingAt(DateTime.now()).inMinutes, 12);

      expect(
        await sendCommand(paths.socketFile, const ControlCommand('stop')),
        'stopped',
      );
      await terminal.see('LOAD SESSION goes on from there');
      terminal.press('q');
    });
  });

  test('with nothing to load it says so', () async {
    await menu(() async {
      await terminal.keys(['down', 'enter']);
      await terminal.see('Nothing to load yet');
      await terminal.keys(['down']);
      expect(terminal.screen, isNot(contains('Nothing to load')));
      terminal.press('q');
    });
  });

  test('a session in another terminal is not doubled', () async {
    leaveSession();
    final server = await ControlServer.start(
      paths.socketFile,
      (_) async => 'ok',
    );
    addTearDown(server.close);
    SnapshotFile(paths.stateFile).write(
      const SessionSnapshot(
        pid: 42,
        sessionId: 's2',
        presetName: 'classic',
        timer: CountdownState.idle(config: CountdownConfig()),
      ),
    );
    await menu(() async {
      terminal.press('enter');
      await terminal.see('already running (pid 42)');
      await terminal.keys(['down', 'enter']);
      await terminal.see('already running (pid 42)');
      terminal.press('q');
    });
  });

  test('settings are saved as they change', () async {
    await menu(() async {
      await terminal.keys(['down', 'down', 'down', 'enter']);
      await terminal.see('SETTINGS');
      await terminal.keys(['right', 'down', 'enter']);
      await terminal.keys(['down', 'down', 'down', 'right', 'right']);
      await terminal.see('◀ after 30 minutes ▶');
      await terminal.keys(['esc', 'q']);
    });
    final config = ConfigFile(paths.configFile).load();
    expect(config.defaultPreset, 'deepWork');
    expect(config.autoStartBreak, isFalse);
    expect(config.autoStartFocus, isTrue);
    expect(config.freeRemindAfterMinutes, 30);
  });

  test('stats step through the ranges', () async {
    leaveSession();
    await menu(() async {
      await terminal.keys(['down', 'down', 'enter', 'right']);
      await terminal.see('◀ week ▶');
      expect(terminal.screen, contains(RegExp('Total: +12m')));
      expect(terminal.screen, contains('repo:main'));
      await terminal.keys(['esc', 'down', 'down', 'enter']);
      await terminal.see('MIT license');
      await terminal.keys(['esc', 'q']);
    });
  });

  test('a window that closes ends it, and saves the session', () async {
    final done = pomelo();
    await terminal.see('▶ NEW SESSION');
    await terminal.keys(['enter', 'enter']);
    await terminal.see('space pause');
    terminal.hangUp();
    expect(await done, 0);
    expect(terminal.isOpen, isFalse);
    expect(File(paths.stateFile).existsSync(), isFalse);
  });

  test('a config that makes no sense is told under the prompt', () async {
    File(paths.configFile).writeAsStringSync('keep_awake: perhaps');
    expect(await pomelo(), 1);
    expect(terminal.screen, isEmpty);
    expect(errors.toString(), contains('keep_awake'));
  });

  test('a small window still shows the menu', () async {
    terminal = FakeTerminal(columns: 24, rows: 14);
    await menu(() async {
      for (final line in terminal.screen.split('\n')) {
        expect(visibleLength(line), lessThanOrEqualTo(24));
      }
      expect(terminal.screen, contains('QUIT'));
      terminal
        ..columns = 90
        ..rows = 30
        ..press('resize');
      await terminal.see('██');
      terminal.press('q');
    });
  });

  test('the icon is on About, where there is room', () async {
    // Its middle: the segments meet around the core.
    final middle = RegExp('▀▀▀▀   ▀▀▀▀');
    await menu(() async {
      expect(terminal.screen, isNot(contains(middle)));
      await terminal.keys(['up', 'up', 'enter']);
      await terminal.see(middle);
      terminal
        ..rows = 16
        ..press('resize');
      await Future<void>.delayed(Duration.zero);
      expect(terminal.screen, isNot(contains(middle)));
      expect(terminal.screen, contains('MIT license'));
      await terminal.keys(['esc', 'q']);
    });
  });

  test('the icon is as wide in color, in the colors there are', () {
    final screen = Screen(terminal..hasColor = true);
    expect(icon(screen).map(visibleLength), List.filled(6, iconWidth));
    expect(icon(screen).join(), contains('38;5;210'));
    terminal.hasTrueColor = true;
    expect(icon(screen).join(), contains('38;2;246;150;141'));
  });

  test('keys are told apart in what a terminal sends', () {
    expect(parseKeys('a\x1b[A\x1bOB\x1b[1;5C\x1b[3~ğ🍅\r\x7f\x1b'), [
      'a',
      'up',
      'down',
      'ğ',
      '🍅',
      'enter',
      'backspace',
      'esc',
    ]);
  });
}
