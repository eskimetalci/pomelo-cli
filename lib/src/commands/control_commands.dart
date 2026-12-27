import '../session/control.dart';
import 'pomelo_command.dart';

/// Commands for the session running in another terminal.
abstract class _ControlCommand extends PomeloCommand {
  _ControlCommand(super.ref);

  Future<String> send(ControlCommand command) async {
    if (await launcher.findRunning() == null) throw noSession;
    return sendCommand(paths.socketFile, command);
  }
}

/// A command that is only its name.
class SimpleControlCommand extends _ControlCommand {
  SimpleControlCommand(
    super.ref, {
    required this.name,
    required this.description,
    this.done,
  });

  @override
  final String name;

  @override
  final String description;

  /// What to print when it worked; null for the session's own answer.
  final String? done;

  @override
  Future<void> run() async {
    arguments(max: 0);
    final answer = await send(ControlCommand(name));
    out.writeln(done ?? answer);
  }
}

class SwitchCommand extends _ControlCommand {
  SwitchCommand(super.ref);

  @override
  final name = 'switch';

  @override
  final description =
      'Close the current segment and start logging against a new task.';

  @override
  String get invocation => 'pomelo switch <task>';

  @override
  Future<void> run() async {
    final task = arguments(min: 1).join(' ').trim();
    await send(ControlCommand(name, task: task));
    out.writeln('Switched to task "$task".');
  }
}
