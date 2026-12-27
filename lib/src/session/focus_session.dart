import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:pomelo_core/pomelo_core.dart';
import 'package:sqlite3/sqlite3.dart';

import '../config.dart';
import '../errors.dart';
import '../format.dart';
import '../platform/notifications.dart';
import '../platform/reminders.dart';
import '../storage/database.dart';
import '../storage/saved_session.dart';
import 'control.dart';
import 'session_state.dart';

/// A stretch shorter than this isn't logged: a task swapped right after a
/// phase starts is a correction, not time worth recording.
const minimumLogged = Duration(minutes: 1);

/// What a session is started with.
class SessionSetup {
  /// Goes on with [saved] where it was.
  SessionSetup.load(SavedSession saved)
    : this(
        id: saved.id,
        presetName: saved.presetName,
        timer: saved.position.config,
        position: saved.position,
        taskId: saved.taskId,
        taskName: saved.taskName,
        branchId: saved.branchId,
        repoName: saved.repoName,
        branchName: saved.branchName,
      );

  const SessionSetup({
    required this.id,
    required this.presetName,
    required this.timer,
    this.position,
    this.completedToday = 0,
    this.taskId,
    this.taskName,
    this.reminderId,
    this.branchId,
    this.repoName,
    this.branchName,
  });

  final String id;
  final String presetName;
  final CountdownConfig timer;

  /// Where a loaded session goes on from; null for a new one.
  final CountdownState? position;

  /// Focus phases finished earlier today, for the place in the cycle.
  final int completedToday;
  final int? taskId;
  final String? taskName;

  /// The macOS reminder [taskName] came from, to complete at the end.
  final String? reminderId;
  final int? branchId;
  final String? repoName;
  final String? branchName;
}

/// How a session came to its end.
enum SessionEnd {
  stopped,

  /// `pomelo stop` ended it from another terminal.
  stoppedElsewhere,

  /// A free session reached its eight hours.
  capped,
}

/// One `pomelo start`: runs the timer, logs its time against a task and a
/// branch, and tells the person when a phase ends. Knows nothing about the
/// terminal it runs in.
class FocusSession {
  FocusSession({
    required this.setup,
    required CountdownCubit timer,
    required TimerEventBus events,
    required PomeloDatabase database,
    required Config config,
    required Notifications notifications,
    required Reminders reminders,
    required SnapshotFile snapshotFile,
  }) : _timer = timer,
       _events = events,
       _database = database,
       _config = config,
       _notifications = notifications,
       _reminders = reminders,
       _snapshotFile = snapshotFile,
       _taskId = setup.taskId,
       _taskName = setup.taskName,
       _reminderId = setup.reminderId;

  final SessionSetup setup;
  final CountdownCubit _timer;
  final TimerEventBus _events;
  final PomeloDatabase _database;
  final Config _config;
  final Notifications _notifications;
  final Reminders _reminders;
  final SnapshotFile _snapshotFile;

  int? _taskId;
  String? _taskName;
  String? _reminderId;

  /// The stretch being timed now, to log when it ends. Null while paused or
  /// waiting for the next phase.
  _Stretch? _stretch;

  StreamSubscription<TimerEvent>? _subscription;
  Timer? _reminderTimer;
  Timer? _saveTimer;
  Future<void>? _lastNotification;
  bool _ending = false;
  bool _stoppedElsewhere = false;
  final _ended = Completer<SessionEnd>();

  /// Once it has [ended]: whether the session can be loaded to go on.
  bool canLoad = false;

  CountdownState get state => _timer.state;
  String? get taskName => _taskName;

  /// Completes when the session is over and everything is saved.
  Future<SessionEnd> get ended => _ended.future;

  /// Called when something couldn't be saved; the timer goes on.
  void Function(String message)? onProblem;

  /// Called when the phase or its status changes.
  void Function()? onChange;

