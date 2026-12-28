import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/cantonese/jyutping.dart';

void main() {
  String shown(String text, {bool raised = false}) =>
      [for (final part in Jyutping.parts(text, raised: raised)) part.text]
          .join();
  List<int> tones(String text) => [
    for (final part in Jyutping.parts(text)) ?part.tone,
  ];

  test('splits syllables, each with its tone', () {
    expect(Jyutping.parts('hok6 saang1'), [
      (text: 'hok6', tone: 6),
      (text: ' ', tone: null),
      (text: 'saang1', tone: 1),
    ]);
    expect(tones('m4goi1'), [4, 1]);
    expect(tones('ng5 gwong2 jyut6 Hoeng1'), [5, 2, 6, 1]);
  });

  test('raises tone numbers', () {
    expect(shown('hok6 saang1', raised: true), 'hok⁶ saang¹');
    expect(shown('nei5hou2 / lei5hou2', raised: true), 'nei⁵hou² / lei⁵hou²');
    expect(shown('hok6 saang1'), 'hok6 saang1');
  });

  test('a changed tone counts as the one said', () {
    expect(tones('joeng4-2'), [2]);
    expect(shown('joeng4-2', raised: true), 'joeng⁴⁻²');
  });

  test('what is no Jyutping is left as it is', () {
    for (final text in ['MP3', 'hok', 'saang12', '學生']) {
      expect(shown(text, raised: true), text);
      expect(tones(text), isEmpty);
    }
  });
}
