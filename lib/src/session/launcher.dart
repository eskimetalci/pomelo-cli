import 'dart:io';

import 'package:clock/clock.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:riverpod/riverpod.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import '../errors.dart';
import '../git_repo.dart';
import '../providers.dart';
import '../stats/ranges.dart';
import 'control.dart';
import 'focus_session.dart';
import 'session_state.dart';
import 'session_view.dart';

/// Prepares sessions and runs them, for `pomelo start` and for the menu.
class SessionLauncher {
  const SessionLauncher(this._ref);

  final ProviderContainer _ref;

  /// The session running now, if any. Clears away what a killed one left.
  Future<SavedSnapshot?> findRunning() async {
    final file = _ref.read(snapshotFileProvider);
    final snapshot = file.read();
    if (snapshot == null) return null;
    final socket = _ref.read(pathsProvider).socketFile;
    if (await isSessionRunning(socket)) return snapshot;
    file.clear();
    return null;
  }

  /// Two sessions can't run at once: throws when there is one.
  Future<void> refuseSecond() async {
    final running = await findRunning();
    if (running == null) return;
    throw PomeloException(
      'a session is already running (pid ${running.pid}) — use '
      '`pomelo status`, `pomelo pause`, or `pomelo stop`',
    );
  }

  SessionSetup newSession({
    required String presetName,
    required CountdownConfig timer,
    String? taskName,
    String? reminderId,
    GitRepo? repo,
  }) {
    final database = _ref.read(databaseProvider);
    return SessionSetup(
      id: const Uuid().v4(),
      presetName: presetName,
      timer: timer,
      completedToday: database.focusCompletionsSince(
        rangeStart('today', clock.now()),
      ),
      taskId: taskName == null
          ? null
          : database.taskId(taskName, reminderId: reminderId),
      taskName: taskName,
      reminderId: reminderId,
      branchId: repo == null
          ? null
          : database.branchId(
              repoId: database.repoId(path: repo.path, name: repo.name),
              name: repo.branch,
            ),
      repoName: repo?.name,
      branchName: repo?.branch,
    );
  }

  /// Runs a session until it ends, shown in the view [viewOf] makes, and
  /// taking commands from other terminals.
  Future<FocusSession> run(
    SessionSetup setup,
    SessionView Function(FocusSession) viewOf, {
    bool keepAwake = false,
  }) async {
    final session = _ref.read(focusSessionProvider(setup));
    final view = viewOf(session);
    final server = await ControlServer.start(
      _ref.read(pathsProvider).socketFile,
      session.handle,
    );
    void Function()? letSleep;
    try {
      if (keepAwake) {
        try {
          letSleep = await _ref.read(keepAwakeProvider)();
        } on Exception catch (error) {
          view.showProblem("Can't keep the Mac awake: $error");
        }
      }
      session.start();
      await view.show();
    } finally {
      letSleep?.call();
      await server.close();
    }
    return session;
  }
}

/// The timer settings of [preset] with what [config] says starts by itself.
CountdownConfig timerFor(Preset preset, Config config) => CountdownConfig(
  focusDurationSeconds: 60 * preset.focus,
  shortBreakDurationSeconds: 60 * preset.shortBreak,
  longBreakDurationSeconds: 60 * preset.longBreak,
  focusCycleLength: preset.cycleLength,
  longBreakEnabled: config.longBreakEnabled,
  autoStartBreak: config.autoStartBreak,
  autoStartFocus: config.autoStartFocus,
);

/// The folder's repository, or null outside one.
Future<GitRepo?> repoHere() => GitRepo.detect(Directory.current.path);