  void start() {
    final position = setup.position;
    _subscription = _events.events.listen(_onEvent);
    if (position == null) {
      _database.createSession(
        id: setup.id,
        presetName: setup.presetName,
        timer: setup.timer,
        startedAt: clock.now(),
      );
      _timer
        ..updateConfig(setup.timer)
        ..restoreDailyCyclePosition(setup.completedToday)
        ..startFocus();
    } else {
      _database.reopenSession(setup.id);
      _timer
        ..updateConfig(setup.timer)
        ..restorePaused(position)
        ..resume();
    }
    _save(_writeSnapshot);
    _saveTimer = Timer.periodic(const Duration(minutes: 1), (_) => _saveAll());

    final remindAfter = Duration(minutes: setup.timer.freeReminderMinutes ?? 0);
    // One that has passed was sent before the session was loaded.
    if (setup.timer.isFree && state.elapsedAt(clock.now()) < remindAfter) {
      _remindAfter(remindAfter);
    }
  }

  void togglePause() {
    if (state.isRunning) {
      _timer.pause();
    } else if (state.isPaused) {
      _timer.resume();
    }
  }

  /// Goes on to the next phase and says which.
  String skip() {
    final wasWaiting = state.isCompleted;
    if (!_timer.skip()) {
      throw const PomeloException('a free session has no phases to skip');
    }
    return '${wasWaiting ? 'advanced' : 'skipped'} to '
        '${phaseLabel(state.phase)}';
  }

  /// Logs the time so far to the task until now, and the rest to [name].
  void switchTask(String name) {
    final id = _database.taskId(name);
    final now = clock.now();
    final stretch = _stretch;
    if (stretch != null) {
      _logStretch(now);
      _stretch = _Stretch(stretch.phase, stretch.cycleNumber, now);
    }
    _taskId = id;
    _taskName = name;
    _reminderId = null;
    _save(_writeSnapshot);
    _save(_savePosition);
  }

  Future<SessionEnd> stop({bool fromElsewhere = false}) {
    if (_ending) return ended;
    _stoppedElsewhere = fromElsewhere;
    _save(_savePosition); // the timer forgets it when it stops
    _timer.stop();
    return ended;
  }

  /// Carries out a command from another terminal.
  Future<String> handle(ControlCommand command) async {
    switch (command.name) {
      case 'pause':
        if (!state.isRunning) throw const PomeloException('not running');
        _timer.pause();
        return 'paused';
      case 'resume':
        if (!state.isPaused) throw const PomeloException('not paused');
        _timer.resume();
        return 'resumed';
      case 'skip':
        return skip();
      case 'switch':
        final task = command.task?.trim() ?? '';
        if (task.isEmpty) throw const PomeloException('task name required');
        switchTask(task);
        return 'switched to task "$task"';
      case 'stop':
        await stop(fromElsewhere: true);
        return 'stopped';
      default:
        throw PomeloException('unknown command: ${command.name}');
    }
  }

  void _onEvent(TimerEvent event) {
    if (_ending) return;
    switch (event) {
      case TimerPhaseStarted():
        _stretch = _Stretch(
          event.phase,
          state.cycleNumber,
          event.endTime.subtract(event.duration),
        );
      case TimerPaused():
        _logStretch(clock.now());
      case TimerPhaseCompleted():
        _logStretch(event.endedAt);
        if (!event.endedEarly) _onPhaseRanOut(event);
      case TimerStopped():
        _logStretch(clock.now());
        final how = _stoppedElsewhere
            ? SessionEnd.stoppedElsewhere
            : SessionEnd.stopped;
        unawaited(_end(how, clock.now()));
      case TimerTicked():
        return;
      case TimerResumed():
        break;
    }
    if (_ending) return;
    _save(_writeSnapshot);
    _save(_savePosition);
    onChange?.call();
  }

  void _onPhaseRanOut(TimerPhaseCompleted event) {
    if (setup.timer.isFree) {
      _notify('Free session reached 8 hours and was stopped');
      unawaited(_end(SessionEnd.capped, event.endedAt));
      return;
    }
    if (event.completedPhase == TimerPhase.focus) {
      _save(() => _database.addFocusCompletion(setup.id, at: event.endedAt));
    }
    final finished = phaseLabel(event.completedPhase);
    _notify(
      state.isRunning
          ? '$finished complete — starting ${phaseLabel(state.phase)}'
          : '$finished complete — press n or run `pomelo skip` to continue',
    );
  }

