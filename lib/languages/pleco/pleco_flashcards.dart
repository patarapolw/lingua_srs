import 'dart:convert';
import 'dart:math';

import 'package:xml/xml.dart';

import '../../models/srs_card.dart';
import '../../services/lesson/dictionary_lessons.dart';
import '../../services/study/imported_review.dart';
import '../mandarin/pinyin.dart';
import 'pleco_places.dart';
import 'pleco_text.dart';
import 'pleco_variety.dart';
import 'pleco_word_use.dart';

/// Reads a Pleco flashcard export (the XML Pleco's *Export Cards* writes,
/// `<plecoflash>`, or its text, [PlecoText]) as lesson files: one lesson per Pleco category, in parts
/// of [PlecoFlashcards.partSize] cards for a big one, with each card's
/// review history to put on its word's card (#209).
abstract final class PlecoFlashcards {
  /// How many cards a lesson holds at most. A category with more is split
  /// into parts, the words the export uses most first ([PlecoWordUse]):
  /// Pleco's own order is mostly alphabetical. A category imported before
  /// keeps its words where they are ([PlecoPlaces]), and a card added to it
  /// later goes into the last part.
  static const partSize = DictionaryLessons.partSize;

  /// Hashed with each lesson made from an export, and changed when importing
  /// one does more than before, so the lessons of an export imported before
  /// are offered again: picking the same export once more brings the
  /// change to them. `cards-412` sets up their words' cards from the export
  /// (#412); `log-426` adds Pleco's reviews to the review log, and
  /// `order-426` reads their grades newest first (#426), so cards set up
  /// from the grades the wrong way round are set up again.
  static const importVersion = 'cards-412;log-426;order-426;';

  /// Whether [text] is a Pleco flashcard export.
  static bool isExport(String text) =>
      text.contains('<plecoflash') && text.contains('</plecoflash>');

