import '../../languages/language_support.dart';
import 'ai_question_suggestions.dart';
import '../yaml_parser_service.dart';

/// A suggested word the learner may want to edit out before adding it, and
/// the other form of it that makes it so.
typedef SuggestedVocabularyHint = ({
  String word,
  String other,

  /// Whether [other] is earlier in the same suggested list, rather than a word
  /// the learner has.
  bool inList,
});

/// Words in vocabulary an AI suggested that are another form of a word the
/// learner has, or of an earlier word in the same list. They are not left
/// out, only pointed out, since they can still be worth a card.
///
/// Which words are forms of each other is the language's to say
/// ([LanguageSupport.wordRoots], [LanguageSupport.formsOfEachOther]); only
/// Korean has such forms so far (`KoreanWordForms`). Words are compared by
/// how they are written, ignoring spaces (공부 하다 is 공부하다). Nothing else
/// is taken as the same: translations are not reliable enough to go by, and
/// words written alike but for punctuation or a note in parentheses can be
/// different words that sound or are spelled alike.
class SuggestedVocabularyHints {
  /// The hints for [entries], the kept entries of suggested vocabulary in
  /// [language], against [known], the words the learner has. At most one hint
  /// per suggested word, naming a word the learner has before one earlier in
  /// the list. None for a language without forms of words.
  static List<SuggestedVocabularyHint> forEntries({
    required String language,
    required Iterable<KeptVocabularyEntry> entries,
    required Iterable<String> known,
  }) {
    final support = LanguageSupport.of(
      AiQuestionSuggestions.languageCode(language),
    );
    final roots = <String, List<({_Word word, String suffix})>>{};
    void add(String word, {required bool inList}) {
      final entry = (word: word.trim(), inList: inList);
      for (final (root, suffix) in support.wordRoots(_compact(word))) {
        (roots[root] ??= []).add((word: entry, suffix: suffix));
      }
    }

    for (final word in known) {
      add(word, inList: false);
    }

    final hints = <SuggestedVocabularyHint>[];
    final hinted = <String>{};
    for (final entry in entries) {
      final word = entry.word.trim();
      final compact = _compact(word);
      if (compact.isEmpty) continue;
      _Word? form;
      for (final (root, suffix) in support.wordRoots(compact)) {
        for (final candidate in roots[root] ?? const []) {
          if (_compact(candidate.word.word) == compact ||
              !support.formsOfEachOther(suffix, candidate.suffix)) {
            continue;
          }
          // A word the learner has beats one earlier in the list.
          if (form == null || (form.inList && !candidate.word.inList)) {
            form = candidate.word;
          }
        }
      }
      if (form != null && hinted.add(YamlParserService.vocabularyKey(word))) {
        hints.add((word: word, other: form.word, inList: form.inList));
      }
      add(word, inList: true);
    }
    return hints;
  }

  /// [hints] as one line: "공부 (you have 공부하다), 조용히 (also listed:
  /// 조용하다)".
  static String summary(Iterable<SuggestedVocabularyHint> hints) =>
      hints.map((hint) => '${hint.word} (${describe(hint)})').join(', ');

  /// What a hint says after its word, such as "you have 공부하다".
  static String describe(SuggestedVocabularyHint hint) =>
      hint.inList ? 'also listed: ${hint.other}' : 'you have ${hint.other}';

  /// [word] without spaces: 공부 하다 is 공부하다.
  static String _compact(String word) => word.replaceAll(RegExp(r'\s+'), '');
}

typedef _Word = ({String word, bool inList});
