import 'dart:convert';
import 'dart:io';

import 'package:pomelo_core/pomelo_core.dart';
import 'package:yaml/yaml.dart';

import 'errors.dart';

/// One named timer configuration, in minutes.
class Preset {
  const Preset({
    required this.focus,
    required this.shortBreak,
    required this.longBreak,
    required this.cycleLength,
  });

  Preset.fromCore(TimerPreset preset)
    : focus = preset.focusDurationSeconds ~/ 60,
      shortBreak = preset.shortBreakDurationSeconds ~/ 60,
      longBreak = preset.longBreakDurationSeconds ~/ 60,
      cycleLength = preset.cycleLength;

  final int focus;
  final int shortBreak;
  final int longBreak;

  /// How many focus phases come before a long break.
  final int cycleLength;
}

/// The app's preset ids that go by another name here.
const _presetAliases = {'deep_work': 'deepWork'};

/// The contents of config.yaml.
class Config {
  /// The defaults: the app's presets, with every phase starting by itself.
  Config();

  /// Reads config.yaml over the defaults. A file from before `auto_advance`
  /// was split in two still has that key: it sets both `auto_start` keys
  /// unless they are there too.
  factory Config.parse(String source) {
    final config = Config();
    final root = _map(loadYaml(source), 'config');
    T read<T>(Map<dynamic, dynamic> map, String key, T fallback) {
      final value = map[key];
      if (value == null) return fallback;
      if (value is T) return value;
      throw FormatException('$key: expected ${_typeNames[T]}, got "$value"');
    }

    config.defaultPreset = read(root, 'default_preset', config.defaultPreset);
    final autoAdvance = read(root, 'auto_advance', true);
    config
      ..autoStartBreak = read(root, 'auto_start_break', autoAdvance)
      ..autoStartFocus = read(root, 'auto_start_focus', autoAdvance)
      ..longBreakEnabled = read(root, 'long_break_enabled', true)
      ..keepAwake = read(root, 'keep_awake', false);

    final minutes = read(_map(root['free'], 'free'), 'remind_after_minutes', 0);
    config.freeRemindAfterMinutes = minutes < 0 ? 0 : minutes;

    for (final entry in _map(root['presets'], 'presets').entries) {
      final name = '${entry.key}';
      final values = _map(entry.value, name);
      final base = config.presets[name] ?? Preset.fromCore(TimerPreset.classic);
      config.presets[name] = Preset(
        focus: read(values, 'focus', base.focus),
        shortBreak: read(values, 'short_break', base.shortBreak),
        longBreak: read(values, 'long_break', base.longBreak),
        cycleLength: read(values, 'cycle', base.cycleLength),
      );
    }

    final reminders = _map(root['reminders'], 'reminders');
    config
      ..remindersEnabled = read(reminders, 'enabled', true)
      ..completeReminders = read(reminders, 'complete_on_session_end', true)
      ..notificationsEnabled = read(
        _map(root['notifications'], 'notifications'),
        'enabled',
        true,
      );
    return config;
  }

  String defaultPreset = 'classic';
  bool autoStartBreak = true;
  bool autoStartFocus = true;
  bool longBreakEnabled = true;
  bool keepAwake = false;

  /// In a free session, notify once after this many minutes. 0 is never.
  int freeRemindAfterMinutes = 0;
  final Map<String, Preset> presets = {
    for (final preset in TimerPreset.all)
      _presetAliases[preset.id] ?? preset.id: Preset.fromCore(preset),
  };
  bool remindersEnabled = true;
  bool completeReminders = true;
  bool notificationsEnabled = true;

  /// The preset called [name], or that the app calls [name].
  Preset preset(String name) {
    final preset = presets[name] ?? presets[_presetAliases[name]];
    if (preset != null) return preset;
    throw PomeloException(
      'unknown preset "$name" (available: ${presets.keys.join(', ')})',
    );
  }

  /// The keys `pomelo config get` and `set` take. The old `auto_advance`
  /// works too.
  static Iterable<String> get keys =>
      _settings.keys.where((key) => key != 'auto_advance');

  String get(String key) => _setting(key).get(this);

  void set(String key, String value) => _setting(key).set(this, value);

  static _Setting _setting(String key) =>
      _settings[key] ?? (throw PomeloException('unknown config key "$key"'));