  /// The lesson files of the export [xmlText], in the order of its
  /// categories as they first come up, then the cards in no category.
  ///
  /// [language] is the one lessons are imported in, which says what the
  /// cards become ([PlecoVariety.of]). For Cantonese, the cards without a
  /// Cantonese reading are left out, and [onLeftOut] is told how many.
  /// [places] is where the words imported before are.
  ///
  /// Throws a [FormatException] when it is not a Pleco export.
  static List<PlecoLessonFile> read(
    String xmlText, {
    String? language,
    void Function(int count)? onLeftOut,
    PlecoPlaces places = PlecoPlaces.none,
  }) {
    final variety = PlecoVariety.of(language);
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xmlText);
    } on XmlException catch (error) {
      throw FormatException('Not a Pleco flashcard export: ${error.message}');
    }
    final root = document.rootElement;
    if (root.name.local != 'plecoflash') {
      throw const FormatException('Not a Pleco flashcard export.');
    }
    return _lessons(
      [
        for (final element in root.findAllElements('card'))
          ?PlecoCard.fromXml(element, variety: variety),
      ],
      variety,
      onLeftOut,
      places,
    );
  }

  /// The lesson files of the text export [text] ([PlecoText]): the lessons
  /// [read] makes of the XML of the same cards, without their progress, and
  /// with other ids. [language], [onLeftOut] and [places] are as for [read].
  static List<PlecoLessonFile> readText(
    String text, {
    String? language,
    void Function(int count)? onLeftOut,
    PlecoPlaces places = PlecoPlaces.none,
  }) {
    final variety = PlecoVariety.of(language);
    // Two cards can be one word with two definitions, from two dictionaries.
    final ids = <String, int>{};
    return _lessons(
      [
        for (final card in PlecoText.cards(text))
          () {
            final id = PlecoCard.wordId(
              simplified: card.simplified,
              traditional: card.traditional,
              pron: card.pinyin,
              jyutping: card.jyutping,
              variety: variety,
            );
            final count = ids[id] = (ids[id] ?? 0) + 1;
            return PlecoCard.read(
              simplified: card.simplified,
              traditional: card.traditional,
              pron: card.pinyin,
              jyutping: card.jyutping,
              rawDefinition: PlecoDefinition.withLineBreaks(card.definition),
              id: count == 1 ? id : '$id-$count',
              categories: card.categories,
              variety: variety,
            );
          }(),
      ],
      variety,
      onLeftOut,
      places,
    );
  }

  static List<PlecoLessonFile> _lessons(
    List<PlecoCard> all,
    PlecoVariety variety,
    void Function(int count)? onLeftOut,
    PlecoPlaces places,
  ) {
    final cards = variety == PlecoVariety.cantonese
        ? all.where((card) => card.jyutping.isNotEmpty).toList()
        : all;
    onLeftOut?.call(all.length - cards.length);
    final byCategory = <String, List<PlecoCard>>{};
    final uncategorized = <PlecoCard>[];
    for (final card in cards) {
      if (card.categories.isEmpty) uncategorized.add(card);
      for (final category in card.categories) {
        byCategory.putIfAbsent(category, () => []).add(card);
      }
    }
    // Counted over the whole export, also in the cards left out.
    final use = PlecoWordUse(all);
    return [
      for (final entry in byCategory.entries)
        ..._lessonFiles(
          entry.key.split('/'),
          entry.value,
          variety,
          use,
          places,
        ),
      if (uncategorized.isNotEmpty)
        ..._lessonFiles(
          const ['Uncategorized'],
          uncategorized,
          variety,
          use,
          places,
        ),
    ];
  }

  /// The lessons of the category at [path] (`HSK 3.0 (2026)`, `Level 7-9`),
  /// holding [cards].
  static List<PlecoLessonFile> _lessonFiles(
    List<String> path,
    List<PlecoCard> cards,
    PlecoVariety variety,
    PlecoWordUse use,
    PlecoPlaces places,
  ) {
    final parts = [
      for (final part in path)
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final name = parts.isEmpty ? 'Uncategorized' : parts.last;
    final parents = [variety.folder, ...parts.take(max(0, parts.length - 1))];
    final folders = [variety.folder, ...parts];
    PlecoLessonFile whole(List<PlecoCard> cards) => _lessonFile(
      folders: parents,
      fileName: name,
      title: name,
      cards: cards,
      variety: variety,
    );
    PlecoLessonFile part(
      String fileName,
      int first,
      int last,
      List<PlecoCard> cards,
    ) => _lessonFile(
      folders: folders,
      fileName: fileName,
      title: '$name ($first–$last)',
      cards: cards,
      variety: variety,
    );
    final width = max(3, '${cards.length}'.length);
    String range(int first, int last) =>
        '${'$first'.padLeft(width, '0')}-${'$last'.padLeft(width, '0')}';
    // [cards] in new parts, numbered from [first].
    List<PlecoLessonFile> split(List<PlecoCard> cards, {int first = 1}) => [
      for (var start = 0; start < cards.length; start += partSize)
        () {
          final end = min(start + partSize, cards.length);
          final from = first + start, to = first + end - 1;
          return part(range(from, to), from, to, cards.sublist(start, end));
        }(),
    ];

    final folder = folders.map(_safeSegment).join('/');
    // The import puts each word of a regrouped folder where it is now,
    // whatever part it comes in: Pleco's order leaves the parts as they were.
    if (places.isRegrouped(folder)) {
      return cards.length <= partSize ? [whole(cards)] : split(cards);
    }
    final savedParts = places.partsOf(folder);
    final savedWhole = places.lessonAt(
      [...parents.map(_safeSegment), '${_safeSegment(name)}.md'].join('/'),
    );
    if (savedParts.isEmpty && cards.length <= partSize) return [whole(cards)];
    if (savedParts.isEmpty && savedWhole == null) {
      return split(use.commonFirst(cards));
    }

    // Imported before: each word stays in the lessons it is in, in their
    // order, and the others go after them.
    final saved = [?savedWhole, for (final part in savedParts) part.lesson];
    final (:held, :added) = PlecoPlaces.place(cards, saved);
    final fresh = use.commonFirst(added);
    // The last lesson takes as many as it has room for. Two cards merged
    // into one word still count as two, as when they were numbered.
    final size = max(saved.last.words.length, held.last.length);
    final room = max(0, partSize - size);
    final filling = fresh.take(room).toList();
    held.last.addAll(filling);
    final grown = min(partSize, size + filling.length);
    final files = <PlecoLessonFile>[];
    if (savedWhole != null && held.first.isNotEmpty) {
      files.add(whole(held.first));
    }
    final before = savedWhole == null ? 0 : 1;
    for (final (index, saved) in savedParts.indexed) {
      final cards = held[index + before];
      if (cards.isEmpty) continue;
      final last = index == savedParts.length - 1
          // Named for its words, more than when its file was named.
          ? saved.first + grown - 1
          : saved.first < savedParts.last.first
          ? saved.first + partSize - 1
          : saved.last;
      files.add(part(saved.fileName, saved.first, last, cards));
    }
    return [
      ...files,
      ...split(
        fresh.skip(room).toList(),
        first: (savedParts.lastOrNull?.first ?? 1) + partSize,
      ),
    ];
  }

  /// A lesson of [cards], titled [title]. It has no text: the words are
  /// all it brings (View Vocabulary lists them), and a lesson *Regroup
  /// words* makes has none either.
  static PlecoLessonFile _lessonFile({
    required List<String> folders,
    required String fileName,
    required String title,
    required List<PlecoCard> cards,
    required PlecoVariety variety,
  }) {
    final vocabulary = <String, List<Map<String, Object>>>{};
    for (final card in cards) {
      vocabulary.putIfAbsent(card.section, () => []).add(card.toYaml());
    }
    final frontMatter = const JsonEncoder.withIndent('  ').convert({
      'title': title,
      'target': variety.target,
      // Pleco's definitions are in English.
      'meaning': 'en',
      'vocabulary': vocabulary,
    });
    final reviews = [for (final card in cards) ?card.review];
    return PlecoLessonFile(
      path: [
        ...folders.map(_safeSegment),
        '${_safeSegment(fileName)}.md',
      ].join('/'),
      folders: folders,
      contents: '---\n$frontMatter\n---\n',
      reviews: reviews,
    );
  }

  /// [value] as a file or folder name: characters no file name can hold
  /// made `_`.
  static String _safeSegment(String value) =>
      value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
}

