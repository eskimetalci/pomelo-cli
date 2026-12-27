import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:riverpod/riverpod.dart';

import '../config.dart';
import '../errors.dart';
import '../providers.dart';
import 'pomelo_command.dart';

class ConfigCommand extends Command<void> {
  ConfigCommand(ProviderContainer ref) {
    addSubcommand(_PathCommand(ref));
    addSubcommand(_EditCommand(ref));
    addSubcommand(_GetCommand(ref));
    addSubcommand(_SetCommand(ref));
  }

  @override
  final name = 'config';

  @override
  final description = "View or edit pomelo's configuration.";
}

class _PathCommand extends PomeloCommand {
  _PathCommand(super.ref);

  @override
  final name = 'path';

  @override
  final description = 'Print the path to config.yaml.';

  @override
  void run() {
    arguments(max: 0);
    out.writeln(paths.configFile);
  }
}

class _EditCommand extends PomeloCommand {
  _EditCommand(super.ref);

  @override
  final name = 'edit';

  @override
  final description = r'Open config.yaml in $EDITOR.';

  @override
  Future<void> run() async {
    arguments(max: 0);
    final path = paths.configFile;
    // Something to open on first use. A file that doesn't parse opens too:
    // this is how to mend it.
    if (!File(path).existsSync()) ref.read(configFileProvider).load();

    // Through the shell, as $EDITOR can hold arguments: `code --wait`.
    final editor = await Process.start('/bin/sh', [
      '-c',
      r'${EDITOR:-vi} "$1"',
      'sh',
      path,
    ], mode: ProcessStartMode.inheritStdio);
    final exitCode = await editor.exitCode;
    if (exitCode != 0) {
      throw PomeloException('the editor ended with code $exitCode');
    }
  }
}

class _GetCommand extends PomeloCommand {
  _GetCommand(super.ref);

  @override
  final name = 'get';

  @override
  String get description =>
      'Print a config value.\n\nKeys: ${Config.keys.join(', ')}';

  @override
  String get invocation => 'pomelo config get <key>';

  @override
  void run() {
    final key = arguments(min: 1, max: 1).single;
    out.writeln(ref.read(configProvider).get(key));
  }
}

class _SetCommand extends PomeloCommand {
  _SetCommand(super.ref);

  @override
  final name = 'set';

  @override
  String get description =>
      'Set a config value.\n\nKeys: ${Config.keys.join(', ')}, and '
      'auto_advance to set both auto_start keys at once';

  @override
  String get invocation => 'pomelo config set <key> <value>';

  @override
  void run() {
    final [key, value] = arguments(min: 2, max: 2);
    final config = ref.read(configProvider)..set(key, value);
    ref.read(configFileProvider).save(config);
  }
}

class PresetsCommand extends PomeloCommand {
  PresetsCommand(super.ref);

  @override
  final name = 'presets';

  @override
  final description = 'List available timer presets.';

  @override
  void run() {
    arguments(max: 0);
    final config = ref.read(configProvider);
    config.presets.forEach((name, preset) {
      out.writeln(
        '${name == config.defaultPreset ? '* ' : '  '}${name.padRight(10)} '
        'focus=${preset.focus}m short_break=${preset.shortBreak}m '
        'long_break=${preset.longBreak}m cycle=${preset.cycleLength}',
      );
    });
  }
}
