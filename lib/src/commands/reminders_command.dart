import 'package:args/command_runner.dart';
import 'package:riverpod/riverpod.dart';

import '../providers.dart';
import 'pomelo_command.dart';

class RemindersCommand extends Command<void> {
  RemindersCommand(ProviderContainer ref) {
    addSubcommand(_ListCommand(ref));
  }

  @override
  final name = 'reminders';

  @override
  final description = 'Interact with the macOS Reminders app.';
}

class _ListCommand extends PomeloCommand {
  _ListCommand(super.ref);

  @override
  final name = 'list';

  @override
  final description = 'List incomplete reminders.';

  @override
  Future<void> run() async {
    arguments(max: 0);
    final reminders = await ref.read(remindersProvider).incomplete();
    if (reminders.isEmpty) out.writeln('No incomplete reminders.');
    for (final reminder in reminders) {
      out.writeln('${reminder.title.padRight(40)} [${reminder.list}]');
    }
  }
}
