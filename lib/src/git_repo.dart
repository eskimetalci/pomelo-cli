import 'dart:io';

import 'package:path/path.dart' as p;

/// The git repository a folder is in, and the branch it is on.
class GitRepo {
  GitRepo({required this.path, required this.branch, String? name})
    : name = name ?? p.basename(path);

  /// The repository's top folder.
  final String path;

  /// The branch, or a short commit id when none is checked out.
  final String branch;

  final String name;

  /// The repository [folder] is in, or null outside one, so a session can
  /// just be logged without a branch.
  static Future<GitRepo?> detect(String folder) async {
    try {
      final path = await _git(folder, ['rev-parse', '--show-toplevel']);
      if (path == null) return null;
      final branch =
          await _git(folder, ['symbolic-ref', '--short', 'HEAD']) ??
          await _git(folder, ['rev-parse', '--short', 'HEAD']);
      return branch == null ? null : GitRepo(path: path, branch: branch);
    } on ProcessException {
      return readWithoutGit(folder);
    }
  }

  static Future<String?> _git(String folder, List<String> args) async {
    final result = await Process.run('git', args, workingDirectory: folder);
    if (result.exitCode != 0) return null;
    final output = (result.stdout as String).trim();
    return output.isEmpty ? null : output;
  }

  /// Reads HEAD straight from disk, for a machine without the git command.
  /// In a worktree `.git` is a file that says where the real folder is.
  static GitRepo? readWithoutGit(String folder) {
    var top = p.absolute(folder);
    while (!FileSystemEntity.isDirectorySync(p.join(top, '.git')) &&
        !FileSystemEntity.isFileSync(p.join(top, '.git'))) {
      final parent = p.dirname(top);
      if (parent == top) return null;
      top = parent;
    }
    try {
      var gitFolder = p.join(top, '.git');
      if (FileSystemEntity.isFileSync(gitFolder)) {
        final line = File(gitFolder).readAsStringSync().trim();
        if (!line.startsWith('gitdir:')) return null;
        gitFolder = p.join(top, line.substring('gitdir:'.length).trim());
      }
      final head = File(p.join(gitFolder, 'HEAD')).readAsStringSync().trim();
      const branchPrefix = 'ref: refs/heads/';
      final branch = head.startsWith(branchPrefix)
          ? head.substring(branchPrefix.length)
          : head.substring(0, head.length < 7 ? head.length : 7);
      return GitRepo(path: top, branch: branch);
    } on FileSystemException {
      return null;
    }
  }
}
