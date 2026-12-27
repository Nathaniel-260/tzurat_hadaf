// Pages without the keys of 0.13.0 are laid out as renderer 0.12.1 laid them out. Its layout is kept in
// compat_layout_0.12.1.json, in the test font, so that it does not depend on the host's fonts.
//
// It was recorded on macOS. On Linux the engine cuts the size of the font down to a multiple of 1/64 px, so there a
// line may be off by as much per character.
//
// To record it again, copy this file and compat_page.dart into a checkout of v0.12.1 and run the test there with
// TZURAT_RECORD_LAYOUT=1.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tzurat_hadaf/tzurat_hadaf.dart';

import 'compat_page.dart';
import 'helpers.dart';

/// Every glyph of the test font is a square; at half the size the lines are about as wide as in a real font.
const _style = DafStyle(
  fonts: DafFonts(
    square: 'Ahem',
    rashi: 'Ahem',
    title: 'Ahem',
    fallback: [],
    squareSizeAdjust: 0.5,
    rashiSizeAdjust: 0.45,
    titleSizeAdjust: 0.5,
    squareBaseline: 0.8,
    rashiBaseline: 0.8,
    titleBaseline: 0.8,
  ),
);

/// What is drawn of [page], a list per line: its element, scale, word spacing and tracking, then the size,
/// baseline, left and right of each run. With each line, the number of its characters.
List<(int, List<num>)> _record(DafPage page) {
  final prepared = DafPreparedPage.prepare(page, style: _style);
  num round(double v) => num.parse(v.toStringAsFixed(3));
  final lines = [
    for (final line in prepared.exportLayout().lines)
      (
        line.runs.fold(0, (n, run) => n + run.text.length),
        [
          line.element,
          round(line.scaleX),
          round(line.wordSpacing),
          round(line.track),
          for (final run in line.runs)
            if (run.clusters.isNotEmpty) ...[
              round(run.fontSize),
              round(run.baseline),
              round(run.clusters.map((c) => c.rect.left).reduce((a, b) => a < b ? a : b)),
              round(run.clusters.map((c) => c.rect.right).reduce((a, b) => a > b ? a : b)),
            ],
        ],
      ),
  ];
  prepared.dispose();
  return lines;
}

void main() {
  final file = File('$pkgDir/test/compat_layout_0.12.1.json');
  final pages = {'synthetic': compatPage, for (final stem in fixtureStems()) stem: () => fixture(stem)};

  if (Platform.environment['TZURAT_RECORD_LAYOUT'] == '1') {
    testWidgets('record', (tester) async {
      final lines = [
        for (final MapEntry(:key, :value) in pages.entries)
          '${jsonEncode(key)}: [\n${_record(value()).map((line) => jsonEncode(line.$2)).join(',\n')}\n]',
      ];
      file.writeAsStringSync('{\n${lines.join(',\n')}\n}\n');
    });
    return;
  }

  final recorded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  test('every page is recorded', () => expect(recorded.keys, unorderedEquals(pages.keys)));
  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name: laid out as in 0.12.1', (tester) async {
      final before = (recorded[name] as List).cast<List<dynamic>>();
      final now = _record(page());
      expect(now.length, before.length);
      for (final (i, (characters, line)) in now.indexed) {
        final off = Platform.isMacOS ? 0.01 : 0.01 + characters / 64;
        expect(line, [for (final v in before[i]) closeTo(v as num, off)], reason: 'line $i');
      }
    }, skip: !fontsAvailable);
  }
}
