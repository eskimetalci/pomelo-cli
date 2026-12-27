import 'package:args/command_runner.dart';
import 'package:riverpod/riverpod.dart';

import '../errors.dart';
import '../paths.dart';
import '../providers.dart';
import '../session/control.dart';
import '../session/session_state.dart';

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

  /// The session running now, if any. Clears away what a killed one left.
  Future<SavedSnapshot?> runningSession() async {
    final file = ref.read(snapshotFileProvider);
    final snapshot = file.read();
    if (snapshot == null) return null;
    if (await isSessionRunning(paths.socketFile)) return snapshot;
    file.clear();
    return null;
  }
}

/// The start of the range `today`, `week` or `month`, from [now].
DateTime rangeStart(String range, DateTime now) => switch (range) {
  'today' => DateTime(now.year, now.month, now.day),
  'week' => DateTime(now.year, now.month, now.day - 7, now.hour, now.minute),
  'month' => DateTime(now.year, now.month, now.day - 30, now.hour, now.minute),
  _ => throw PomeloException(
    'unknown range "$range" (expected today, week, or month)',
  ),
};
