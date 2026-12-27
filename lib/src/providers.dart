import 'dart:io';

import 'package:pomelo_core/pomelo_core.dart';
import 'package:riverpod/riverpod.dart';

import 'config.dart';
import 'paths.dart';
import 'platform/keep_awake.dart';
import 'platform/notifications.dart';
import 'platform/reminders.dart';
import 'session/focus_session.dart';
import 'session/session_state.dart';
import 'storage/database.dart';
import 'terminal/terminal.dart';

/// Where commands print.
final outputProvider = Provider<StringSink>((ref) => stdout);

final pathsProvider = Provider<Paths>((ref) => Paths.fromEnvironment());

final terminalProvider = Provider<Terminal>((ref) => ProcessTerminal());

final configFileProvider = Provider<ConfigFile>(
  (ref) => ConfigFile(ref.watch(pathsProvider).configFile),
);

/// The settings as they were when the command started.
final configProvider = Provider<Config>(
  (ref) => ref.watch(configFileProvider).load(),
);

final databaseProvider = Provider<PomeloDatabase>((ref) {
  final database = PomeloDatabase.open(ref.watch(pathsProvider).databaseFile);
  ref.onDispose(database.close);
  return database;
});

final snapshotFileProvider = Provider<SnapshotFile>(
  (ref) => SnapshotFile(ref.watch(pathsProvider).stateFile),
);

final notificationsProvider = Provider<Notifications>(
  (ref) => Notifications.forThisPlatform(),
);

final remindersProvider = Provider<Reminders>(
  (ref) => Reminders.forThisPlatform(),
);

/// Keeps the computer awake, until the function it gives back is called.
final keepAwakeProvider = Provider<Future<void Function()> Function()>(
  (ref) => keepAwake,
);

final timerEventBusProvider = Provider<TimerEventBus>((ref) {
  final bus = TimerEventBus();
  ref.onDispose(bus.dispose);
  return bus;
});

final countdownCubitProvider = Provider<CountdownCubit>((ref) {
  final cubit = CountdownCubit(eventBus: ref.watch(timerEventBusProvider));
  ref.onDispose(cubit.close);
  return cubit;
});

final focusSessionProvider = Provider.family<FocusSession, SessionSetup>(
  (ref, setup) => FocusSession(
    setup: setup,
    timer: ref.watch(countdownCubitProvider),
    events: ref.watch(timerEventBusProvider),
    database: ref.watch(databaseProvider),
    config: ref.watch(configProvider),
    notifications: ref.watch(notificationsProvider),
    reminders: ref.watch(remindersProvider),
    snapshotFile: ref.watch(snapshotFileProvider),
  ),
);
