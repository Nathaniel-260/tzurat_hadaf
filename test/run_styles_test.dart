// Run styles (`runStyles`), the width of each space (`spaces`) and the scale of a natural line (`sx`), on a page of
// synthetic data in the test font, whose every glyph is a square of one em.

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tzurat_hadaf/src/engine.dart';
import 'package:tzurat_hadaf/tzurat_hadaf.dart';

import 'helpers.dart';

const _plain = <String>[];
const _face = DafFace('Ahem', baseline: 0.8);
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
  faces: {'Host': _face},
);

/// A page 1000 px wide and high at the default layout width, so 1% is 10 px.
DafPage _page(List<Map<String, dynamic>> els, [Map<String, dynamic> extra = const {}]) => DafPage.fromJson({
  'v': 1,
  'tract': 'T',
  'page': 'P',
  'w': 1000,
  'h': 1000,
  'boldEm': 1.3,
  'leadEm': 1.8,
  ...extra,
  'els': els,
});

/// A natural line of 20 px letters whose right edge is at x 900 and its baseline at y 116.
Map<String, dynamic> _line(List<Object?> runs, [Map<String, dynamic> more = const {}]) => {
  'c': ['line', 'g'],
  'r': 10.0,
  't': 10.0,
  'w': 60.0,
  'h': 2.0,
  'fs': 2.0,
  'natural': true,
  'runs': runs,
  ...more,
};

DafPreparedPage _prepare(DafPage page, [DafStyle style = _style]) {
  final p = DafPreparedPage.prepare(page, style: style);
  addTearDown(p.dispose);
  return p;
}

DafPreparedPage _styled(Map<String, Object?> style, List<Object?> runs, [Map<String, dynamic> more = const {}]) =>
    _prepare(
      _page(
        [_line(runs, more)],
        {
          'runStyles': {'s': style},
        },
      ),
    );

/// The union of the boxes of the characters [start, end).
Rect _span(DafPreparedPage p, int start, int end) =>
    p.boxesForRange(0, start, end).reduce((a, b) => a.expandToInclude(b));

void _expectX(DafPreparedPage p, int start, int end, double left, double right) {
  final r = _span(p, start, end);
  expect(r.left, closeTo(left, 0.02), reason: 'left of [$start, $end)');
  expect(r.right, closeTo(right, 0.02), reason: 'right of [$start, $end)');
}

/// Every character of the page is where its box says: a tap on it finds it, the caret stands at its edges and the
/// export has the same box.
void _expectConsistent(DafPreparedPage p) {
  for (final line in p.exportLayout().lines) {
    for (final run in line.runs) {
      for (final c in run.clusters) {
        if (c.rect.width < 0.5) continue;
        final reason = 'run ${run.run}, characters ${c.start}-${c.end}';
        final box = _span(p, c.start, c.end);
        final hit = p.hitTest(c.rect.center)!;
        expect((hit.element, hit.run, hit.isMark, hit.isOverText), (line.element, run.run, run.isMark, true));
        if (run.isMark) continue;
        expect(hit.offset, c.start, reason: reason);
        expect(box.left, closeTo(c.rect.left, 0.01), reason: reason);
        expect(box.right, closeTo(c.rect.right, 0.01), reason: reason);
        final before = p.caretRect(line.element, c.start)!;
        final after = p.caretRect(line.element, c.end, affinity: ui.TextAffinity.upstream)!;
        expect(before.left, closeTo(c.rect.right, 0.01), reason: reason);
        expect(after.left, closeTo(c.rect.left, 0.01), reason: reason);
        expect(before.top, closeTo(box.top, 0.01), reason: reason);
      }
    }
  }
}

/// The bounds of the ink inside [area].
Future<Rect?> _ink(WidgetTester tester, DafPreparedPage p, Rect area) async {
  final bytes = await pixels(tester, 1000, 1000, (c) => p.paintPage(c, Offset.zero & p.size));
  Rect? out;
  for (var y = area.top.floor(); y < area.bottom.ceil(); y++) {
    for (var x = area.left.floor(); x < area.right.ceil(); x++) {
      if (bytes[(y * 1000 + x) * 4] > 120) continue;
      final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
      out = out?.expandToInclude(pixel) ?? pixel;
    }
  }
  return out;
}

