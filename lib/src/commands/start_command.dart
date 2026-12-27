import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:pomelo_core/pomelo_core.dart';

import '../config.dart';
import '../errors.dart';
import '../format.dart';
import '../git_repo.dart';
import '../platform/reminders.dart';
import '../providers.dart';
import '../session/launcher.dart';
import '../session/line_view.dart';
import '../stats/ranges.dart';
import '../stats/summary.dart';
import 'pomelo_command.dart';

class StartCommand extends PomeloCommand {
  StartCommand(super.ref) {
    argParser
      ..addOption(
        'preset',
        abbr: 'p',
        help: 'Preset name (default: config default_preset).',
      )
      ..addOption('focus', help: 'Override focus minutes.')
      ..addOption('short-break', help: 'Override short break minutes.')
      ..addOption('long-break', help: 'Override long break minutes.')
      ..addOption(
        'cycle',
        help: 'Override number of focus phases before a long break.',
      )
      ..addFlag(
        'reminder',
        negatable: false,
        help: 'Pick the task from incomplete macOS Reminders.',
      )
      ..addFlag(
        'no-auto-advance',
        negatable: false,
        help: 'Wait for `pomelo skip` instead of auto-advancing phases.',
      )
      ..addFlag(
        'no-long-break',
        negatable: false,
        help: 'Take a short break after every focus phase.',
      )
      ..addFlag(
        'free',
        negatable: false,
        help: 'Count up with no phases or breaks until stopped (8h at most).',
      )
      ..addOption(
        'remind-after',
        help:
            'With --free: notify once after this many minutes of focus (0 for never).',
      )
      ..addFlag(
        'keep-awake',
        negatable: false,
        help:
            'Stop the Mac and its display from sleeping while the session runs.',
      )
      ..addOption('repo', help: 'Override the detected repo name.')
      ..addOption('branch', help: 'Override the detected branch name.');
  }

  @override
  final name = 'start';

  @override
  final description =
      'Start a focus session in the foreground.\n\n'
      'Runs in this terminal with a live countdown. Finds the current git '
      'repo and branch and, given a task (or --reminder), logs time to both.\n\n'
      'Control it from any terminal with: '
      'pomelo pause|resume|skip|switch|stop';

  @override
  String get invocation => 'pomelo start [task] [options]';

  @override
  Future<void> run() async {
    final task = arguments(max: 1).firstOrNull?.trim() ?? '';
    await launcher.refuseSecond();

    final config = ref.read(configProvider);
    final (presetName, timer) = _timer(config);
    final reminder = argResults!.flag('reminder')
        ? await _pickReminder()
        : null;
    final setup = launcher.newSession(
      presetName: presetName,
      timer: timer,
      taskName: reminder?.title ?? (task.isEmpty ? null : task),
      reminderId: reminder?.id,
      repo: await _repo(),
    );

    final terminal = ref.read(terminalProvider)..open();
    try {
      await launcher.run(
        setup,
        (session) => LineView(session, terminal, out, quickStats: _quickStats),
        keepAwake: config.keepAwake || argResults!.flag('keep-awake'),
      );
    } finally {
      terminal.close();
    }
  }

  /// The preset's name and the timer settings the options ask for.
  (String, CountdownConfig) _timer(Config config) {
    final args = argResults!;
    if (args.flag('free')) {
      const forPhases = [
        'preset',
        'focus',
        'short-break',
        'long-break',
        'cycle',
        'no-auto-advance',
        'no-long-break',
      ];
      for (final option in forPhases.where(args.wasParsed)) {
        throw PomeloException(
          "--$option doesn't apply to a free session, which has no phases",
        );
      }
      return (
        'free',
        CountdownConfig(
          mode: TimerMode.free,
          freeReminderMinutes:
              _number('remind-after', min: 0) ?? config.freeRemindAfterMinutes,
        ),
      );
    }
    if (args.wasParsed('remind-after')) {
      throw const PomeloException('--remind-after only applies with --free');
    }

    final name = args.option('preset') ?? config.defaultPreset;
    final preset = config.preset(name);
    final waits = args.flag('no-auto-advance');
    final minutes = Preset(
      focus: _number('focus') ?? preset.focus,
      shortBreak: _number('short-break') ?? preset.shortBreak,
      longBreak: _number('long-break') ?? preset.longBreak,
      cycleLength: _number('cycle') ?? preset.cycleLength,
    );
    final timer = timerFor(minutes, config);
    return (
      name,
      timer.copyWith(
        longBreakEnabled: timer.longBreakEnabled && !args.flag('no-long-break'),
        autoStartBreak: timer.autoStartBreak && !waits,
        autoStartFocus: timer.autoStartFocus && !waits,
      ),
    );
  }

  int? _number(String option, {int min = 1}) {
    final text = argResults!.option(option);
    if (text == null) return null;
    final number = int.tryParse(text);
    if (number != null && number >= min) return number;
    throw PomeloException(
      '--$option must be a whole number, $min or more (got "$text")',
    );
  }

  Future<GitRepo?> _repo() async {
    final branch = argResults!.option('branch');
    if (branch == null || branch.isEmpty) return repoHere();
    final folder = Directory.current.path;
    return GitRepo(
      path: folder,
      name: argResults!.option('repo'),
      branch: branch,
    );
  }

  Future<Reminder> _pickReminder() async {
    final reminders = await ref.read(remindersProvider).incomplete();
    if (reminders.isEmpty) {
      throw const PomeloException('no incomplete reminders found');
    }
    out.writeln('Incomplete reminders:');
    for (final (i, reminder) in reminders.indexed) {
      out.writeln('  ${i + 1}) ${reminder.title}  [${reminder.list}]');
    }
    out.write('Pick a number: ');
    final picked = int.tryParse(stdin.readLineSync()?.trim() ?? '');
    if (picked == null || picked < 1 || picked > reminders.length) {
      throw const PomeloException('invalid selection');
    }
    return reminders[picked - 1];
  }

  String _quickStats() {
    final summary = Summary.of(
      ref.read(databaseProvider).focusSince(rangeStart('today', clock.now())),
    );
    String top(String what, Breakdown row) =>
        '  ·  top $what: ${row.label} (${formatTotal(row.seconds)})';
    return [
      'today: ${formatTotal(summary.seconds)} focus across '
          '${summary.sessions} session(s)',
      for (final row in summary.byBranch.take(1)) top('branch', row),
      for (final row in summary.byTask.take(1)) top('task', row),
    ].join();
  }
}
