import '../version.dart';
import 'pomelo_command.dart';

class VersionCommand extends PomeloCommand {
  VersionCommand(super.ref);

  @override
  final name = 'version';

  @override
  final description = "Print pomelo's version.";

  @override
  void run() {
    arguments(max: 0);
    out.writeln('pomelo $pomeloVersion');
  }
}
