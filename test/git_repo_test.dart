import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pomelo_cli/src/git_repo.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  void git(String folder, List<String> args) {
    final result = Process.runSync('git', [
      '-c',
      'user.name=test',
      '-c',
      'user.email=test@example.com',
      ...args,
    ], workingDirectory: folder);
    if (result.exitCode != 0) fail('git $args: ${result.stderr}');
  }

  late String folder;
  setUp(() {
    folder = tempFolder().path;
    git(folder, ['init', '-q', '-b', 'main']);
    git(folder, ['commit', '-q', '--allow-empty', '-m', 'init']);
  });

  /// Both ways to find it: asking git, and reading its files.
  Future<List<GitRepo?>> find(String folder) async => [
    await GitRepo.detect(folder),
    GitRepo.readWithoutGit(folder),
  ];

  test('finds the branch from a folder inside the repo', () async {
    git(folder, ['checkout', '-q', '-b', 'feature/foo']);
    final inside = Directory(p.join(folder, 'a', 'b'))
      ..createSync(recursive: true);
    for (final repo in await find(inside.path)) {
      expect(repo!.branch, 'feature/foo');
      expect(repo.path, folder);
      expect(repo.name, p.basename(folder));
    }
  });

  test('names a commit when no branch is checked out', () async {
    git(folder, ['checkout', '-q', '--detach']);
    for (final repo in await find(folder)) {
      expect(repo!.branch, matches(RegExp(r'^[0-9a-f]{7,}$')));
    }
  });

  test('finds the branch of a worktree', () async {
    final worktree = p.join(tempFolder().path, 'wt');
    git(folder, ['worktree', 'add', '-q', '-b', 'wt-branch', worktree]);
    for (final repo in await find(worktree)) {
      expect(repo!.branch, 'wt-branch');
      expect(repo.path, worktree);
    }
  });

  test('finds the branch before the first commit', () async {
    final fresh = tempFolder().path;
    git(fresh, ['init', '-q', '-b', 'trunk']);
    for (final repo in await find(fresh)) {
      expect(repo!.branch, 'trunk');
    }
  });

  test('is null outside a repo', () async {
    expect(await find(tempFolder().path), [null, null]);
  });
}
