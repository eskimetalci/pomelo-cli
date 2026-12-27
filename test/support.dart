import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pomelo_cli/src/platform/notifications.dart';
import 'package:pomelo_cli/src/platform/reminders.dart';
import 'package:test/test.dart';

/// A folder that is gone after the test. It is in /tmp because the path of a
/// socket can only be about 100 characters, and macOS's own temporary folder
/// uses up most of that.
Directory tempFolder() {
  final folder = Directory('/tmp').createTempSync('pom');
  addTearDown(() => folder.deleteSync(recursive: true));
  return Directory(folder.resolveSymbolicLinksSync());
}

String tempFile(String name) => p.join(tempFolder().path, name);

class RecordedNotifications implements Notifications {
  final List<String> sent = [];

  @override
  Future<void> send(String message) async => sent.add(message);
}

class FakeReminders implements Reminders {
  FakeReminders([this.list = const []]);

  final List<Reminder> list;
  final List<String> completed = [];

  @override
  Future<List<Reminder>> incomplete() async => list;

  @override
  Future<void> complete(String id) async => completed.add(id);
}
