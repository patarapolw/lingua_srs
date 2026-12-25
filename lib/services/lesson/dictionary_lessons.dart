/// What lessons made from a dictionary have in common, whatever the
/// dictionary (a Pleco export is one) and the language, so that they all
/// import alike: how many words a lesson holds, how long a meaning gets, and
/// the section of a word with no known part of speech; and for a dictionary
/// whose tags lessons are made from (JMdict, krdict), the folder they go in
/// and their numbers.
///
/// The import treats lessons as a dictionary's when their file says so
/// (`PickedMarkdownSource.fromDictionary`).
library;

import 'dart:math';

import '../../models/lesson.dart';
import '../dictionary/dictionary_file.dart';
import '../dictionary/word_fill.dart';

abstract final class DictionaryLessons {
  /// How many words a lesson holds at most. More are split into parts.
  static const partSize = 100;

  /// The most lessons a folder of tags holds: a hard limit, whatever the tag
  /// page asks for.
  static const maxLessons = 50;

  /// The folder of the lessons of [tags], in the folder of the dictionary
  /// [name]: *JMdict*, then *food, cooking + noun (common)*, the tags of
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

  /// The numbers new lessons in [path] can have: those from 1 to
  /// [maxLessons] that none of [lessons] has there, and no more of them than
  /// the folder has room for, counting its lessons of any name.
  static List<int> freeNumbers(List<String> path, Iterable<Lesson> lessons) {
    final name = joinHierarchyPath(path);
    final titles = [
      for (final lesson in lessons)
        if (joinHierarchyPath(lesson.folderPath) == name) lesson.displayTitle,
    ];
    final taken = {
      for (final title in titles)
        if (_number.firstMatch(title)?[1] case final number?) int.parse(number),
    };
    return [
      for (var number = 1; number <= maxLessons; number++)
        if (!taken.contains(number)) number,
    ].take(max(0, maxLessons - titles.length)).toList();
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

  static final _number = RegExp(r'^Lesson (\d+)$');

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
}
