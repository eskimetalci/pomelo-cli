import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:pomelo_cli/src/paths.dart';
import 'package:pomelo_cli/src/session/control.dart';
import 'package:test/test.dart';

import 'support.dart';

/// Runs the real program, which sees no terminal here.
void main() {
  late Paths paths;
  setUp(() => paths = Paths(tempFolder().path));

  Future<Process> start() async {
    // /dev/null is what a program gets from nohup or a cron job.
    final process = await Process.start(
      '/bin/sh',
      [
        '-c',
        r'exec "$0" run bin/pomelo.dart start "a task" < /dev/null',
        Platform.resolvedExecutable,
      ],
      environment: {'HOME': paths.home},
    );
    addTearDown(() => process.kill(ProcessSignal.sigkill));
    while (!await isSessionRunning(paths.socketFile)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return process;
  }

  test('runs without a keyboard, from another terminal', () async {
    final process = await start();
    final output = process.stdout.transform(utf8.decoder).join();
    expect(
      await sendCommand(paths.socketFile, const ControlCommand('pause')),
      'paused',
    );
    await sendCommand(paths.socketFile, const ControlCommand('stop'));
    expect(await process.exitCode, 0);
    expect(
      await output,
      allOf(
        contains('no TTY detected'),
        contains('[PAUSED]'),
        contains('Stopped (from another terminal).'),
      ),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('ends when nobody reads what it prints', () async {
    final process = await start();
    await process.stdout.listen((_) {}).cancel();
    await sendCommand(paths.socketFile, const ControlCommand('stop'));
    expect(await process.exitCode, 0);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
