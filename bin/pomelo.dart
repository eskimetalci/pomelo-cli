import 'dart:async';
import 'dart:io';

import 'package:pomelo_cli/pomelo_cli.dart';

Future<void> main(List<String> args) async {
  // A closed terminal or pipe can't be printed to; the session's time is
  // saved all the same.
  unawaited(stdout.done.catchError((_) {}));
  unawaited(stderr.done.catchError((_) {}));

  final code = await runPomelo(args);
  await _finish(stdout);
  await _finish(stderr);
  exit(code); // listening for keys would keep the process open
}

/// Waits until [out] is written. Once it is closed at the other end that
/// never happens, so not for long.
Future<void> _finish(IOSink out) async {
  try {
    await out.flush().timeout(const Duration(seconds: 1));
  } on IOException {
    return;
  } on TimeoutException {
    return;
  }
}
