import '../../models/lesson.dart';
import '../reading_check.dart';
import 'pleco_flashcards.dart';
import 'pleco_variety.dart';

/// A saved word an export brought: its [ids], with those of words merged into
/// it, and its [key].
typedef PlecoPlacedWord = ({Set<String> ids, String key});

/// A saved lesson of an export, with its words in their order.
typedef PlecoPlacedLesson = ({List<PlecoPlacedWord> words});

/// A saved part of a category: its [fileName], without `.md`
/// (`0101-0200`), and the numbers in it.
typedef PlecoPlacedPart = ({
  String fileName,
  int first,
  int last,
  PlecoPlacedLesson lesson,
});

/// Where the words of Pleco exports imported before are, so that importing a
/// later export leaves each in its lesson. An import only adds words to a
/// lesson, so a word put in another part would be in both.
class PlecoPlaces {
  /// Nothing imported before.
  static const none = PlecoPlaces._({}, {});

  /// By the lesson file's path, in lowercase.
  final Map<String, PlecoPlacedLesson> _lessons;

  /// The folders *Regroup words* made lessons of, in lowercase.
  final Set<String> _regrouped;

  const PlecoPlaces._(this._lessons, this._regrouped);

  /// The places in [lessons], the saved lessons of every language: those of
  /// other files are left out.
  factory PlecoPlaces.of(Iterable<Lesson> lessons) {
    final roots = {
      for (final variety in PlecoVariety.values) variety.folder.toLowerCase(),
    };
    final placed = <String, PlecoPlacedLesson>{};
    final regrouped = <String>{};
    for (final lesson in lessons) {
      final folder = (lesson.fileFolder ?? lesson.folderPath.join('/'))
          .toLowerCase();
      if (!roots.contains(folder.split('/').first)) continue;
      if (lesson.regroup != null) {
        regrouped.add(folder);
      } else if (lesson.fileName case final fileName?) {
        placed['$folder/${fileName.toLowerCase()}'] = (
          words: [
            for (final word in lesson.vocabularies)
              (
                ids: {word.id, ...word.mergedFromIds},
                key: _key({
                  word.targetWord,
                  word.simplified,
                  word.traditional,
                }, word.reading),
              ),
          ],
        );
      }
    }
    return PlecoPlaces._(placed, regrouped);
  }

  /// Whether *Regroup words* made the lessons of [folder].
  bool isRegrouped(String folder) => _regrouped.contains(folder.toLowerCase());

  /// The lesson saved from the file at [path], or null.
  PlecoPlacedLesson? lessonAt(String path) => _lessons[path.toLowerCase()];

  /// The parts saved in [folder], in the order of their numbers.
  List<PlecoPlacedPart> partsOf(String folder) {
    final prefix = '${folder.toLowerCase()}/';
    return [
      for (final MapEntry(key: path, value: lesson) in _lessons.entries)
        if (path.startsWith(prefix))
          if (_part.firstMatch(path.substring(prefix.length)) case final match?)
            (
              fileName: match[1]!,
              first: int.parse(match[2]!),
              last: int.parse(match[3]!),
              lesson: lesson,
            ),
    ]..sort((a, b) {
      final byFirst = a.first.compareTo(b.first);
      return byFirst != 0 ? byFirst : a.last.compareTo(b.last);
    });
  }

  static final _part = RegExp(r'^((\d+)-(\d+))\.md$');

  /// Which of [cards] each of [lessons] has, in the order it has them, and
  /// the cards none has.
  ///
  /// A card is the word with its id. Pleco's text and its XML give a card
  /// other ids, so one whose id is in no lesson is the word written and read
  /// the same, unless another card has that word's id.
  static ({List<List<PlecoCard>> held, List<PlecoCard> added}) place(
    List<PlecoCard> cards,
    List<PlecoPlacedLesson> lessons,
  ) {
    final savedIds = {
      for (final lesson in lessons)
        for (final word in lesson.words) ...word.ids,
    };
    final taken = {
      for (final card in cards)
        if (savedIds.contains(card.id)) card.id,
    };
    final byKey = <String, List<Set<String>>>{};
    for (final lesson in lessons) {
      for (final word in lesson.words) {
        (byKey[word.key] ??= []).add(word.ids);
      }
    }
    // By the id the card is saved under.
    final cardsOf = <String, List<PlecoCard>>{};
    final added = <PlecoCard>[];
    for (final card in cards) {
      if (savedIds.contains(card.id)) {
        (cardsOf[card.id] ??= []).add(card);
        continue;
      }
      final match =
          byKey[_key({card.simplified, card.traditional}, card.reading)]
              ?.where((ids) => !ids.any(taken.contains))
              .firstOrNull;
      if (match == null) {
        added.add(card);
      } else {
        taken.addAll(match);
        (cardsOf[match.first] ??= []).add(card);
      }
    }
    return (
      held: [
        for (final lesson in lessons)
          [
            for (final word in lesson.words)
              for (final id in word.ids) ...?cardsOf[id],
          ],
      ],
      added: added,
    );
  }

  /// A word written in [forms] and read [reading], however the reading is
  /// spaced.
  static String _key(Set<String> forms, String reading) => [
    ...forms
        .map((form) => form.trim())
        .where((form) => form.isNotEmpty)
        .toSet()
        .toList()
      ..sort(),
    ReadingCheck.plain(reading),
  ].join('\u0000');
}
