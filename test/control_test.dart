import 'dart:async';
import 'dart:io';

import 'package:pomelo_cli/src/errors.dart';
import 'package:pomelo_cli/src/session/control.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late String path;
  setUp(() => path = tempFile('c.sock'));

  test('a command goes over and its answer comes back', () async {
    final server = await ControlServer.start(
      path,
      (command) async => '${command.name}: ${command.task}',
    );
    addTearDown(server.close);
    expect(
      await sendCommand(path, const ControlCommand('switch', task: 'çay "1"')),
      'switch: çay "1"',
    );
  });

  test('a refusal comes back as one', () async {
    final server = await ControlServer.start(
      path,
      (_) => throw const PomeloException('not paused'),
    );
    addTearDown(server.close);
    await expectLater(
      sendCommand(path, const ControlCommand('resume')),
      throwsA(
        isA<PomeloException>().having((e) => e.message, '', 'not paused'),
      ),
    );
  });

  test('nonsense gets an answer, and does not end the session', () async {
    final server = await ControlServer.start(path, (_) async => 'ok');
    addTearDown(server.close);
    final socket = await Socket.connect(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    );
    socket.writeln('{');
    expect(
      String.fromCharCodes(await socket.first),
      contains('invalid command'),
    );
    socket.destroy();
    expect(await sendCommand(path, const ControlCommand('pause')), 'ok');
  });

  test('closing waits for the answer under way', () async {
    final stopping = Completer<void>();
    final server = await ControlServer.start(path, (_) async {
      stopping.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return 'stopped';
    });
    final answer = sendCommand(path, const ControlCommand('stop'));
    await stopping.future;
    await server.close();
    expect(await answer, 'stopped');
    expect(FileSystemEntity.typeSync(path), FileSystemEntityType.notFound);
  });

  test('without a session there is nobody to ask', () async {
    expect(await isSessionRunning(path), isFalse);
    expect(sendCommand(path, const ControlCommand('stop')), throwsA(noSession));
  });
}