/// A lesson made from Pleco cards: its virtual [path]
/// (`Pleco/HSK 3.0 (2026)/Level 7-9/0001-0100.md`), the app [folders] it
/// goes in, as named in Pleco, its Markdown [contents], and the review
/// history of its cards.
class PlecoLessonFile {
  final String path;
  final List<String> folders;
  final String contents;
  final List<ImportedReview> reviews;

  const PlecoLessonFile({
    required this.path,
    required this.folders,
    required this.contents,
    required this.reviews,
  });

  /// What the reviews say, to tell this file from the same lesson with
  /// other progress when it is imported again.
  String get reviewsDigest => [
    for (final review in reviews)
      '${review.vocabId}@${review.lastReviewed.millisecondsSinceEpoch}',
  ].join(',');
}

/// One Pleco flashcard as a lesson entry.
class PlecoCard {
  /// The simplified and traditional headwords.
  final String simplified;
  final String traditional;

  /// The pinyin with tone marks.
  final String pinyin;

  /// The Cantonese reading, in Jyutping, or empty.
  final String jyutping;
  final PlecoDefinition definition;

  /// The definition as Pleco wrote it, kept for the notes
  /// ([PlecoDefinition.note]).
  final String rawDefinition;

  /// A stable id: the Pleco dictionary entry the card is from, or its
  /// headword and reading for a card of the person's own ([wordId]).
  final String id;

  /// The categories it is in, as Pleco writes them (`HSK 3.0 (2026)/Level
  /// 1`).
  final List<String> categories;

  final ImportedReview? review;

  /// What it is imported as.
  final PlecoVariety variety;

  PlecoCard({
    required this.simplified,
    required this.traditional,
    required this.pinyin,
    this.jyutping = '',
    required this.definition,
    this.rawDefinition = '',
    required this.id,
    required this.categories,
    this.review,
    this.variety = PlecoVariety.mainland,
  });

  /// The card [element] (`<card>`), or null when it has no headword. Its id
  /// is another in each [variety]: words with one id are one word, with one
  /// way of writing it.
  static PlecoCard? fromXml(
    XmlElement element, {
    PlecoVariety variety = PlecoVariety.mainland,
  }) {
    final entry = element.getElement('entry');
    if (entry == null) return null;
    String? headword(String charset) => entry
        .findElements('headword')
        .where((e) => e.getAttribute('charset') == charset)
        .firstOrNull
        ?.innerText
        .trim();
    final simplified = headword('sc') ?? headword('tc');
    if (simplified == null || simplified.isEmpty) return null;
    final traditional = headword('tc') ?? simplified;
    final pron = entry.getElement('pron')?.innerText.trim() ?? '';
    // Pleco writes Jyutping (`yyjp`), whichever system it shows: one in
    // another system would not be Jyutping, so it is not read.
    final jyutping =
        entry
            .findElements('cantopron')
            .where((e) => e.getAttribute('type') == 'yyjp')
            .firstOrNull
            ?.innerText
            .trim() ??
        '';
    final dictref = element.getElement('dictref');
    final dictId = dictref?.getAttribute('dictid');
    final entryId = dictref?.getAttribute('entryid');
    final id = dictId != null && entryId != null
        ? '${variety.idPrefix}-$dictId-$entryId'
        : wordId(
            simplified: simplified,
            traditional: traditional,
            pron: pron,
            jyutping: jyutping,
            variety: variety,
          );
    final rawDefinition = (entry.getElement('defn')?.innerText ?? '')
        .replaceAll('\r', '')
        .trim();
    return PlecoCard.read(
      simplified: simplified,
      traditional: traditional,
      pron: pron,
      jyutping: jyutping,
      rawDefinition: rawDefinition,
      id: id,
      categories: [
        for (final assign in element.findElements('catassign'))
          if (assign.getAttribute('category') case final category?
              when category.trim().isNotEmpty)
            category.trim(),
      ],
      review: _review(id, element.getElement('scoreinfo')),
      variety: variety,
    );
  }

  /// A card as an export writes it: [pron], its pinyin with tone numbers,
  /// [jyutping], and its definition [rawDefinition].
  factory PlecoCard.read({
    required String simplified,
    required String traditional,
    required String pron,
    String jyutping = '',
    required String rawDefinition,
    required String id,
    required List<String> categories,
    ImportedReview? review,
    required PlecoVariety variety,
  }) => PlecoCard(
    simplified: simplified,
    traditional: traditional,
    pinyin: Pinyin.toToneMarks(pron.replaceAll('//', '')),
    jyutping: jyutping,
    definition: PlecoDefinition.parse(
      rawDefinition,
      headwords: {simplified, traditional},
    ),
    rawDefinition: rawDefinition,
    id: id,
    categories: categories,
    review: review,
    variety: variety,
  );

