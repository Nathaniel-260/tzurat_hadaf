// The runs of a line stand on their baselines at every layout width: the engine rounds the baseline of a paragraph to
// whole px, and a page is drawn larger than it was laid out. On synthetic data in the test font, whose Hebrew letters
// are squares that stand on the baseline.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tzurat_hadaf/tzurat_hadaf.dart';

import 'helpers.dart';

const _style = DafStyle(
  fonts: DafFonts(
    square: 'Ahem',
    rashi: 'Ahem',
    title: 'Ahem',
    fallback: [],
    squareSizeAdjust: 1,
    squareBaseline: 0.8,
    rashiBaseline: 0.8,
    titleBaseline: 0.8,
  ),
);

/// The width the page is drawn at, and its height.
const _width = 3000, _height = 1200;

/// Lines of several sizes, each of runs drawn in the line's paragraph and apart from it.
DafPage _page() => DafPage.fromJson({
  'v': 1,
  'tract': 'T',
  'page': 'P',
  'w': 1000,
  'h': 400,
  'boldEm': 1.3,
  'leadEm': 1.8,
  'runStyles': {
    'little': {'size': 0.63},
    'room': {'gap': 0.4},
    'wide': {'sx': 1.2, 'size': 0.87},
    'high': {'rise': 0.33, 'size': 0.71},
    'sign': {'rise': 0.47, 'size': 0.55},
  },
  'els': [
    for (final (i, size) in const [1.93, 2.0, 2.03, 2.06, 2.13, 2.17, 2.24, 2.29].indexed)
      {
        'c': ['line', 'g'],
        'r': 10.0,
        't': 4.0 + 12 * i,
        'w': 80.0,
        'h': 5.0,
        'fs': size,
        'natural': true,
        'runs': [
          ['אב', <String>[]],
          [
            'א',
            ['mk', 'sign'],
          ],
          [
            'גד',
            ['little'],
          ],
          [
            'הו',
            ['room'],
          ],
          [
            'זח',
            ['wide'],
          ],
          [
            'טי',
            ['high'],
          ],
          ['כל', <String>[]],
        ],
      },
  ],
});

/// The bottom of the ink at [x] between [top] and [bottom].
int _inkBottom(Uint8List image, double x, double top, double bottom) {
  for (var y = bottom.ceil() - 1; y >= top; y--) {
    if (image[(y * _width + x.round()) * 4] < 128) return y + 1;
  }
  fail('no ink at $x, $top-$bottom');
}

void main() {
  for (final layoutWidth in [600.0, 1000.0, 3000.0]) {
    testWidgets('laid out $layoutWidth wide, letters, boxes and carets are on the baselines', (tester) async {
      final page = DafPreparedPage.prepare(_page(), style: _style, layoutWidth: layoutWidth);
      addTearDown(page.dispose);
      final scale = _width / layoutWidth;
      for (final recorded in [false, true]) {
        if (recorded) page.prepareDrawing();
        final image = await pixels(tester, _width, _height, (c) => page.paintPage(c, Offset.zero & page.size * scale));
        for (final line in page.exportLayout().lines) {
          expect(line.runs, hasLength(7));
          for (final (i, run) in line.runs.indexed) {
            final reason = 'line ${line.element}, run $i';
            final em = page.page.elements[line.element].fontSize! / 100 * layoutWidth;
            expect(run.rise, closeTo(em * const [0, 0.47, 0, 0, 0, 0.33, 0][i], 1e-6), reason: reason);
            expect(run.baseline, closeTo(line.baseline - run.rise, 1e-6), reason: reason);
            for (final c in run.clusters) {
              // the test font goes .2 em below the baseline
              expect(c.rect.bottom, closeTo(run.baseline + 0.2 * run.fontSize, 0.02), reason: reason);
              expect(c.rect.height, closeTo(run.fontSize, 0.02), reason: reason);
              final ink = _inkBottom(image, c.rect.center.dx * scale, c.rect.top * scale, c.rect.bottom * scale + 3);
              // a letter is painted on a whole px of the image
              expect(ink, closeTo(run.baseline * scale, 0.51), reason: reason);
              if (run.isMark) continue;
              final caret = page.caretRect(line.element, c.start)!;
              expect(caret.bottom, closeTo(c.rect.bottom, 0.02), reason: reason);
            }
          }
        }
      }
    });
  }
}
