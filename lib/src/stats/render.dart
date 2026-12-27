import 'dart:math';

import '../format.dart';
import 'summary.dart';

void renderSummary(StringSink out, String range, Summary summary) {
  out
    ..writeln('Focus time ($range)')
    ..writeln('  Total:    ${formatTotal(summary.seconds)}')
    ..writeln('  Sessions: ${summary.sessions}')
    ..writeln('  Avg:      ${formatTotal(summary.averageSeconds)}')
    ..writeln('  Longest:  ${formatTotal(summary.longestSeconds)}')
    ..writeln();
  renderBreakdown(out, 'By branch', summary.byBranch);
  out.writeln();
  renderBreakdown(out, 'By task', summary.byTask);
}

void renderBreakdown(StringSink out, String title, List<Breakdown> rows) {
  out.writeln('$title:');
  if (rows.isEmpty) {
    out.writeln('  (no focus segments logged)');
    return;
  }

  const header = ['LABEL', 'TIME', 'SESSIONS'];
  final cells = [
    for (final row in rows)
      [row.label, formatTotal(row.seconds), '${row.sessions}'],
  ];
  final widths = [
    for (var i = 0; i < header.length; i++)
      [header, ...cells].map((row) => row[i].runes.length).reduce(max),
  ];

  String line(String left, String middle, String right) =>
      left + widths.map((w) => '─' * (w + 2)).join(middle) + right;
  String row(List<String> cells, String Function(String, int) align) =>
      '│${[for (var i = 0; i < cells.length; i++) ' ${align(cells[i], widths[i])} '].join('│')}│';

  out
    ..writeln(line('┌', '┬', '┐'))
    ..writeln(row(header, _center))
    ..writeln(line('├', '┼', '┤'));
  for (final cell in cells) {
    out.writeln(row(cell, _left));
  }
  out.writeln(line('└', '┴', '┘'));
}

String _left(String text, int width) =>
    text + ' ' * (width - text.runes.length);

String _center(String text, int width) {
  final space = width - text.runes.length;
  return ' ' * (space ~/ 2) + text + ' ' * (space - space ~/ 2);
}
