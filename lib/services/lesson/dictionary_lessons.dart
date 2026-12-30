/// What lessons made from a dictionary have in common, whatever the
/// dictionary (a Pleco export is one) and the language, so that they all
/// import alike: how many words a lesson holds, how long a meaning gets, and
/// the section of a word with no known part of speech; and for a dictionary
/// whose tags lessons are made from (JMdict, krdict, Wiktionary), the folder
/// they go in and their names.
///
/// The import treats lessons as a dictionary's when their file says so
/// (`PickedMarkdownSource.fromDictionary`).
library;

import 'dart:math';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/vocab_item.dart';
import '../dictionary/dictionary_file.dart';
import '../dictionary/word_fill.dart';

abstract final class DictionaryLessons {
  /// How many words a lesson holds at most. More are split into parts.
  static const partSize = 100;

  /// The most lessons a folder of tags holds: a hard limit, whatever the tag
  /// page asks for.
  static const maxLessons = 50;

  /// The folder of the lessons of [tags], in the dictionary's folder [name]
  /// (`TagDictionary.folder`): *JMdict*, then *food, cooking + noun (common)*, the tags of
  /// each kind in the order of the kinds.
  static List<String> folderPath(String name, Iterable<DictionaryTag> tags) {
    final byKind = <int, List<String>>{};
    for (final tag in tags) {
      // `::` would start another folder.
      (byKind[tag.kindIndex] ??= []).add(tag.label.replaceAll('::', ':'));
    }
    final kinds = byKind.keys.toList()..sort();
    return [
      name,
      [for (final kind in kinds) byKind[kind]!.join(' / ')].join(' + '),
    ];
  }

  /// How many more lessons the folder [path] has room for, counting those of
  /// [lessons] in it of any name.
  static int room(List<String> path, Iterable<Lesson> lessons) =>
      max(0, maxLessons - _inFolder(path, lessons).length);

  /// The number of the first word of the next lesson in [path] ([split]):
  /// after the last one the names there count to, and after as many words as
  /// its lessons have, as some may be named otherwise.
  static int nextWord(List<String> path, Iterable<Lesson> lessons) {
    var last = 0, words = 0;
    for (final lesson in _inFolder(path, lessons)) {
      words += lesson.vocabularies.length;
      if (_range.firstMatch(lesson.displayTitle)?[1] case final end?) {
        last = max(last, int.parse(end));
      }
    }
    return max(last, words) + 1;
  }

  /// The fills of [scored], lowest score first, and in the order given among
  /// equals.
  static List<WordFill> inOrder(List<(int, WordFill)> scored) {
    final sorted = scored.indexed.toList()
      ..sort((a, b) {
        final byScore = a.$2.$1.compareTo(b.$2.$1);
        return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
      });
    return [for (final (_, (_, fill)) in sorted) fill];
  }

  static Iterable<Lesson> _inFolder(
    List<String> path,
    Iterable<Lesson> lessons,
  ) {
    final name = joinHierarchyPath(path);
    return lessons.where((l) => joinHierarchyPath(l.folderPath) == name);
  }

  static final _range = RegExp(r'^(?:\d+–)?(\d+)$');

  /// [words] in lessons of [perLesson] each, in order, named for the places
  /// their words have in the folder: `1–100`, `101–200`, as the parts of a
  /// Pleco category are. They count from [first] ([nextWord]). Never over
  /// [maxLessons] lessons or [partSize] words in one: the rest is left out.
  static List<(String title, List<W> words)> split<W>(
    List<W> words, {
    required int first,
    required int perLesson,
  }) {
    final size = min(perLesson, partSize);
    return [
      for (
        var start = 0;
        start < min(words.length, maxLessons * size);
        start += size
      )
        () {
          final part = words.skip(start).take(size).toList();
          final from = first + start, to = from + part.length - 1;
          return (from == to ? '$from' : '$from–$to', part);
        }(),
    ];
  }

  /// About how long a meaning gets, in characters ([shortMeaning]).
  static const meaningLength = 80;

  /// The section of a word whose part of speech the dictionary doesn't say.
  static const fallbackSection = 'words';

  /// [glosses] joined by `; `, as many as fit in [meaningLength], and at
  /// least the first: a meaning short enough for a card's front. The word's
  /// notes are to keep the whole definition, since the rest is left out here.
  static String shortMeaning(Iterable<String> glosses) {
    final kept = <String>[];
    var length = 0;
    for (final gloss in glosses) {
      if (kept.isNotEmpty && length + 2 + gloss.length > meaningLength) break;
      kept.add(gloss);
      length += (kept.length > 1 ? 2 : 0) + gloss.length;
    }
    return kept.join('; ');
  }

  /// [translation], an example's, with the word's [meaning] in bold wherever
  /// it has it, as the word's editor suggests when the example is opened
  /// there. A dictionary marks the word only in the sentence itself.
  ///
  /// The meanings of every dictionary's lessons are in English, so it is
  /// found in other forms too, as `went` for `to go`, or for `go` when
  /// [section], the lesson section the word goes in, is of verbs.
  static String exampleMeaning(
    String translation,
    String meaning, {
    required String section,
  }) => Sentence.suggestEmphasis(
    translation,
    meaning,
    meaning: LanguageSupport.of('en'),
    isVerb: VocabItem.isVerbCategory(section),
  );
}