  /// Logs the stretch being timed as over at [endedAt].
  void _logStretch(DateTime endedAt) {
    _logSoFar(endedAt);
    _stretch = null;
  }

  void _logSoFar(DateTime until) {
    final stretch = _stretch;
    if (stretch == null ||
        until.difference(stretch.startedAt) < minimumLogged) {
      return;
    }
    _save(() {
      final logId = stretch.logId;
      if (logId != null) {
        _database.extendLog(
          logId,
          startedAt: stretch.startedAt,
          endedAt: until,
        );
        return;
      }
      stretch.logId = _database.addLog(
        sessionId: setup.id,
        phase: stretch.phase,
        cycleNumber: stretch.cycleNumber,
        startedAt: stretch.startedAt,
        endedAt: until,
        taskId: _taskId,
        branchId: setup.branchId,
      );
    });
  }

  /// Saves everything so far, so a session that is cut off loses a minute at
  /// most.
  void _saveAll() {
    // A phase that ran out while the computer slept is about to end by
    // itself, at the right time.
    if (state.isRunning && state.remainingSeconds == 0) return;
    _logSoFar(clock.now());
    _save(_savePosition);
  }

  void _savePosition() {
    final position = state.resumePoint;
    if (position == null) return;
    _database.savePosition(
      setup.id,
      position: position,
      at: clock.now(),
      taskId: _taskId,
      branchId: setup.branchId,
    );
  }

  /// One notification once the focus time of a free session passes [limit].
  /// Paused time doesn't count.
  void _remindAfter(Duration limit) {
    _reminderTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!state.isRunning || state.elapsedAt(clock.now()) < limit) return;
      timer.cancel();
      _notify("You've been focusing for ${formatMinutes(limit)}");
    });
  }

  Future<void> _end(SessionEnd how, DateTime at) async {
    _ending = true;
    _reminderTimer?.cancel();
    _saveTimer?.cancel();
    unawaited(_subscription?.cancel());
    _save(
      () => _database.endSession(
        setup.id,
        at: at,
        status: how == SessionEnd.capped ? 'completed' : 'stopped',
      ),
    );
    _save(_snapshotFile.clear);
    _save(() {
      // Nothing worth going on with: it ran to its end, or barely started.
      if (how == SessionEnd.capped || !_database.hasLogs(setup.id)) {
        _database.forgetPosition(setup.id);
      } else {
        canLoad = true;
      }
    });

    final reminderId = _reminderId;
    if (reminderId != null &&
        _config.remindersEnabled &&
        _config.completeReminders) {
      try {
        await _reminders.complete(reminderId);
      } on Exception catch (error) {
        onProblem?.call("Couldn't complete the reminder: $error");
      }
    }
    await _lastNotification;
    _ended.complete(how);
  }

  void _notify(String message) {
    if (!_config.notificationsEnabled) return;
    _lastNotification = _notifications.send(message);
  }

  void _writeSnapshot() => _snapshotFile.write(
    SessionSnapshot(
      pid: pid,
      sessionId: setup.id,
      presetName: setup.presetName,
      timer: state,
      taskName: _taskName,
      repoName: setup.repoName,
      branchName: setup.branchName,
    ),
  );

  /// Runs [write], reporting a failure instead of letting it end the timer.
  void _save(void Function() write) {
    try {
      write();
    } on SqliteException catch (error) {
      onProblem?.call("Couldn't save to the database: ${error.message}");
    } on FileSystemException catch (error) {
      onProblem?.call("Couldn't save the session's state: $error");
    }
  }
}

class _Stretch {
  _Stretch(this.phase, this.cycleNumber, this.startedAt);

  final TimerPhase phase;
  final int cycleNumber;
  final DateTime startedAt;

  /// Its log, once it is long enough to have one.
  int? logId;
}
