import 'dart:io';

import 'package:pomelo_cli/src/config.dart';
import 'package:pomelo_cli/src/errors.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('missing keys keep their defaults', () {
    final config = Config.parse('default_preset: sprint\n');
    expect(config.defaultPreset, 'sprint');
    expect(config.autoStartBreak, isTrue);
    expect(config.autoStartFocus, isTrue);
    expect(config.longBreakEnabled, isTrue);
    expect(config.keepAwake, isFalse);
    expect(config.freeRemindAfterMinutes, 0);
  });

  test('an empty file is all defaults', () {
    expect(Config.parse('').toYaml(), Config().toYaml());
  });

  test('the old auto_advance sets both halves', () {
    final config = Config.parse('auto_advance: false\n');
    expect(config.autoStartBreak, isFalse);
    expect(config.autoStartFocus, isFalse);
  });

  test('the new keys win over the old auto_advance', () {
    final config = Config.parse(
      'auto_advance: false\nauto_start_break: true\n',
    );
    expect(config.autoStartBreak, isTrue);
    expect(config.autoStartFocus, isFalse);
  });

  test('a negative reminder is off', () {
    final config = Config.parse('free:\n  remind_after_minutes: -5\n');
    expect(config.freeRemindAfterMinutes, 0);
  });

  test('presets are the ones in the app, by its ids too', () {
    final config = Config();
    expect(config.presets.keys, [
      'classic',
      'deepWork',
      'sprint',
      'beginner',
      'hardcore',
    ]);
    expect(config.preset('deep_work'), same(config.preset('deepWork')));
    expect(config.preset('sprint').shortBreak, 2);
    expect(() => config.preset('nope'), throwsA(isA<PomeloException>()));
  });

  test('a preset can change some values, or be new', () {
    final config = Config.parse('''
presets:
  classic: {focus: 30}
  "two words": {focus: 10, short_break: 1, long_break: 20, cycle: 2}
''');
    expect(config.preset('classic').focus, 30);
    expect(config.preset('classic').shortBreak, 5);
    expect(config.preset('two words').cycleLength, 2);
  });

  test('what is written reads back the same', () {
    final config = Config.parse('''
default_preset: "true"
auto_start_focus: false
keep_awake: true
free: {remind_after_minutes: 45}
presets:
  "true": {focus: 1}
  "a: b #c": {focus: 2}
notifications: {enabled: false}
''');
    final again = Config.parse(config.toYaml());
    expect(again.toYaml(), config.toYaml());
    expect(again.defaultPreset, 'true');
    expect(again.preset('a: b #c').focus, 2);
    expect(again.notificationsEnabled, isFalse);
  });

  test('a file that makes no sense says where', () {
    final path = tempFile('config.yaml');
    for (final text in ['keep_awake: perhaps', 'presets: 3', 'a: [']) {
      File(path).writeAsStringSync(text);
      expect(
        ConfigFile(path).load,
        throwsA(
          isA<PomeloException>().having(
            (e) => e.message,
            'message',
            contains(path),
          ),
        ),
        reason: text,
      );
    }
  });
}
