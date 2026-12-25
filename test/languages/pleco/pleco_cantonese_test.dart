import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/pleco/pleco_flashcards.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// Pleco cards with a Cantonese reading (#12). The format is a real
/// export's; the definitions are made up.
void main() {
  /// A card. [cantonese] is its `<cantopron>`, or null for none, and [entry]
  /// its dictionary entry, or null for a card of the person's own.
  String card(
    String sc,
    String tc,
    String pinyin,
    String? cantonese, {
    String type = 'yyjp',
    int? entry,
    bool reviewed = false,
  }) =>
      '<card language="chinese"><entry>'
      '<headword charset="sc">$sc</headword>'
      '<headword charset="tc">$tc</headword>'
      '<pron type="hypy" tones="numbers">$pinyin</pron>'
      '${cantonese == null ? '' : '<cantopron type="$type" tones="numbers">$cantonese</cantopron>'}'
      '<defn>noun made-up meaning</defn></entry>'
      '${entry == null ? '' : '<dictref dictid="PCCC" entryid="$entry"/>'}'
      '${reviewed ? '<scoreinfo score="400" difficulty="100" history="5" reviewed="1" firstreviewedtime="1790000000" lastreviewedtime="1790000000"/>' : ''}'
      '</card>';
  String export(List<String> cards) =>
      '<plecoflash formatversion="2"><cards>${cards.join()}</cards>'
      '</plecoflash>';

  final xml = export([
    card('学校', '學校', 'xue2xiao4', 'hok6 haau6', entry: 1, reviewed: true),
    card('去街', '去街', 'qu4 jie1', 'heoi3 gaai1'),
    card('老师', '老師', 'lao3shi1', null, entry: 2, reviewed: true),
  ]);
  const text =
      '学校[學校]\txue2xiao4{hok6 haau6}\tnoun made-up meaning\n'
      '去街[去街]\tqu4 jie1{heoi3 gaai1}\tnoun made-up meaning\n'
      '老师[老師]\tlao3shi1\tnoun made-up meaning\n';

  Lesson lessonOf(PlecoLessonFile file) =>
      YamlParserService.parseLessonYaml(file.contents).lesson;

  test('for Cantonese, a word is the traditional headword read in Jyutping, '
      'and cards without a Cantonese reading are left out', () {
    // Every way of writing Cantonese is one language.
    for (final language in ['yue', 'zh-HK', 'zh-MO']) {
      for (final fromText in [false, true]) {
        int? leftOut;
        final file =
            (fromText
                    ? PlecoFlashcards.readText(
                        text,
                        language: language,
                        onLeftOut: (count) => leftOut = count,
                      )
                    : PlecoFlashcards.read(
                        xml,
                        language: language,
                        onLeftOut: (count) => leftOut = count,
                      ))
                .single;
        final reason = '$language, ${fromText ? 'text' : 'XML'}';

        expect(leftOut, 1, reason: reason);
        expect(file.path, 'Pleco (Cantonese)/Uncategorized.md');
        final lesson = lessonOf(file);
        expect(lesson.languageKey, 'yue', reason: reason);
        expect(
          lesson.vocabularies.map(
            (word) =>
                (word.targetWord, word.reading, word.pinyin, word.simplified),
          ),
          [
            ('學校', 'hok6 haau6', 'xuéxiào', '学校'),
            ('去街', 'heoi3 gaai1', 'qù jiē', ''),
          ],
          reason: reason,
        );
      }
    }
  });

  test(
    'a Cantonese word has an id and progress apart from the Mandarin one',
    () {
      final cantonese = PlecoFlashcards.read(xml, language: 'yue').single;
      final mandarin = PlecoFlashcards.read(xml, language: 'zh-CN').single;

      expect(lessonOf(cantonese).vocabularies.map((word) => word.id), [
        'pleco-yue-PCCC-1',
        'pleco-yue-去街-heoi3 gaai1',
      ]);
      expect(cantonese.reviews.map((review) => review.vocabId), [
        'pleco-yue-PCCC-1',
      ]);
      expect(mandarin.reviews.map((review) => review.vocabId), [
        'pleco-PCCC-1',
        'pleco-PCCC-2',
      ]);
    },
  );

  test('for Mandarin, every card is imported as before, with its Jyutping '
      'beside the pinyin', () {
    final without = export([
      card('学校', '學校', 'xue2xiao4', null, entry: 1),
      card('去街', '去街', 'qu4 jie1', null),
      card('老师', '老師', 'lao3shi1', null, entry: 2),
    ]);
    for (final language in ['zh-CN', 'zh-TW', null]) {
      var leftOut = 0;
      final words = lessonOf(
        PlecoFlashcards.read(
          xml,
          language: language,
          onLeftOut: (count) => leftOut += count,
        ).single,
      ).vocabularies;
      expect(leftOut, 0);
      expect(words.map((word) => (word.reading, word.jyutping)), [
        ('xuéxiào', 'hok6 haau6'),
        ('qù jiē', 'heoi3 gaai1'),
        ('lǎoshī', ''),
      ]);
      // The same words as before Pleco had their Cantonese.
      expect(
        words.map((word) => word.id),
        lessonOf(PlecoFlashcards.read(without, language: language).single)
            .vocabularies
            .map((word) => word.id),
      );
    }
  });

  test('a reading Pleco does not say is Jyutping is not read as one', () {
    // Pleco's manual says its XML will probably change.
    final other = export([card('佢', '佢', 'qu2', 'keui5', type: 'yale')]);
    var leftOut = 0;
    expect(
      PlecoFlashcards.read(
        other,
        language: 'yue',
        onLeftOut: (count) => leftOut += count,
      ),
      isEmpty,
    );
    expect(leftOut, 1);
    final word = lessonOf(PlecoFlashcards.read(other).single)
        .vocabularies
        .single;
    expect((word.reading, word.jyutping), ('qú', ''));
  });

  test('Import from lists both exports for Cantonese, and Wiktionary', () {
    for (final language in ['yue', 'zh-HK']) {
      expect(
        LanguageSupport.of(language)
            .importFormats(language)
            .map((format) => format.app),
        ['Pleco', 'Pleco', 'Wiktionary'],
      );
    }
  });
}
