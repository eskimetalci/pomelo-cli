import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../errors.dart';

/// Thrown when a command has no running session to go to.
const noSession = PomeloException(
  'no focus session is currently running (start one with `pomelo start`)',
);

const _patience = Duration(seconds: 2);

/// Something to do to the running session, sent from another terminal: one
/// line of JSON each way over a Unix socket.
class ControlCommand {
  const ControlCommand(this.name, {this.task});

  factory ControlCommand.fromJson(Map<String, dynamic> json) =>
      ControlCommand(json['cmd'] as String, task: json['task'] as String?);

  /// `pause`, `resume`, `skip`, `switch` or `stop`.
  final String name;

  /// The new task, for `switch`.
  final String? task;

  Map<String, Object?> toJson() => {'cmd': name, 'task': ?task};
}

/// Takes commands for the running session on a socket.
class ControlServer {
  ControlServer._(this._socket, this._path, this._handle);

  /// Listens at [path], in place of a socket a killed session left there.
  /// [handle] carries out a command and says what it did, or throws a
  /// [PomeloException].
  static Future<ControlServer> start(
    String path,
    Future<String> Function(ControlCommand) handle,
  ) async {
    _deleteSocket(path);
    final socket = await ServerSocket.bind(_address(path), 0);
    final server = ControlServer._(socket, path, handle);
    socket.listen((client) {
      final answer = server._answer(client);
      server._open.add(answer);
      answer.whenComplete(() => server._open.remove(answer));
    });
    return server;
  }

  final ServerSocket _socket;
  final String _path;
  final Future<String> Function(ControlCommand) _handle;
  final Set<Future<void>> _open = {};

  Future<void> _answer(Socket client) async {
    try {
      final line = await _firstLine(client);
      if (line == null) return; // only checking whether anyone is here
      Map<String, Object?> reply;
      try {
        final json = jsonDecode(line) as Map<String, dynamic>;
        final message = await _handle(ControlCommand.fromJson(json));
        reply = {'ok': true, 'message': message};
      } on PomeloException catch (error) {
        reply = {'ok': false, 'error': error.message};
      } on Object catch (error) {
        reply = {'ok': false, 'error': 'invalid command: $error'};
      }
      client.writeln(jsonEncode(reply));
      await client.flush();
    } on Exception {
      return; // the other terminal went away
    } finally {
      client.destroy();
    }
  }

  /// Stops listening, once every command under way has its answer.
  Future<void> close() async {
    await _socket.close();
    await Future.wait(_open.toList());
    _deleteSocket(_path);
  }
}

/// Sends [command] to the session listening at [path] and returns what it
/// did. Throws [noSession] when none answers.
Future<String> sendCommand(String path, ControlCommand command) async {
  final String? line;
  try {
    final socket = await Socket.connect(_address(path), 0, timeout: _patience);
    try {
      socket.writeln(jsonEncode(command.toJson()));
      line = await _firstLine(socket);
    } finally {
      socket.destroy();
    }
  } on SocketException {
    throw noSession;
  }
  if (line == null) {
    throw const PomeloException('the running session did not answer');
  }
  final reply = jsonDecode(line) as Map<String, dynamic>;
  if (reply['ok'] == true) return reply['message'] as String? ?? '';
  throw PomeloException(reply['error'] as String? ?? 'the command failed');
}

/// Whether a session is listening at [path]. A killed one leaves its socket
/// behind, but nothing answers there.
Future<bool> isSessionRunning(String path) async {
  try {
    (await Socket.connect(_address(path), 0, timeout: _patience)).destroy();
    return true;
  } on SocketException {
    return false;
  }
}

InternetAddress _address(String path) =>
    InternetAddress(path, type: InternetAddressType.unix);

Future<String?> _firstLine(Socket socket) async {
  try {
    return await utf8.decoder
        .bind(socket)
        .transform(const LineSplitter())
        .cast<String?>()
        .firstWhere((_) => true, orElse: () => null)
        .timeout(_patience);
  } on TimeoutException {
    return null;
  }
}

void _deleteSocket(String path) {
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound) {
    File(path).deleteSync();
  }
}