  static final Map<String, _Setting> _settings = {
    'default_preset': _Setting((c) => c.defaultPreset, (c, value) {
      if (!c.presets.containsKey(value)) {
        throw PomeloException('unknown preset "$value"');
      }
      c.defaultPreset = value;
    }),
    'auto_start_break': _Setting.flag(
      (c) => c.autoStartBreak,
      (c, on) => c.autoStartBreak = on,
    ),
    'auto_start_focus': _Setting.flag(
      (c) => c.autoStartFocus,
      (c, on) => c.autoStartFocus = on,
    ),
    'auto_advance': _Setting.flag(
      (c) => c.autoStartBreak && c.autoStartFocus,
      (c, on) => c.autoStartBreak = c.autoStartFocus = on,
    ),
    'long_break_enabled': _Setting.flag(
      (c) => c.longBreakEnabled,
      (c, on) => c.longBreakEnabled = on,
    ),
    'keep_awake': _Setting.flag(
      (c) => c.keepAwake,
      (c, on) => c.keepAwake = on,
    ),
    'free.remind_after_minutes': _Setting(
      (c) => '${c.freeRemindAfterMinutes}',
      (c, value) {
        final minutes = int.tryParse(value);
        if (minutes == null || minutes < 0) {
          throw const PomeloException(
            'free.remind_after_minutes must be a whole number of minutes, '
            '0 for never',
          );
        }
        c.freeRemindAfterMinutes = minutes;
      },
    ),
    'reminders.enabled': _Setting.flag(
      (c) => c.remindersEnabled,
      (c, on) => c.remindersEnabled = on,
    ),
    'reminders.complete_on_session_end': _Setting.flag(
      (c) => c.completeReminders,
      (c, on) => c.completeReminders = on,
    ),
    'notifications.enabled': _Setting.flag(
      (c) => c.notificationsEnabled,
      (c, on) => c.notificationsEnabled = on,
    ),
  };

  String toYaml() {
    final out = StringBuffer()
      ..writeln('default_preset: ${_scalar(defaultPreset)}')
      ..writeln('auto_start_break: $autoStartBreak')
      ..writeln('auto_start_focus: $autoStartFocus')
      ..writeln('long_break_enabled: $longBreakEnabled')
      ..writeln('keep_awake: $keepAwake')
      ..writeln('free:')
      ..writeln('    remind_after_minutes: $freeRemindAfterMinutes')
      ..writeln('presets:');
    presets.forEach((name, preset) {
      out
        ..writeln('    ${_scalar(name)}:')
        ..writeln('        focus: ${preset.focus}')
        ..writeln('        short_break: ${preset.shortBreak}')
        ..writeln('        long_break: ${preset.longBreak}')
        ..writeln('        cycle: ${preset.cycleLength}');
    });
    out
      ..writeln('reminders:')
      ..writeln('    enabled: $remindersEnabled')
      ..writeln('    complete_on_session_end: $completeReminders')
      ..writeln('notifications:')
      ..writeln('    enabled: $notificationsEnabled');
    return out.toString();
  }

  /// [text] as YAML: plain when that reads back as the same text, quoted
  /// otherwise. A JSON string is a YAML string too.
  static String _scalar(String text) =>
      RegExp(r'^[A-Za-z][\w-]*$').hasMatch(text) && loadYaml(text) == text
      ? text
      : jsonEncode(text);
}

const _typeNames = {
  int: 'a whole number',
  bool: 'true or false',
  String: 'text',
};

Map<dynamic, dynamic> _map(Object? value, String name) => switch (value) {
  null => const {},
  Map() => value,
  _ => throw FormatException('$name: expected a list of settings'),
};

class _Setting {
  const _Setting(this.get, this.set);

  _Setting.flag(bool Function(Config) get, void Function(Config, bool on) set)
    : get = ((c) => '${get(c)}'),
      set = ((c, value) => set(c, _flag(value)));

  final String Function(Config) get;
  final void Function(Config, String value) set;

  static bool _flag(String value) => switch (value.toLowerCase()) {
    'true' || 't' || '1' => true,
    'false' || 'f' || '0' => false,
    _ => throw PomeloException('expected true or false, got "$value"'),
  };
}

/// config.yaml on disk.
class ConfigFile {
  const ConfigFile(this.path);

  final String path;

  /// Reads the file, writing it with the defaults on first use.
  Config load() {
    final file = File(path);
    if (!file.existsSync()) {
      final config = Config();
      save(config);
      return config;
    }
    try {
      return Config.parse(file.readAsStringSync());
    } on FormatException catch (error) {
      // YamlException is one too.
      throw PomeloException('reading $path: ${error.message}');
    }
  }

  void save(Config config) => File(path).writeAsStringSync(config.toYaml());
}
