import 'dart:io';

import '../errors.dart';

/// Stops the Mac and its display from sleeping until this process ends.
/// `caffeinate` watches the process itself, so the hold ends even if pomelo
/// is killed.
Future<void> keepAwake() async {
  if (!Platform.isMacOS) {
    throw const PomeloException('keep awake is only available on macOS');
  }
  await Process.start('caffeinate', [
    '-d',
    '-i',
    '-w',
    '$pid',
  ], mode: ProcessStartMode.detached);
}
