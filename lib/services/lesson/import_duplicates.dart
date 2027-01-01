/// Finds the words of an import that are words already saved, or each
/// other, before the import saves anything (#501): the same word, read the
/// same, with a meaning in common.
library;

import '../../languages/language_support.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../yaml_parser_service.dart';

/// A word to import, [incoming], and a word that is the same word: a saved
/// one, or another word to import.
typedef ImportDuplicate = ({VocabGroup incoming, VocabGroup other});

class ImportDuplicates {
  /// The pairs of [incoming] with [saved], and of [incoming] with each
  /// other, that are the same word in [language] ([sameWord]). Each word to
  /// import is paired with the saved words first, then with the words to
  /// import before it; each pair once.
  ///
  /// [meaningLanguage] is the language the meanings of each word to import
  /// are written in, by its id (its lesson's `Lesson.meaningLanguage`, which
  /// may be empty); a missing id counts as empty.
  static List<ImportDuplicate> find({
    required List<VocabGroup> saved,
    required List<VocabGroup> incoming,
    required String language,
    Map<String, String> meaningLanguage = const {},
  }) {
    final support = LanguageSupport.of(language);
    // Only words written alike can be the same word: compare those.
    final byForm = <String, List<VocabGroup>>{};
    void index(VocabGroup group) {
      for (final form in _forms(group.entry)) {
        (byForm[form] ??= []).add(group);
      }
    }

    saved.forEach(index);
    final savedIds = {for (final group in saved) group.id};
    final pairs = <ImportDuplicate>[];
    for (final group in incoming) {
      final seen = <String>{group.id};
      final alike = [for (final form in _forms(group.entry)) ...?byForm[form]];
      // Saved words first, then words to import, as they came.
      final candidates = [
        ...alike.where((other) => savedIds.contains(other.id)),
        ...alike.where((other) => !savedIds.contains(other.id)),
      ];
      for (final other in candidates) {
        if (!seen.add(other.id)) continue;
        if (sameWord(
          group.entry,
          other.entry,
          language: language,
          meaningLanguage: meaningLanguage[group.id] ?? '',
          support: support,
        )) {
          pairs.add((incoming: group, other: other));
        }
      }
      index(group);
    }
    return pairs;
  }

  /// Whether [a] and [b], words of [language], are one word, in three ways:
  ///
  /// - **Word:** a way one is written is a way the other is: its word, or
  ///   its simplified, traditional, Hanja, kanji or other written form
  ///   (すし written 寿司 is 寿司; 学生 is 學生).
  /// - **Reading:** their readings, as the language shows them, have an
  ///   alternative in common (`xue2sheng5` is `xuésheng`; `shéi / shuí` is
  ///   `shéi`), or one of them has none to tell them apart. So 行 xíng and
  ///   行 háng are two words.
  /// - **Meaning:** both have a meaning, written in [meaningLanguage], with
  ///   a sense in common ([YamlParserService.meaningsOverlap]).
  ///
  /// A character entry (a kanji, Hanzi or Hanja) is never the same word as
  /// a word, only as a character entry (#211).
  static bool sameWord(
    VocabItem a,
    VocabItem b, {
    required String language,
    required String meaningLanguage,
    LanguageSupport? support,
  }) {
    final shows = support ?? LanguageSupport.of(language);
    if (a.isCharacterEntryIn(shows) != b.isCharacterEntryIn(shows)) {
      return false;
    }
    if (_forms(a).intersection(_forms(b)).isEmpty) return false;
    final readingsA = _readings(a, shows, language);
    final readingsB = _readings(b, shows, language);
    if (readingsA.isNotEmpty &&
        readingsB.isNotEmpty &&
        readingsA.intersection(readingsB).isEmpty) {
      return false;
    }
    if (a.translation.trim().isEmpty || b.translation.trim().isEmpty) {
      return false;
    }
    return YamlParserService.meaningsOverlap(
      a.translation,
      b.translation,
      meaningLanguage: meaningLanguage,
    );
  }

  static String _plain(String text) =>
      text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

  /// Every way [word] is written, without spaces, in lowercase.
  static Set<String> _forms(VocabItem word) => {
    for (final value in [
      word.targetWord,
      word.simplified,
      word.traditional,
      word.hanja,
      word.kanji,
      word.variants,
    ])
      for (final form in VocabItem.variantsOf(value))
        if (_plain(form).isNotEmpty) _plain(form),
  };

  /// [word]'s readings as [support] shows them, without spaces or
  /// apostrophes (`xī'ān`), in lowercase. Empty when it has none.
  static Set<String> _readings(
    VocabItem word,
    LanguageSupport support,
    String language,
  ) => {
    for (final reading in word.readings)
      if (_plain(support.displayReading(reading, language))
              .replaceAll(RegExp("['’]"), '')
          case final shown when shown.isNotEmpty)
        shown,
  };
}
