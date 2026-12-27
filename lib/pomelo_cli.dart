/// Pomelo's command line.
library;

import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:riverpod/riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import 'src/commands/config_commands.dart';
import 'src/commands/control_commands.dart';
import 'src/commands/reminders_command.dart';
import 'src/commands/start_command.dart';
import 'src/commands/stats_command.dart';
import 'src/commands/status_command.dart';
import 'src/commands/version_command.dart';
import 'src/errors.dart';
import 'src/menu/menu_app.dart';
import 'src/providers.dart';

/// Runs one command, or the menu when there is none, and returns the exit
/// code. Problems go to [errors].
Future<int> runPomelo(
  List<String> args, {
  List<Override> overrides = const [],
  StringSink? errors,
}) async {
  final err = errors ?? stderr;
  final ref = ProviderContainer(overrides: overrides);
  final runner =
      CommandRunner<void>(
          'pomelo',
          'A git-aware Pomodoro focus timer. By itself, `pomelo` opens the menu.',
        )
        ..addCommand(StartCommand(ref))
        ..addCommand(StatusCommand(ref))
        ..addCommand(
          SimpleControlCommand(
            ref,
            name: 'pause',
            description: 'Pause the running focus session.',
            done: 'Paused.',
          ),
        )
        ..addCommand(
          SimpleControlCommand(
            ref,
            name: 'resume',
            description: 'Resume a paused focus session.',
            done: 'Resumed.',
          ),
        )
        ..addCommand(
          SimpleControlCommand(
            ref,
            name: 'skip',
            description: 'Skip to the next phase immediately.',
          ),
        )
        ..addCommand(SwitchCommand(ref))
        ..addCommand(
          SimpleControlCommand(
            ref,
            name: 'stop',
            description:
                'Stop the running focus session and log the final segment.',
            done: 'Stopped.',
          ),
        )
        ..addCommand(StatsCommand(ref))
        ..addCommand(PresetsCommand(ref))
        ..addCommand(ConfigCommand(ref))
        ..addCommand(RemindersCommand(ref))
        ..addCommand(VersionCommand(ref));
  try {
    final terminal = ref.read(terminalProvider);
    if (args.isEmpty && terminal.hasKeyboard && terminal.hasScreen) {
      await MenuApp(ref).run();
    } else {
      await runner.run(args);
    }
    return 0;
  } on UsageException catch (error) {
    err.writeln(error);
    return 64;
  } on PomeloException catch (error) {
    err.writeln('Error: ${error.message}');
  } on SqliteException catch (error) {
    err.writeln('Error: the database failed: ${error.message}');
  } on IOException catch (error) {
    err.writeln('Error: $error');
  } finally {
    ref.dispose();
  }
  return 1;
}
