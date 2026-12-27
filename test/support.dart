import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pomelo_cli/src/platform/notifications.dart';
import 'package:pomelo_cli/src/platform/reminders.dart';
import 'package:pomelo_cli/src/terminal/terminal.dart';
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

/// A terminal whose keys the test presses, and that keeps what is drawn.
class FakeTerminal extends Terminal {
  FakeTerminal({this.hasKeyboard = true, this.columns = 80, this.rows = 24});

  @override
  final bool hasKeyboard;

  @override
  int columns;

  @override
  int rows;

  @override
  bool get hasScreen => true;

  @override
  bool hasColor = false;

  @override
  bool hasTrueColor = false;

  bool isOpen = false;

  /// The last screen drawn.
  String screen = '';

  @override
  void open({bool fullScreen = false}) => isOpen = true;

  @override
  void close() => isOpen = false;

  @override
  void write(String text) =>
      screen = text.replaceAll(RegExp(r'\x1b\[[0-9;]*[A-Za-z]'), '');

  /// Waits until [text] is on the screen.
  Future<void> see(Pattern text) async {
    final watch = Stopwatch()..start();
    while (!screen.contains(text)) {
      if (watch.elapsed > const Duration(seconds: 10)) {
        fail('"$text" did not come up. The screen:\n$screen');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// Presses each of [keys], giving the program time to take it in.
  Future<void> keys(List<String> keys) async {
    for (final key in keys) {
      press(key);
      await Future<void>.delayed(Duration.zero);
    }
  }
}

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