  /// The id of a card with no dictionary entry to take one from: its
  /// headword and [pron], its pinyin with tone numbers. A Cantonese word's is
  /// its own headword and reading, [traditional] and [jyutping]. A Mandarin
  /// one's leaves [jyutping] out, so a card given a Cantonese reading later
  /// stays the same word.
  static String wordId({
    required String simplified,
    required String traditional,
    required String pron,
    required String jyutping,
    required PlecoVariety variety,
  }) => variety == PlecoVariety.cantonese
      ? '${variety.idPrefix}-$traditional-$jyutping'
      : '${variety.idPrefix}-$simplified-${pron.replaceAll('//', '')}';

  /// The word as its lesson writes it.
  String get target => variety.traditional ? traditional : simplified;

  /// The reading its lesson asks for.
  String get reading => variety == PlecoVariety.cantonese ? jyutping : pinyin;

  /// The section the entry goes in: its first part of speech.
  String get section => definition.section;

  Map<String, Object> toYaml() => {
    'id': id,
    'target': target,
    // Each under its own name: the lesson's language says which of the two
    // is the word's reading (#566).
    if (pinyin.isNotEmpty) 'pinyin': pinyin,
    if (jyutping.isNotEmpty) 'jyutping': jyutping,
    if (traditional != simplified)
      if (variety.traditional)
        'simplified': simplified
      else
        'traditional': traditional,
    'meaning': definition.meaning,
    if (rawDefinition.isNotEmpty)
      'notes': PlecoDefinition.note(rawDefinition, {
        if (variety.traditional) traditional,
        simplified,
        traditional,
      }),
    if (definition.examples.isNotEmpty)
      'examples': [
        for (final example in definition.examples)
          {
            'target': example.chinese,
            'meaning': DictionaryLessons.exampleMeaning(
              example.english,
              definition.meaning,
              section: section,
            ),
          },
      ],
  };

  /// Pleco's spaced-repetition record [info] (`<scoreinfo>`) as progress
  /// for the card, or null when the card was never reviewed.
  ///
  /// Pleco keeps the interval as its `score`, in hundredths of a day (400 is
  /// 4 days, 100 the least), and the card's ease as its `difficulty`, a
  /// percentage of the usual growth (100; 50 to 200). Its `history` is the
  /// grades given, **newest first**, 1 to 6: 6 easy, 5 right, 4 right but
  /// hard, and 1 to 3 wrong. They are kept oldest first
  /// ([ImportedReview.grades]). Until #426 they were read the other way
  /// round, which made many cards look failed. A real export shows the
  /// order: every card whose first grade is wrong has the 1-day interval
  /// Pleco gives a failed card, while those whose last grade is wrong had
  /// long intervals.
  static ImportedReview? _review(String id, XmlElement? info) {
    if (info == null) return null;
    int number(String name) =>
        int.tryParse(info.getAttribute(name)?.trim() ?? '') ?? 0;
    final last = number('lastreviewedtime');
    if (number('reviewed') <= 0 || last <= 0) return null;
    final first = number('firstreviewedtime');
    final score = max(100, number('score'));
    final difficulty = number('difficulty');
    final grades = [
      for (final char in (info.getAttribute('history') ?? '').split(''))
        ?int.tryParse(char),
    ].reversed.toList();
    final lastGrade = grades.isEmpty ? 5 : grades.last;
    final rating = switch (lastGrade) {
      >= 6 => SrsRating.easy,
      5 => SrsRating.good,
      4 => SrsRating.hard,
      _ => SrsRating.again,
    };
    var repetitions = 0;
    for (final grade in grades.reversed) {
      if (grade < 4) break;
      repetitions++;
    }
    DateTime time(int seconds) =>
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final lastReviewed = time(last);
    return ImportedReview(
      vocabId: id,
      firstReviewed: time(first > 0 ? first : last),
      lastReviewed: lastReviewed,
      dueDate: lastReviewed.add(Duration(seconds: score * 864)),
      interval: (score / 100).round(),
      easeFactor: difficulty > 0
          ? (2.5 * difficulty / 100).clamp(SrsCard.minEaseFactor, 5.0)
          : 2.5,
      repetitions: repetitions,
      lapses: number('incorrect'),
      lastRating: rating,
      lastMistake: rating == SrsRating.again ? lastReviewed : null,
      source: 'pleco',
      grades: grades,
    );
  }
}

/// An example sentence from a Pleco definition: the Chinese with the word in
/// `**`, and its English.
typedef PlecoExample = ({String chinese, String english});

