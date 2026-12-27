import 'dart:io';

import 'package:path/path.dart' as p;

import 'errors.dart';

/// Where pomelo keeps its config, data and the state of a running session.
/// Folders are made when a path in them is asked for.
class Paths {
  const Paths(this.home);

  factory Paths.fromEnvironment() {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      throw const PomeloException(r'$HOME is not set');
    }
    return Paths(home);
  }

  final String home;

  String get configFile =>
      _in(p.join(home, '.config', 'pomelo'), 'config.yaml');

  String get _dataFolder =>
      p.join(home, 'Library', 'Application Support', 'pomelo');

  String get databaseFile => _in(_dataFolder, 'pomelo.db');

  /// The snapshot of a running session, for `pomelo status`.
  String get stateFile => _in(p.join(_dataFolder, 'run'), 'state.json');

  /// The socket a running session takes commands on.
  String get socketFile => _in(p.join(_dataFolder, 'run'), 'control.sock');

  static String _in(String folder, String file) {
    Directory(folder).createSync(recursive: true);
    return p.join(folder, file);
  }
}
