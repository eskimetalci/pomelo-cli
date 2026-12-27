import 'package:args/command_runner.dart';
import 'package:riverpod/riverpod.dart';

import '../paths.dart';
import '../providers.dart';
import '../session/launcher.dart';

/// A command with what pomelo's commands share.
abstract class PomeloCommand extends Command<void> {
  PomeloCommand(this.ref);

  final ProviderContainer ref;

  StringSink get out => ref.read(outputProvider);
  Paths get paths => ref.read(pathsProvider);

  /// The arguments after the options, at least [min] and at most [max].
  List<String> arguments({int min = 0, int? max}) {
    final rest = argResults!.rest;
    if (rest.length < min) usageException('Missing argument.');
    if (max != null && rest.length > max) {
      usageException('Unexpected argument "${rest[max]}".');
    }
    return rest;
  }

  SessionLauncher get launcher => SessionLauncher(ref);
}