/// A sense of a Pleco definition: its [gloss] for the meaning (cut where
/// Chinese without pinyin starts), all its [text] that is not an example,
/// and its examples as written, with their pinyin.
typedef _Sense = ({
  String gloss,
  String text,
  List<({String chinese, String pinyin, String english})> examples,
});

/// A Pleco definition read for a lesson entry: a short [meaning], the whole
/// definition as [notes] (a paragraph per part of speech), the [examples]
/// in it, and the [section] its first part of speech goes in.
class PlecoDefinition {
  /// The tag of a fenced block in notes that holds a Pleco definition as
  /// written ([note]), shown formatted ([formatNote]).
  static const noteFormat = 'pleco';

  /// The notes of a word written [headwords] whose Pleco definition is
  /// [raw]: the definition as text ([readable]), in a block fenced with
  /// [noteFormat] and the headwords, starting with an empty line. The notes
  /// show it formatted ([formatNote], through `NoteFormats`), so a change
  /// to how it is shown needs no new import. A definition with a fence in
  /// it, which would end the block, is written formatted instead.
  static String note(String raw, Set<String> headwords) {
    if (raw.contains('```')) {
      return parse(raw, headwords: headwords).notes.join('\n\n');
    }
    return '```$noteFormat ${headwords.join(' ')}\n\n${readable(raw)}\n```';
  }

  /// [raw], a Pleco definition, laid out to read as text: each part of
  /// speech with its labels on a line (`verb sports`), each sense on a
  /// line under it, numbered as Pleco numbers them, each example on a line
  /// under its sense, indented, and an empty line between them; two empty
  /// lines between parts of speech, which tell apart a part without one
  /// (`VARIANT OF 掺 …`). Links to other entries are their headwords. Its
  /// lines joined read as [raw] does ([formatNote]).
  static String readable(String raw) {
    final blocks = <String>[];
    for (final line in _clean(raw).split('\n')) {
      if (line.trim().isEmpty) continue;
      final (:pos, :labels, :rest) = _label(line.trim());
      final (:senseText, :classifier) = _classifier(rest);
      final senses = _senses(senseText);
      // Numbered as Pleco numbers them, even a sense alone (`verb 1
      // literary contain`), where the number keeps `literary` in the sense.
      final numbered = senseText.startsWith('1 ');
      final parts = [
        if (pos != null || labels.isNotEmpty) [?pos, ...labels].join(' '),
        for (final (index, text) in senses.indexed)
          if (_readSense(text) case final sense)
            [
              [
                if (numbered) '${index + 1}',
                if (sense.text.isNotEmpty) sense.text,
              ].join(' '),
              for (final example in sense.examples)
                '  ${[example.chinese, example.pinyin, example.english].where((part) => part.isNotEmpty).join(' ')}',
            ].where((line) => line.trim().isNotEmpty).join('\n'),
        ?classifier,
      ];
      blocks.add(parts.where((part) => part.isNotEmpty).join('\n\n'));
    }
    return blocks.join('\n\n\n');
  }

  /// [text], a Pleco definition kept in notes ([note]), as Markdown to
  /// show: a paragraph per part of speech ([notes]), with the first of
  /// [args], the headwords, in bold in the examples. Text that starts with
  /// an empty line is laid out as [readable] writes it; other text is the
  /// definition as Pleco wrote it, as notes imported before were written.
  static String formatNote(String text, List<String> args) => parse(
    text.startsWith('\n') ? _fromReadable(text) : text,
    headwords: {...args},
  ).notes.join('\n\n');

  /// [text], laid out by [readable], as Pleco writes it: a line per part of
  /// speech, the parts split where two empty lines are, and the lines of
  /// each joined by spaces.
  static String _fromReadable(String text) => [
    for (final block in text.split(RegExp(r'\n[ \t]*\n[ \t]*\n')))
      if (block.trim().isNotEmpty)
        [
          for (final line in block.split('\n'))
            if (line.trim().isNotEmpty) line.trim(),
        ].join(' '),
  ].join('\n');

  final String meaning;
  final List<String> notes;
  final List<PlecoExample> examples;
  final String section;

  /// Every example of the definition, also those without the word in them,
  /// as written, with its pinyin: what [PlecoWordUse] counts words in.
  final List<({String chinese, String pinyin})> quotes;

  const PlecoDefinition({
    required this.meaning,
    required this.notes,
    required this.examples,
    required this.section,
    this.quotes = const [],
  });

