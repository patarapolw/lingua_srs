import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/korean_pronunciation_service.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/mandarin/tone_colors.dart';
import 'package:lingua_srs/languages/reading_style.dart';
import 'package:material_ui/material_ui.dart';

/// The example readings in docs/features/languages.md are what the app
/// shows, in the colours it shows them in.
void main() {
  String read(String path) =>
      File(path).readAsStringSync().replaceAll('\r\n', '\n');
  final page = read('docs/features/languages.md');

  /// The cells of each row of the table whose header starts with [header].
  List<List<String>> table(String header) {
    final lines = page.split('\n');
    final start = lines.indexWhere((line) => line.startsWith(header));
    expect(start, isNonNegative, reason: 'no table $header');
    return [
      for (final line in lines.skip(start + 2).takeWhile((l) => l.isNotEmpty))
        [
          for (final cell in line.substring(1, line.length - 1).split('|'))
            cell.trim(),
        ],
    ];
  }

  final span = RegExp(r'<span class="tone-(\w+)">(.*?)</span>');
  const mandarin = ['red', 'green', 'blue', 'purple', 'gray'];
  const cantonese = ['red', 'green', 'blue', 'purple', 'gold', 'teal'];
  const raised = {'1': '¹', '6': '⁶'};
  String plain(String html) => html
      .replaceAllMapped(
        RegExp(r'<sup>(\d)</sup>'),
        (match) => raised[match[1]]!,
      )
      .replaceAll(RegExp('<[^>]*>'), '');

  /// Expects [cell]'s coloured syllables to be [reading]'s in [style].
  void expectColored(
    String cell,
    String reading,
    String language, {
    bool otherTones = false,
  }) {
    final names = language == 'yue' ? cantonese : mandarin;
    final parts = LanguageSupport.of(language).readingParts(
      reading,
      language,
      ReadingStyle(otherTones: otherTones, toneColors: true),
    );
    expect(
      [for (final match in span.allMatches(cell)) (plain(match[2]!), match[1])],
      [
        for (final part in parts)
          if (part.tone case final tone?) (part.text, names[tone - 1]),
      ],
    );
  }

  test('tones written each way, without and with colours', () {
    final rows = table('| Tones | Without colors |');
    expect(
      [for (final row in rows) row[0]],
      ['Pinyin marks', 'Pinyin numbers', 'Jyutping, plain', 'Jyutping, raised'],
    );
    for (final [tones, uncolored, colored] in rows) {
      final yue = tones.startsWith('Jyutping');
      expect(plain(colored), plain(uncolored));
      expectColored(
        colored,
        yue ? 'hok6 saang1' : 'xuésheng',
        yue ? 'yue' : 'zh-CN',
        otherTones: tones.endsWith('numbers') || tones.endsWith('raised'),
      );
    }
  });

  test('the colour of each tone', () {
    final rows = table('| Tone | Pinyin | Jyutping |');
    expect(rows, hasLength(6));
    for (final (i, row) in rows.indexed) {
      final [tone, pinyin, jyutping] = row;
      expect(tone, '${i + 1}');
      expect(jyutping, endsWith(', ${cantonese[i]}'));
      expectColored(jyutping, plain(jyutping).split(' ').first, 'yue');
      expect(span.firstMatch(jyutping)![1], cantonese[i]);
      if (i == 5) {
        expect(pinyin, isEmpty);
        continue;
      }
      expect(pinyin, contains(', ${mandarin[i]}'));
      expectColored(pinyin, plain(pinyin).split(' ').first, 'zh-CN');
      expect(span.firstMatch(pinyin)![1], mandarin[i]);
    }
  });

  test('the website has the colours of the app', () {
    final scss = {
      for (final match in RegExp(
        r'^  (\w+): \(#(\w{6}), #(\w{6})\),$',
        multiLine: true,
      ).allMatches(read('docs/_sass/custom/custom.scss')))
        match[1]!: [match[2], match[3]],
    };
    String hex(Color color) =>
        color.toARGB32().toRadixString(16).substring(2).toLowerCase();
    expect(scss, {
      for (final (names, colors) in [
        (mandarin, ToneColors.mandarin),
        (cantonese, ToneColors.cantonese),
      ])
        for (final (i, name) in names.indexed)
          name: [hex(colors[i].light), hex(colors[i].dark)],
    });
  });

  test('Korean pronunciation cues', () {
    final rows = table('| Korean | RR and IPA |');
    expect(rows, isNotEmpty);
    for (final [korean, cues, _] in rows) {
      final rr = KoreanPronunciationService.romanize(korean);
      expect(cues, '$rr [${KoreanPronunciationService.toIpa(korean)}]');
    }
  });
}
