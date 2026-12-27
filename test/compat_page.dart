// The page the compatibility tests lay out and paint, next to the fixtures.

import 'package:tzurat_hadaf/tzurat_hadaf.dart';

/// Marks of every kind, natural lines and headings with gaps and rows, tracking, stretching and squeezing.
DafPage compatPage() {
  Map<String, dynamic> line(double top, List<Object?> runs, [Map<String, dynamic> more = const {}]) => {
    'c': ['line', 'g'],
    'r': 10.0,
    't': top,
    'w': 60.0,
    'h': 2.0,
    'dw': 60.0,
    'fs': 2.0,
    'runs': runs,
    ...more,
  };
  const plain = <String>[];
  const text = [
    ['תנו רבנן ', plain],
    [
      'א',
      ['mk'],
    ],
    [
      'ראשונה',
      ['b'],
    ],
    [' שנייה גם שלש ', plain],
    [
      'רביעית',
      ['small', 'rashi'],
    ],
    [' חמשי', plain],
  ];
  const marks = [
    [
      'א',
      ['mk', 'hang'],
    ],
    [
      'ב',
      ['mk', 'hang'],
    ],
    ['ראשונה', plain],
  ];
  return DafPage.fromJson({
    'v': 1,
    'tract': 'T',
    'page': 'P',
    'w': 1000,
    'h': 1000,
    'boldEm': 1.3,
    'leadEm': 1.8,
    'track': 0.04,
    'stretch': 1.05,
    'els': [
      line(5, text),
      line(10, text, {
        'c': ['line', 'r'],
        'dw': 30.0,
      }),
      line(15, text, {'natural': true}),
      line(20, text, {
        'natural': true,
        'ta': 'justify',
        'gaps': [8, 16],
      }),
      line(25, text, {'natural': true, 'ta': 'justify'}),
      line(30, text, {'track': 0.3}),
      line(35, text, {'ta': 'center'}),
      line(40, text, {'ta': 'left', 'natural': true}),
      line(45, marks, {
        'c': ['header'],
        'bw': 1.0,
        'h': 8.0,
      }),
      line(56, marks, {
        'c': ['line', 'g', 'dropword'],
        'jc': 'flex-start',
        'h': 4.0,
      }),
      line(
        62,
        [
          ['הדרן עלך ראשונה', plain],
        ],
        {
          'c': ['head'],
          'natural': true,
          'ta': 'justify',
          'rows': [8],
        },
      ),
      {
        'c': ['rule'],
        'r': 10,
        't': 75,
        'w': 30,
        'h': 0.2,
        'runs': <Object>[],
      },
    ],
  });
}
