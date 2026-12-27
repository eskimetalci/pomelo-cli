import 'dart:io';

/// Shows desktop notifications. Only macOS has them for now.
abstract interface class Notifications {
  factory Notifications.forThisPlatform() =>
      Platform.isMacOS ? const _MacNotifications() : const _NoNotifications();

  Future<void> send(String message);
}

class _NoNotifications implements Notifications {
  const _NoNotifications();

  @override
  Future<void> send(String message) async {}
}

class _MacNotifications implements Notifications {
  const _MacNotifications();

  // The message goes in as an argument, so nothing in it is run as script.
  static const _script = '''
on run argv
	display notification (item 1 of argv) with title "pomelo"
end run''';

  /// Best effort: a notification that can't be shown never stops the timer.
  @override
  Future<void> send(String message) async {
    try {
      await Process.run('osascript', [
        '-e',
        _script,
        message,
      ]).timeout(const Duration(seconds: 3));
    } on Exception {
      return;
    }
  }
}