  /// Reads [text], the definition of a word written [headwords] (its
  /// simplified and traditional forms), as Pleco exports it: a line per part
  /// of speech (`noun 1 peace 2 (Hé) a surname`), senses numbered, each
  /// sense's examples after it in Chinese, pinyin and English, and links to
  /// other entries in Pleco's private-use marks.
  static PlecoDefinition parse(String text, {required Set<String> headwords}) {
    final lines = [
      for (final line in _clean(text).split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    var meaning = '';
    String? section;
    final notes = <String>[];
    final examples = <PlecoExample>[];
    final quotes = <({String chinese, String pinyin})>[];
    final seen = <String>{};
    for (final line in lines) {
      final (:pos, :labels, :rest) = _label(line);
      section ??= pos == null
          ? (rest.contains('(idiom)') ? 'idioms' : null)
          : _sections[pos];
      final glosses = <String>[];
      final senses = <_Sense>[];
      final (:senseText, :classifier) = _classifier(rest);
      for (final text in _senses(senseText)) {
        final sense = _readSense(text);
        senses.add(sense);
        if (sense.gloss.isNotEmpty) glosses.add(sense.gloss);
        for (final example in sense.examples) {
          quotes.add((chinese: example.chinese, pinyin: example.pinyin));
          final chinese = _emphasized(example.chinese, headwords);
          if (chinese == null || example.english.isEmpty) continue;
          if (seen.add(chinese)) {
            examples.add((chinese: chinese, english: example.english));
          }
        }
      }
      notes.add(_note(pos, labels, senses, classifier, headwords));
      if (meaning.isEmpty && glosses.isNotEmpty) {
        meaning = [
          if (labels.isNotEmpty) '(${labels.join(', ')})',
          DictionaryLessons.shortMeaning({...glosses}),
        ].join(' ');
      }
    }
    return PlecoDefinition(
      meaning: meaning,
      notes: notes,
      examples: examples,
      section: section ?? DictionaryLessons.fallbackSection,
      quotes: quotes,
    );
  }

  /// About how long a meaning gets: senses after the first are left out
  /// once it is longer. The notes have them all.
  static const meaningLength = DictionaryLessons.meaningLength;

  /// [text] with Pleco's marks taken out: a link to another entry becomes
  /// that entry's headword, bold marks go, and so does every other
  /// private-use character.
  static String _clean(String text) => text
      // A sense's number on a new line, as CC-CEDICT's are.
      .replaceAll('\uEAB1', ' ')
      .replaceAllMapped(
        RegExp(
          '[^]*([^]*)[^]*'
          '[^]*',
        ),
        (match) => match.group(1)!,
      )
      .replaceAll(RegExp('[-]'), '')
      .replaceAll(' ', ' ')
      .replaceAll('\r', '');

  /// [text], a definition from a text export, with the line breaks the export
  /// wrote as spaces: Pleco puts each part of speech on a line, after a
  /// space, so one after two spaces started a line (`bodyguard  verb …`).
  /// After a comma they are the spaces of an example's pinyin.
  static String withLineBreaks(String text) =>
      text.replaceAll(_flattenedLine, ' \n');

  static final _flattenedLine = RegExp(
    '(?<!,)  (?=(?:(?:${_labels.join('|')}) )*'
    '(?:${[..._posNames, 'affix', 'meaningful bound form', 'meaningless bound form', 'VARIANT OF'].map(RegExp.escape).join('|')})'
    r'(?: |$))',
  );

  /// The part of speech at the start of [line], with the labels after it
  /// (`literary`, `sports`), and the rest.
  static ({String? pos, List<String> labels, String rest}) _label(String line) {
    String? pos;
    var rest = line;
    for (final name in _posNames) {
      if (rest == name || rest.startsWith('$name ')) {
        pos = name;
        rest = rest.substring(name.length).trim();
        break;
      }
    }
    final labels = <String>[];
    while (true) {
      final word = rest.split(' ').first;
      if (!_labels.contains(word)) break;
      labels.add(word);
      rest = rest.substring(word.length).trim();
    }
    return (pos: pos, labels: labels, rest: rest);
  }

  /// [line] split into its senses and a CC-CEDICT measure word note
  /// (`M: 块kuài [块]`), which is not a sense.
  static ({String senseText, String? classifier}) _classifier(String line) {
    final match = RegExp(r'(^|\s)(M: .*)$').firstMatch(line);
    if (match == null) return (senseText: line, classifier: null);
    return (
      senseText: line.substring(0, match.start).trim(),
      classifier: match.group(2)!.trim(),
    );
  }

  /// A part of speech of the definition as a note in Markdown: its name in
  /// bold and its labels in italics, then its senses, numbered when there
  /// are more than one, each with its examples under it, one per item:
  /// the Chinese with the word in bold, its pinyin in italics, and its
  /// English.
  static String _note(
    String? pos,
    List<String> labels,
    List<_Sense> senses,
    String? classifier,
    Set<String> headwords,
  ) {
    final lines = <String>[];
    final heading = [
      if (pos != null) '**$pos**',
      if (labels.isNotEmpty) '*${labels.join(', ')}*',
    ].join(' ');
    if (heading.isNotEmpty) lines.addAll([heading, '']);
    final numbered = senses.length > 1;
    for (final (index, sense) in senses.indexed) {
      // Under the item's text, as wide as `1. ` or `10. `, to nest.
      final indent = numbered ? ' ' * '${index + 1}. '.length : '';
      final text = _escape(sense.text);
      if (numbered) {
        lines.add('${index + 1}. $text'.trimRight());
      } else if (text.isNotEmpty) {
        lines.add(text);
      }
      for (final example in sense.examples) {
        final chinese =
            _emphasized(example.chinese, headwords) ?? example.chinese;
        lines.add(
          [
            '$indent- $chinese',
            if (example.pinyin.isNotEmpty) '*${_escape(example.pinyin)}*',
            if (example.english.isNotEmpty) '— ${_escape(example.english)}',
          ].join(' '),
        );
      }
    }
    if (classifier != null) {
      if (lines.isNotEmpty) lines.add('');
      lines.add(_escape(classifier));
    }
    return lines.join('\n').trim();
  }

  /// [text] with the marks Markdown would read escaped.
  static String _escape(String text) =>
      text.replaceAllMapped(RegExp(r'[\\*_`<>]'), (m) => '\\${m[0]}');

  /// The senses of [line]: the parts between its sense numbers 1, 2, 3, …,
  /// or the whole line when it has none.
  static List<String> _senses(String line) {
    final senses = <String>[];
    var rest = line;
    if (!rest.startsWith('1 ')) return [line];
    rest = rest.substring(2);
    for (var number = 2; ; number++) {
      final at = rest.indexOf(' $number ');
      if (at < 0) break;
      senses.add(rest.substring(0, at));
      rest = rest.substring(at + ' $number '.length);
    }
    senses.add(rest);
    return senses;
  }

  /// A sense: its gloss, then its examples, each Chinese, then its pinyin,
  /// then its English. A run of Han characters not followed by as many
  /// syllables of pinyin is part of the text it is in (`VARIANT OF 铰`).
  static _Sense _readSense(String sense) {
    final gloss = StringBuffer();
    // All the text that is not an example, for the notes.
    final text = StringBuffer();
    // Chinese the gloss can't hold, such as an example without its pinyin,
    // ends it.
    var glossEnded = false;
    final found = <({String chinese, String pinyin, StringBuffer english})>[];
    void addText(String part) {
      if (found.isNotEmpty) {
        found.last.english.write(part);
        return;
      }
      text.write(part);
      if (!glossEnded) gloss.write(part);
    }

    var at = 0;
    while (at < sense.length) {
      final start = sense.indexOf(_chineseStart, at);
      if (start < 0) {
        addText(sense.substring(at));
        break;
      }
      addText(sense.substring(at, start));
      final end = _chineseEnd(sense, start);
      final chinese = sense.substring(start, end).trim();
      final englishStart = _afterPinyin(sense, end, chinese);
      if (englishStart == null) {
        if (found.isEmpty && !_holdsChinese(gloss.toString())) {
          glossEnded = true;
        }
        addText(sense.substring(start, end));
        at = end;
        continue;
      }
      found.add((
        chinese: chinese,
        pinyin: sense.substring(end, englishStart).trim(),
        english: StringBuffer(),
      ));
      at = englishStart;
    }
    return (
      gloss: _tidyGloss(gloss.toString()),
      text: _tidyText(text.toString()),
      examples: [
        for (final example in found)
          (
            chinese: example.chinese,
            pinyin: example.pinyin,
            english: _tidyText(example.english.toString()),
          ),
      ],
    );
  }

  /// [text] with its spaces collapsed and without a separator at its end.
  static String _tidyText(String text) => text
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[;,]$'), '')
      .trim();

  /// Whether Chinese after [gloss] belongs in it: in brackets (`(opp. 竖)`),
  /// or after `VARIANT OF`, `=` or `opp.`.
  static bool _holdsChinese(String gloss) {
    int count(String char) => char.allMatches(gloss).length;
    if (count('(') > count(')') || count('[') > count(']')) return true;
    return RegExp(r'(\bOF|=|\bopp\.|\b[Ss]ee)\s*$').hasMatch(gloss);
  }

  /// [gloss] without links to other entries (`See 和盘托出`), stray
  /// separators and spaces.
  static String _tidyGloss(String gloss) => gloss
      .replaceAll(RegExp(r'\bSee\s+\p{Script=Han}+', unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[;,]\s*|[;,]$'), '')
      .trim();

  /// [chinese] with the first of [headwords] in it marked `**`, or null
  /// when neither is in it.
  static String? _emphasized(String chinese, Set<String> headwords) {
    for (final word in headwords) {
      final at = chinese.indexOf(word);
      if (at >= 0) {
        return '${chinese.substring(0, at)}**$word**'
            '${chinese.substring(at + word.length)}';
      }
    }
    return null;
  }

  /// Where the Chinese starting at [start] in [text] ends: after its Han
  /// characters and Chinese punctuation, and the `, ` and spaces between
  /// them.
  static int _chineseEnd(String text, int start) {
    var end = start;
    var at = start;
    while (at < text.length) {
      final char = text[at];
      if (_han.hasMatch(char) || _chinesePunctuation.contains(char)) {
        at++;
        end = at;
      } else if (char == ' ' || char == ',') {
        // Go on only when more Chinese follows.
        var next = at;
        while (next < text.length && (text[next] == ' ' || text[next] == ',')) {
          next++;
        }
        if (next < text.length &&
            (_han.hasMatch(text[next]) ||
                _chinesePunctuation.contains(text[next]))) {
          at = next;
        } else {
          break;
        }
      } else {
        break;
      }
    }
    return end;
  }

  /// Where the English after [chinese] starts, when the pinyin after it, from
  /// [from] in [text], has a syllable for each of its characters (an erhua
  /// 儿 may have none); otherwise null.
  static int? _afterPinyin(String text, int from, String chinese) {
    final characters = _han.allMatches(chinese).length;
    final erhua = '儿'.allMatches(chinese.substring(1)).length;
    final least = max(1, characters - erhua);
    var syllables = 0;
    var at = from;
    while (syllables < characters) {
      final match = _word.matchAsPrefix(text, at);
      if (match == null) break;
      // Punctuation between the syllables (`：`) counts for none.
      if (_punctuationOnly.hasMatch(match.group(1)!)) {
        at = match.end;
        continue;
      }
      final count = syllableCount(match.group(1)!);
      if (count == null) break;
      if (syllables >= least && !_toneMark.hasMatch(match.group(1)!)) break;
      syllables += count;
      at = match.end;
    }
    return syllables >= least ? at : null;
  }

  /// How many syllables [word] is as pinyin (`Xiāofèizhě` is 3), or null
  /// when it is not pinyin.
  static int? syllableCount(String word) {
    final plain = word
        .replaceAll(_punctuation, '')
        .split(RegExp("[-'·]"))
        .where((part) => part.isNotEmpty)
        .toList();
    if (plain.isEmpty) return null;
    var total = 0;
    for (final part in plain) {
      final count = Pinyin.syllableCount(part);
      if (count == null) return null;
      total += count;
    }
    return total;
  }

  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _punctuation = RegExp('[《》“”"‘’.,!?;:()（）。，！？：；、…—]');
  static final _punctuationOnly = RegExp('^[《》“”"‘’.,!?;:()（）。，！？：；、…—]+\$');
  static final _chineseStart = RegExp(r'[《“「]?\p{Script=Han}', unicode: true);
  static const _chinesePunctuation = '。，！？、；：《》“”‘’…—「」（）·';
  static final _word = RegExp(r'\s*(\S+)');
  static final _toneMark = RegExp(
    '[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜĀÁǍÀĒÉĚÈĪÍǏÌŌÓǑÒŪÚǓÙ]',
  );

  /// Parts of speech as Pleco's dictionaries write them, longest first, and
  /// the section each goes in.
  static const _sections = {
    'measure word': 'measure words',
    'noun': 'nouns',
    'verb': 'verbs',
    'adjective': 'adjectives',
    'adverb': 'adverbs',
    'idiom': 'idioms',
    'conjunction': 'conjunctions',
    'preposition': 'prepositions',
    'pronoun': 'pronouns',
    'numeral': 'numerals',
    'number': 'numerals',
    'interjection': 'interjections',
    'particle': 'particles',
    'auxiliary': 'verbs',
    'onomatopoeia': 'onomatopoeia',
    'prefix': 'affixes',
    'suffix': 'affixes',
    'phrase': 'phrases',
    // ABC Chinese-English Dictionary
    'V.P.': 'phrases',
    'S.V.': 'adjectives',
    'F.E.': 'expressions',
    'ADV.': 'adverbs',
    'CONJ.': 'conjunctions',
    'PREP.': 'prepositions',
    'AUX.': 'verbs',
    'NUM.': 'numerals',
    'PR.': 'pronouns',
    'ID.': 'idioms',
    'M.': 'measure words',
    'N.': 'nouns',
    'V.': 'verbs',
  };
  static final _posNames = _sections.keys.toList();

  /// Labels Pleco's dictionaries put before a sense: register and subject.
  static const _labels = {
    'literary',
    'colloquial',
    'dated',
    'formal',
    'informal',
    'dialect',
    'figurative',
    'derogatory',
    'humorous',
    'polite',
    'archaic',
    'slang',
    'honorific',
    'euphemistic',
    'written',
    'spoken',
    'sports',
    'mathematics',
    'chemistry',
    'physics',
    'medicine',
    'law',
    'music',
    'military',
    'economics',
    'finance',
    'linguistics',
    'computing',
    'biology',
    'botany',
    'zoology',
    'religion',
    'Buddhism',
    'history',
    'physiology',
    'electricity',
    'mechanics',
    'architecture',
    'commerce',
    'agriculture',
    'geology',
    'geography',
    'astronomy',
    'philosophy',
    'politics',
    'printing',
    'photography',
    'theatre',
    'theater',
    'abbreviation',
    'statistics',
  };
}
