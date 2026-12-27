import 'screen.dart';

/// The app's icon, a slice of the fruit: 11 by 11 pixels, `#` for a set one.
const _slice = [
  '   ## ##   ',
  '  ### ###  ',
  ' # ## ## # ',
  '### # # ###',
  '####   ####',
  '           ',
  '####   ####',
  '### # # ###',
  ' # ## ## # ',
  '  ### ###  ',
  '   ## ##   ',
];

/// The icon's color in each row of [_slice]: pale where the light falls, and
/// red at the rind below.
const _colors = [
  Shade(0xF6968D, 210),
  Shade(0xF6978D, 210),
  Shade(0xF69D91, 210),
  Shade(0xF69486, 210),
  Shade(0xF58474, 210),
  Shade(0xEF8475, 210),
  Shade(0xF47260, 203),
  Shade(0xF3705E, 203),
  Shade(0xF26957, 203),
  Shade(0xF25A49, 203),
  Shade(0xEB4536, 203),
];

/// How many characters wide [icon] is. It is six lines high.
const iconWidth = 11;

/// The icon in colors, two pixels to a character.
List<String> icon(Screen screen) => [
  for (var y = 0; y < _slice.length; y += 2)
    [
      for (var x = 0; x < iconWidth; x++)
        screen.pixels(_shadeAt(x, y), _shadeAt(x, y + 1)),
    ].join(),
];

Shade? _shadeAt(int x, int y) =>
    y < _slice.length && _slice[y][x] == '#' ? _colors[y] : null;