void main() {
  // measured only where the other layout tests are: on the Flutter version whose engine places placeholders so
  final skip = !fontsAvailable;

  group('format', () {
    test('values out of range, reserved names and malformed styles are refused', () {
      DafPage read(Object? styles) => _page(const [], {'runStyles': styles});
      for (final bad in <Object?>[
        <Object>[],
        {'s': 3},
        {'': <String, Object?>{}},
        for (final flag in ['b', 'lead', 'small', 'mk', 'cap', 'rashi', 'square', 'title', 'hang', 'chapter'])
          {flag: <String, Object?>{}},
        for (final value in <Map<String, Object?>>[
          {'font': ''},
          {'font': 1},
          {'size': 0},
          {'size': 21},
          {'size': '1'},
          {'rise': 21},
          {'rise': -21},
          {'sx': 0.2},
          {'sx': 5},
          {'track': -0.6},
          {'track': 6},
          {'gap': -2},
          {'gap': 6},
        ])
          {'s': value},
      ]) {
        expect(() => read(bad), throwsA(isA<DafFormatException>()), reason: '$bad');
      }
      final page = read({
        's': {'size': 1.5, 'later': true},
      });
      expect(page.runStyles['s'], const DafRunStyle(size: 1.5));
      expect(read(null).runStyles, isEmpty);
    });

    test('spaces has a width for each space, on a natural line that is not justified', () {
      const runs = [
        ['אב גד', _plain],
        [
          'ה ו',
          ['mk'],
        ],
        [' זח', _plain],
      ];
      DafPage read(Object? spaces, [Map<String, dynamic> more = const {}]) => _page([
        _line(runs, {'spaces': spaces, ...more}),
      ]);
      expect(read([0.3, 0]).elements.single.spaces, [0.3, 0]);
      expect(read(const <Object>[]).elements.single.spaces, isEmpty);
      for (final bad in <Object>[
        [0.3],
        [0.3, 0.3, 0.3],
        [0.3, -0.1],
        [0.3, 101],
        [0.3, 'a'],
        0.3,
      ]) {
        expect(() => read(bad), throwsA(isA<DafFormatException>()), reason: '$bad');
      }
      expect(() => read([0.3, 0.3], {'ta': 'justify'}), throwsA(isA<DafFormatException>()));
      expect(() => read([0.3, 0.3], {'natural': false}), throwsA(isA<DafFormatException>()));
      expect(
        () => _page(
          [
            {..._line(runs), 's': 0},
          ],
          {
            'styles': [
              {
                'spaces': [0.3, 0.3],
              },
            ],
          },
        ),
        throwsA(isA<DafFormatException>()),
      );
    });

    test('sx needs a natural line and may come from an element style', () {
      const runs = [
        ['אב', _plain],
      ];
      expect(
        () => _page([
          _line(runs, {'sx': 0.9, 'natural': false}),
        ]),
        throwsA(isA<DafFormatException>()),
      );
      expect(
        () => _page([
          _line(runs, {'sx': 0.1}),
        ]),
        throwsA(isA<DafFormatException>()),
      );
      final page = _page(
        [
          {..._line(runs), 's': 0},
        ],
        {
          'styles': [
            {'sx': 0.9},
          ],
        },
      );
      expect(page.elements.single.scaleX, 0.9);
    });

    test('a font only a run style names is reported when the host lacks it', () {
      final page = _page(const [], {
        'faces': {
          'a': {'font': 'Host'},
          'b': {'font': 'Gone'},
        },
        'runStyles': {
          'x': {'font': 'a'},
          'y': {'font': 'b'},
          'z': {'font': 'Absent'},
        },
      });
      expect(_style.missingFaces(page), {'Gone', 'Absent'});
    });
  });

  group('run styles', () {
    const runs = [
      ['אב', _plain],
      [
        ' גד',
        ['s'],
      ],
      ['הו', _plain],
    ];

    testWidgets('without values change nothing', (tester) async {
      final a = _styled(const {}, runs);
      final b = _prepare(
        _page([
          _line([
            for (final r in runs) [r[0], _plain],
          ]),
        ]),
      );
      final pa = await pixels(tester, 1000, 1000, (c) => a.paintPage(c, Offset.zero & a.size));
      final pb = await pixels(tester, 1000, 1000, (c) => b.paintPage(c, Offset.zero & b.size));
      expect(diffCount(pa, pb), 0);
      expect(a.heldParagraphCount, 1);
    }, skip: skip);

    testWidgets('size replaces the size of the other flags', (tester) async {
      final p = _styled(
        const {'size': 1.5},
        const [
          ['אב', _plain],
          [
            'גד',
            ['small', 's'],
          ],
          [
            'ה',
            ['b', 's'],
          ],
        ],
      );
      _expectX(p, 0, 2, 860, 900);
      _expectX(p, 2, 4, 800, 860);
      _expectX(p, 4, 5, 770, 800);
      expect(p.exportLayout().lines.single.runs.map((r) => r.fontWeight.value), [400, 400, 700]);
      _expectConsistent(p);
    }, skip: skip);

    testWidgets('font is drawn at regular weight, and a missing one leaves the font of the flags', (tester) async {
      final styles = {
        'runStyles': {
          'has': {'font': 'Host'},
          'lacks': {'font': 'Absent', 'size': 2},
        },
      };
      final page = _page([
        _line(const [
          [
            'א',
            ['b', 'has'],
          ],
          [
            'ב',
            ['b', 'lacks'],
          ],
        ]),
      ], styles);
      final runs = _prepare(page).exportLayout().lines.single.runs;
      expect([for (final r in runs) (r.fontWeight.value, r.fontSize)], [(400, 20), (700, 40)]);
    }, skip: skip);

    testWidgets('rise moves the run up or down, with its boxes', (tester) async {
      for (final rise in [0.5, -0.25]) {
        final p = _styled({'rise': rise}, runs);
        _expectX(p, 0, 2, 860, 900);
        _expectX(p, 2, 5, 800, 860);
        _expectX(p, 5, 7, 760, 800);
        expect(_span(p, 3, 5).top, closeTo(_span(p, 0, 2).top - 20 * rise, 0.02));
        final run = p.exportLayout().lines.single.runs[1];
        expect(run.isMark, isFalse);
        expect(run.rise, closeTo(20 * rise, 0.01));
        expect(run.baseline, closeTo(116 - 20 * rise, 0.01));
        _expectConsistent(p);
        final ink = (await _ink(tester, p, const Rect.fromLTRB(801, 60, 839, 160)))!;
        expect(ink.top, closeTo(100 - 20 * rise, 1));
        expect(ink.bottom, closeTo(116 - 20 * rise, 1)); // on the baseline
      }
    }, skip: skip);

    testWidgets('sx scales the letters and spaces of the run around its place', (tester) async {
      final p = _styled(const {'sx': 0.5}, runs);
      _expectX(p, 2, 3, 850, 860);
      _expectX(p, 3, 5, 830, 850);
      _expectX(p, 5, 7, 790, 830);
      expect(p.exportLayout().lines.single.runs.map((r) => r.scaleX), [1, 0.5, 1]);
      _expectConsistent(p);
      final ink = (await _ink(tester, p, const Rect.fromLTRB(700, 60, 950, 160)))!;
      // the glyph drawn for a missing letter leaves an eighth of an em at its sides
      expect(ink.left, closeTo(792.5, 1));
      expect(ink.right, closeTo(897.5, 1));
      final scaled = (await _ink(tester, p, const Rect.fromLTRB(830, 60, 850, 160)))!;
      expect(scaled.left, closeTo(831.25, 1));
      expect(scaled.right, closeTo(848.75, 1));
    }, skip: skip);

    testWidgets('track adds room before each letter, gap after the run', (tester) async {
      final p = _styled(
        const {'track': 0.1, 'gap': 0.25, 'size': 2},
        const [
          ['אב', _plain],
          [
            ':',
            ['s'],
          ],
          ['גד', _plain],
        ],
      );
      _expectX(p, 0, 2, 860, 900);
      _expectX(p, 2, 3, 816, 860); // 4 px of spacing and a letter of 40 px
      _expectX(p, 3, 5, 766, 806); // after a gap of 10 px
      final colon = p.exportLayout().lines.single.runs[1];
      expect(colon.letterSpacing, closeTo(4, 1e-9));
      expect(colon.clusters.single.spacing, closeTo(4, 1e-9));
      // a negative gap draws the next run closer
      final close = _styled(const {'gap': -0.5}, runs);
      _expectX(close, 2, 5, 800, 860);
      _expectX(close, 5, 7, 770, 810);
    }, skip: skip);

    testWidgets('track passes over letters with marks and characters without width', (tester) async {
      await tester.runAsync(loadFonts);
      for (final role in DafFontRole.values) {
        DafPreparedPage prepare(Map<String, Object?> style) => _prepare(
          _page(
            [
              _line([
                [
                  'בָּרָא אֱלֹהִים, \u2060שלום\uFB2A',
                  [role.name, 's'],
                ],
                [
                  'בָּב',
                  ['mk', role.name, 's'],
                ],
              ]),
            ],
            {
              'runStyles': {'s': style},
            },
          ),
          const DafStyle(),
        );
        for (final (own, scale) in [
          (const <String, Object?>{}, 1.0),
          (const <String, Object?>{'sx': 0.5, 'rise': 0.2}, 0.5),
        ]) {
          final p = prepare({...own, 'track': 0.3});
          final before = prepare(own).exportLayout().lines.single.runs, after = p.exportLayout().lines.single.runs;
          for (final (i, spaced) in ['א ים, שלום', 'ב'].indexed) {
            expect(after[i].clusters.where((c) => c.spacing != 0).map((c) => c.text).join(), spaced);
            for (final (k, c) in after[i].clusters.indexed) {
              final reason = '${role.name}, $own, run $i, character $k';
              if (c.spacing != 0) expect(c.spacing, closeTo(0.3 * after[i].emSize * scale, 1e-6), reason: reason);
              expect(c.rect.width - before[i].clusters[k].rect.width, closeTo(c.spacing, 0.02), reason: reason);
            }
          }
          _expectConsistent(p);
        }
      }
    }, skip: skip);

    testWidgets('a negative track keeps the line whole', (tester) async {
      await tester.runAsync(loadFonts);
      const runs = [
        ['אמר ', _plain],
        [
          'תנו רבנן \u2060\u2060\u2060 וי',
          ['s'],
        ],
        [' מאי', _plain],
      ];
      for (final style in [_style, const DafStyle()]) {
        for (final track in [-0.05, -0.2, -0.5]) {
          for (final own in const [
            <String, Object?>{},
            <String, Object?>{'rise': 0.1},
          ]) {
            for (final more in const [
              <String, dynamic>{},
              <String, dynamic>{'natural': false, 'dw': 60.0, 'ta': 'justify'},
              <String, dynamic>{
                'c': ['head'],
                'ta': 'center',
                'rows': [7],
              },
            ]) {
              final page = _page(
                [_line(runs, more)],
                {
                  'runStyles': {
                    's': {'track': track, ...own},
                  },
                },
              );
              for (final line in _prepare(page, style).exportLayout().lines) {
                for (final run in line.runs) {
                  for (final c in run.clusters) {
                    final reason = '$track $own $more, character ${c.start}';
                    expect(c.rect.top, lessThan(run.baseline), reason: reason);
                    expect(c.rect.bottom, greaterThan(run.baseline - 1), reason: reason);
                  }
                }
              }
            }
          }
        }
      }
      // the letters stand where their widths put them, also around the hidden word
      final p = _styled(const {'track': -0.05}, runs);
      _expectX(p, 0, 1, 880, 900);
      _expectX(p, 4, 5, 801, 820);
      _expectX(p, 12, 16, 668, 668);
      _expectConsistent(p);
    }, skip: skip);

    testWidgets('a mark raised or lowered far is painted in part and found', (tester) async {
      for (final rise in [5.0, -5.0]) {
        final p = _styled(
          {'rise': rise},
          const [
            ['אב', _plain],
            [
              'ג',
              ['mk', 's'],
            ],
          ],
          const {'t': 40.0},
        );
        final box = _span(p, 2, 3);
        expect(p.hitTest(box.center)?.isMark, isTrue);
        Future<int> inked(Rect? visible) async {
          final bytes = await pixels(tester, 1000, 1000, (c) => p.paintPage(c, Offset.zero & p.size, visible: visible));
          var n = 0;
          for (var y = box.top.floor(); y < box.bottom; y++) {
            for (var x = box.left.floor(); x < box.right; x++) {
              if (bytes[(y * 1000 + x) * 4] < 120) n++;
            }
          }
          return n;
        }

        final whole = await inked(null);
        expect(whole, greaterThan(20));
        expect(await inked(box.inflate(2)), whole);
      }
    }, skip: skip);

    testWidgets('a character drawn over the next one is found at its middle', (tester) async {
      for (final style in [
        {'gap': -0.5},
        {'gap': -0.9, 'rise': 0.6},
        {'gap': -1, 'rise': 1},
      ]) {
        final p = _styled(style, const [
          ['אב', _plain],
          [
            'גג',
            ['s'],
          ],
          ['דה', _plain],
        ]);
        for (var i = 0; i < 6; i++) {
          expect(p.hitTest(_span(p, i, i + 1).center)!.offset, i, reason: '$style, character $i');
        }
      }
    }, skip: skip);

    testWidgets('a gap stays between two runs, not at a row end', (tester) async {
      // the run is broken after its first word; its gap follows the second one
      final rows = _styled(
        const {'gap': 2},
        const [
          [
            'אב גד',
            ['s'],
          ],
          ['הו', _plain],
        ],
        const {
          'c': ['head'],
          'ta': 'center',
          'rows': [2],
        },
      );
      _expectX(rows, 0, 2, 580, 620);
      _expectX(rows, 3, 5, 620, 660);
      _expectX(rows, 5, 7, 540, 580);
      const last = [
        ['אב ', _plain],
        [
          'גד',
          ['s'],
        ],
      ];
      _expectX(_styled(const {'gap': 2}, last, const {'ta': 'center'}), 0, 5, 550, 650);
      _expectX(_styled(const {'gap': 2}, last, const {'ta': 'justify', 'dw': 60.0}), 0, 5, 300, 900);
      // nor before text the host hid
      _expectX(
        _styled(
          const {'gap': 2},
          const [
            ...last,
            ['\u2060\u2060', _plain],
          ],
          const {'ta': 'center'},
        ),
        0,
        5,
        550,
        650,
      );
    }, skip: skip);

    testWidgets('an underline is one straight bar, under the lowest run of the range', (tester) async {
      Rect bar(DafPreparedPage p, int start, int end) => p
          .decorationRects(
            DafDecoration(
              range: DafTextRange(0, start, end),
              color: const Color(0xFFFF0000),
              style: DafDecorationStyle.underline,
            ),
          )
          .single;
      // without a lowered run, the bar of a line without styles, also over the room a gap leaves
      final plain = bar(_styled(const {}, runs), 0, 7);
      expect(plain.top, closeTo(118.8, 0.01));
      for (final style in const [
        {'rise': 0.02},
        {'rise': 1.0},
        {'rise': 0.02, 'gap': 1},
      ]) {
        expect(bar(_styled(style, runs), 0, 7).top, closeTo(plain.top, 0.01), reason: '$style');
      }
      final spaced = bar(_styled(const {'rise': 0.02, 'gap': 1}, runs), 0, 7);
      expect(spaced.width, closeTo(plain.width + 20, 0.02));
      // a lowered run, slightly or much, lowers all of the bar and is not crossed
      for (final rise in [-0.02, -1.0]) {
        final p = _styled({'rise': rise}, runs);
        final all = bar(p, 0, 7);
        expect(all.top, closeTo(plain.top - 20 * rise, 0.01), reason: '$rise');
        expect([all.left, all.right], [closeTo(plain.left, 0.02), closeTo(plain.right, 0.02)]);
        expect(bar(p, 2, 5).top, closeTo(all.top, 0.01));
        expect(bar(p, 0, 2).top, closeTo(plain.top, 0.01), reason: 'the lowered run is not in the range');
      }
      // nor does a raised mark break it
      const marked = [
        ['אב', _plain],
        [
          'ג',
          ['mk', 's'],
        ],
        ['דה', _plain],
      ];
      expect(bar(_styled(const {'rise': 0.4}, marked), 0, 5).top, closeTo(plain.top, 0.01));
      // the baseline of the mark is 136
      expect(bar(_styled(const {'rise': -1}, marked), 0, 5).top, greaterThan(136));
    }, skip: skip);

    testWidgets('rise, gap and size of a mark replace the usual ones', (tester) async {
      const marked = [
        ['אב', _plain],
        [
          'ג',
          ['mk', 's'],
        ],
        ['דה', _plain],
      ];
      final usual = _styled(const {}, marked);
      _expectX(usual, 2, 3, 850, 860);
      _expectX(usual, 3, 5, 850 - 0.8 - 40, 850 - 0.8);
      expect(usual.exportLayout().lines.single.runs[1].rise, closeTo(8.5, 0.01));
      final p = _styled(const {'size': 0.8, 'rise': 0.3, 'gap': 0.5}, marked);
      _expectX(p, 2, 3, 844, 860);
      _expectX(p, 3, 5, 796, 836);
      expect(p.exportLayout().lines.single.runs[1].rise, closeTo(6, 0.01));
      for (final page in [usual, p]) {
        _expectConsistent(page);
        expect(page.hitTest(_span(page, 2, 3).center)!.isMark, isTrue);
      }
    }, skip: skip);

    testWidgets('the innermost style decides each value', (tester) async {
      final p = _prepare(
        _page(
          [
            _line(const [
              [
                'אב',
                ['outer', 'inner'],
              ],
            ]),
          ],
          {
            'runStyles': {
              'outer': {'size': 2, 'track': 0.5},
              'inner': {'size': 1.5},
            },
          },
        ),
      );
      _expectX(p, 0, 2, 900 - 2 * (30 + 15), 900);
    }, skip: skip);

    testWidgets('runs with a style of their own are justified, squeezed and tracked with their line', (tester) async {
      for (final width in [30.0, 10.0]) {
        final p = _styled(
          const {'sx': 0.5, 'rise': 0.1},
          const [
            ['אב גד', _plain],
            [
              ' הו זח',
              ['s'],
            ],
            [' טי', _plain],
          ],
          {'natural': false, 'dw': width, 'track': 0.05, 'ta': 'justify'},
        );
        _expectX(p, 0, 14, 900 - width * 10, 900);
        _expectConsistent(p);
      }
    }, skip: skip);

    testWidgets('the recorded drawing is the direct one', (tester) async {
      final p = _styled(const {'sx': 0.7, 'rise': 0.3, 'gap': 0.2}, runs, const {'sx': 1.2});
      final direct = await pixels(tester, 1000, 1000, (c) => p.paintPage(c, Offset.zero & p.size));
      p.prepareDrawing();
      final recorded = await pixels(tester, 1000, 1000, (c) => p.paintPage(c, Offset.zero & p.size));
      expect(p.lastPaintUsedRecording, isTrue);
      expect(diffCount(direct, recorded), 0);
    }, skip: skip);
  });

  group('spaces', () {
    const runs = [
      ['אב גד ', _plain],
      [
        'ה ו',
        ['mk'],
      ],
      ['זח טי', _plain],
    ];

    testWidgets('each space has the width listed for it, a mark aside', (tester) async {
      final p = _prepare(
        _page([
          _line(runs, {
            'spaces': [0.5, 0, 2.5],
          }),
        ]),
      );
      _expectX(p, 0, 2, 860, 900);
      _expectX(p, 2, 3, 850, 860);
      _expectX(p, 3, 5, 810, 850);
      _expectX(p, 6, 9, 780, 810); // the mark: three squares of 10 px
      _expectX(p, 9, 11, 780 - 0.8 - 40, 780 - 0.8);
      _expectX(p, 11, 12, 779.2 - 90, 779.2 - 40);
      _expectX(p, 12, 14, 649.2, 689.2);
      final line = p.exportLayout().lines.single;
      expect(line.wordSpacing, 0);
      expect(line.runs.last.clusters[2].spacing, closeTo(30, 0.01));
      _expectConsistent(p);
    }, skip: skip);

    testWidgets('a run with a scale of its own keeps the widths of its spaces', (tester) async {
      final p = _styled(
        const {'sx': 0.5, 'track': 0.2},
        const [
          [
            'אב גד',
            ['s'],
          ],
        ],
        const {
          'spaces': [1.5],
        },
      );
      _expectX(p, 0, 2, 876, 900); // two letters of 20 + 4 px at half their width
      _expectX(p, 2, 3, 846, 876);
      _expectX(p, 3, 5, 822, 846);
      _expectConsistent(p);
    }, skip: skip);

    testWidgets('the space a heading breaks at takes no width', (tester) async {
      final p = _prepare(
        _page([
          {
            ..._line([
              ['אב גד הו', _plain],
            ]),
            'c': ['head'],
            'ta': 'center',
            'rows': [5],
            'spaces': [0.5, 3],
          },
        ]),
      );
      expect(p.layout.items.single.rows.map((r) => r.contentW), [closeTo(90, 0.02), closeTo(40, 0.02)]);
      _expectX(p, 0, 5, 555, 645);
      _expectX(p, 6, 8, 580, 620);
    }, skip: skip);

    testWidgets('are ignored after the host changed the number of words', (tester) async {
      final page = _page([
        _line(
          const [
            ['אב גד', _plain],
          ],
          {
            'spaces': [3],
          },
        ),
      ]);
      DafPage replaced(String text) => page.copyWith(
        elements: [
          page.elements.single.copyWith(runs: [DafRun(text, const [])]),
        ],
      );
      _expectX(_prepare(replaced('אבג דה')), 0, 6, 900 - 5 * 20 - 60, 900);
      _expectX(_prepare(replaced('א ב ג')), 0, 5, 800, 900);
    }, skip: skip);
  });

  group('sx of a natural line', () {
    testWidgets('scales it from its aligned edge', (tester) async {
      const runs = [
        ['אב', _plain],
        [
          'ג',
          ['mk'],
        ],
        [' דה', _plain],
      ];
      const natural = 40 + 10.8 + 60; // two letters, a mark with its room, a space and two letters
      for (final (ta, right) in [('right', 900.0), ('left', 300 + natural / 2), ('center', 600 + natural / 4)]) {
        final p = _prepare(
          _page([
            _line(runs, {
              'sx': 0.5,
              'ta': ta,
              'spaces': [1],
            }),
          ]),
        );
        _expectX(p, 0, 6, right - natural / 2, right);
        expect(p.elementRect(0), rectMoreOrLessEquals(const Rect.fromLTWH(300, 100, 600, 20), epsilon: 0.01));
        expect(p.layout.overflow, isEmpty);
        _expectConsistent(p);
      }
    }, skip: skip);

    testWidgets('a justified line and heading still fill their place', (tester) async {
      for (final c in ['line', 'head']) {
        final p = _prepare(
          _page([
            _line(
              const [
                ['אב גד הו', _plain],
              ],
              {
                'c': [c],
                'sx': 1.5,
                'ta': 'justify',
                'dw': 60.0,
              },
            ),
          ]),
        );
        _expectX(p, 0, 8, 300, 900);
        _expectX(p, 0, 2, 840, 900);
      }
    }, skip: skip);

    testWidgets('an overflow is reported at the scaled width', (tester) async {
      DafLayout decide(double sx) => DafLayout.decide(
        _page([
          _line(
            const [
              ['אבגדהוזחטי', _plain],
            ],
            {'sx': sx, 'w': 15.0},
          ),
        ]),
        style: _style,
      );
      expect(decide(0.7).overflowLines, isEmpty);
      final line = decide(1.5).overflowLines.single;
      expect(line.width, closeTo(300, 0.1));
      expect(line.target, closeTo(150, 0.1));
    }, skip: skip);
  });

  group('text and cache', () {
    final page = _page(
      [
        _line(
          const [
            [
              'ראשונה',
              ['s'],
              [0, 0, 1],
            ],
            [' ', _plain],
            [
              'א',
              ['mk', 's'],
            ],
            [
              'שנייה גם',
              _plain,
              [0, 1, 2],
            ],
          ],
          {
            'si': 'g',
            'so': 0,
            'sx': 0.9,
            'spaces': [0.2, 0.7],
          },
        ),
      ],
      {
        'faces': {
          'f': {'font': 'Host', 'size': 0.9},
        },
        'runStyles': {
          's': {'font': 'f', 'size': 0.8, 'rise': 0.2, 'sx': 1.1, 'gap': 0.1},
        },
        'srcs': [
          {'ref': 'ספר א ב', 'title': 'ספר', 'lineIndex': 1},
        ],
      },
    );

    testWidgets('selecting, copying and finding a source work across styled runs', (tester) async {
      final c = DafSelectionController(length: 1, loader: (_) async => page);
      addTearDown(c.dispose);
      c.register(0, page);
      final p = _prepare(page);
      final from = p.hitTest(_span(p, 0, 1).center)!, to = p.hitTest(_span(p, 10, 11).center)!;
      expect((from.offset, from.sourceWord, to.offset, to.sourceWord), (0, 0, 10, 1));
      c.selectWordAt(0, from.element, from.offset);
      expect(await c.selectedText(), 'ראשונה');
      c.selectLineAt(0, 0);
      expect(await c.selectedText(), 'ראשונה שנייה גם');
      expect(await c.selectedText(includeMarks: true), 'ראשונה אשנייה גם');
      _expectConsistent(p);
    }, skip: skip);

    testWidgets('a color change keeps the layout; losing the font of a run style lays the page out again', (
      tester,
    ) async {
      final cache = DafPageCache(length: 1, loader: (_) async => page, radius: 0, recordDrawing: false, style: _style);
      addTearDown(cache.dispose);
      Future<DafPreparedPage> get([DafStyle? style]) async => (await tester.runAsync(() {
        if (style != null) cache.style = style;
        cache.focus(0);
        return cache.get(0);
      }))!;
      final before = await get();
      final dark = await get(_style.copyWith(ink: const Color(0xFFEEEEEE), paper: const Color(0xFF111111)));
      expect(dark.layout, same(before.layout));
      expect(dark.boxesForRange(0, 0, 16), before.boxesForRange(0, 0, 16));
      final without = await get(_style.copyWith(faces: const {}));
      expect(without.layout, isNot(same(before.layout)));
      expect(without.exportLayout().lines.single.runs.first.fontSize, 16);
      await tester.pump();
    }, skip: skip);

    testWidgets('disposing frees the paragraphs of the styled runs', (tester) async {
      final p = DafPreparedPage.prepare(page, style: _style);
      expect(p.heldParagraphCount, 3); // the line, the first word and the mark
      p.dispose();
      expect(p.heldParagraphCount, 0);
      expect(p.layout.items.expand((it) => it.rows).any((ItemRow r) => r.hasMeasured), isFalse);
    }, skip: skip);
  });
}
