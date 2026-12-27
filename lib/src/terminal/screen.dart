import 'dart:math';

import 'terminal.dart';

/// Draws whole screens in the middle of a [Terminal].
class Screen {
  const Screen(this.terminal);

  final Terminal terminal;

  String pink(String text) => _color('38;5;204', text);
  String green(String text) => _color('38;5;114', text);
  String yellow(String text) => _color('38;5;221', text);
  String dim(String text) => _color('38;5;245', text);
  String bold(String text) => _color('1', text);

  String _color(String code, String text) =>
      terminal.hasColor && text.isNotEmpty ? '\x1b[${code}m$text\x1b[0m' : text;

  /// Whether big letters [width] wide and a screen of [height] lines fit.
  bool fits({required int width, required int height}) =>
      terminal.columns >= width && terminal.rows >= height;

  /// Shows [lines], each centred, with [hints] about the keys at the bottom.
  /// It is one write, so nothing flickers.
  void draw(List<String> lines, {required String hints}) {
    final height = max(terminal.rows - 2, 1);
    final shown = lines.take(height).toList();
    final above = (height - shown.length) ~/ 2;
    final all = [
      for (var i = 0; i < above; i++) '',
      ...shown.map(_centre),
      for (var i = above + shown.length; i < height; i++) '',
      _centre(dim(hints)),
    ];
    terminal.write(
      '\x1b[H${all.map((line) => '$line\x1b[K').join('\n')}\x1b[J',
    );
  }

  String _centre(String line) {
    final space = terminal.columns - visibleLength(line);
    return space >= 0 ? ' ' * (space ~/ 2) + line : _clip(line);
  }

  /// [line] cut to the width of the screen, its colors left whole.
  String _clip(String line) {
    final out = StringBuffer();
    var left = terminal.columns - 1;
    for (final match in _part.allMatches(line)) {
      final part = match[0]!;
      if (part.startsWith('\x1b')) {
        out.write(part);
      } else if (left > 0) {
        out.write(part);
        left--;
      }
    }
    return '$out…';
  }
}

final _style = RegExp(r'\x1b\[[0-9;]*m');
final _part = RegExp(r'\x1b\[[0-9;]*m|[\s\S]', unicode: true);

/// How many characters of [text] show.
int visibleLength(String text) => text.replaceAll(_style, '').runes.length;

/// [lines] made equally long, so that they stay under each other when they
/// are centred. They are at least [width] wide.
List<String> block(Iterable<String> lines, {int width = 0}) {
  final widest = lines.map(visibleLength).fold(width, max);
  return [
    for (final line in lines) line + ' ' * (widest - visibleLength(line)),
  ];
}
