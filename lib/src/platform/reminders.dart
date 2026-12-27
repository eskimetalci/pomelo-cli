import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../errors.dart';

/// An incomplete reminder from the macOS Reminders app.
class Reminder {
  const Reminder({required this.id, required this.title, required this.list});

  final String id;
  final String title;
  final String list;
}

/// The macOS Reminders app, on this Mac.
abstract interface class Reminders {
  factory Reminders.forThisPlatform() =>
      Platform.isMacOS ? const _MacReminders() : const _NoReminders();

  /// Every incomplete reminder, from all lists.
  Future<List<Reminder>> incomplete();

  Future<void> complete(String id);
}

class _NoReminders implements Reminders {
  const _NoReminders();

  static const _error = PomeloException(
    'reminders integration is only supported on macOS',
  );

  @override
  Future<List<Reminder>> incomplete() => throw _error;

  @override
  Future<void> complete(String id) => throw _error;
}

class _MacReminders implements Reminders {
  const _MacReminders();

  static const _denied = PomeloException(
    'reminders access was denied or timed out — check System Settings > '
    'Privacy & Security > Automation and grant access to Reminders',
  );

  static const _fetch = '''
function run() {
  var Reminders = Application("Reminders");
  var lists = Reminders.lists();
  var result = [];
  for (var i = 0; i < lists.length; i++) {
    var items = lists[i].reminders.whose({completed: false})();
    for (var j = 0; j < items.length; j++) {
      result.push({id: items[j].id(), title: items[j].name(), list: lists[i].name()});
    }
  }
  return JSON.stringify(result);
}''';

  static const _complete = '''
function run(argv) {
  var Reminders = Application("Reminders");
  var lists = Reminders.lists();
  for (var i = 0; i < lists.length; i++) {
    var items = lists[i].reminders();
    for (var j = 0; j < items.length; j++) {
      if (items[j].id() === argv[0]) {
        items[j].completed = true;
        return "ok";
      }
    }
  }
  return "not_found";
}''';

  @override
  Future<List<Reminder>> incomplete() async {
    final items = jsonDecode(await _run(_fetch)) as List;
    return [
      for (final item in items.cast<Map<String, dynamic>>())
        Reminder(
          id: item['id'] as String,
          title: item['title'] as String,
          list: item['list'] as String,
        ),
    ];
  }

  @override
  Future<void> complete(String id) async {
    if (await _run(_complete, [id]) == 'not_found') {
      throw PomeloException(
        'reminder $id not found (it may have been deleted)',
      );
    }
  }

  static Future<String> _run(
    String script, [
    List<String> args = const [],
  ]) async {
    final ProcessResult result;
    try {
      result = await Process.run('osascript', [
        '-l',
        'JavaScript',
        '-e',
        script,
        ...args,
      ]).timeout(const Duration(seconds: 8));
    } on TimeoutException {
      throw _denied;
    }
    if (result.exitCode == 0) return (result.stdout as String).trim();

    final error = (result.stderr as String).trim();
    // Apple event errors for a timeout, no permission and an app that can't
    // be reached.
    const refusals = ['-1712', '-1743', '-600', 'not allowed'];
    if (refusals.any(error.contains)) throw _denied;
    throw PomeloException('osascript failed: $error');
  }
}
