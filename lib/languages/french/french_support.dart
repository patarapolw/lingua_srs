import '../language_ai_questions.dart';
import '../language_support.dart';
import '../word_in_sentence.dart';
import '../word_places.dart';
import 'french_ai_questions.dart';
import 'french_reflexive_verb.dart';
import 'french_sentence_forms.dart';
import 'french_word_forms.dart';

/// French: a verb in its simple tenses or as participle, and a noun or
/// adjective in the plural or feminine, are found as the word
/// ([FrenchWordForms]).
class FrenchSupport extends LanguageSupport {
  const FrenchSupport() : super.withCode('fr');

  @override
  LanguageAiQuestions get aiQuestions => const FrenchAiQuestions();

  @override
  RegExp? inflectedForms(String word) {
    final form = word.trim().toLowerCase();
    if (FrenchReflexiveVerb.parse(form) case final verb?) return verb.pattern;
    final forms = FrenchWordForms.of(form).all;
    return forms.isEmpty ? null : WordPlaces.wholePattern(forms);
  }

  @override
  Iterable<WordInSentence> findInSentences(String form) =>
      FrenchSentenceForms.of(form);

  /// French shares its letters with other languages, whose words these forms
  /// would change.
  @override
  bool get searchesOnlyOwnText => true;

  /// `se lever` as `lever`, since a sentence can have `me lève`.
  @override
  String searchQuery(String query) => FrenchReflexiveVerb.withoutPronoun(query);

  /// A word of a query as its forms and the words it can be a form of. A
  /// word of a document stays as it is: with the forms of both, `suivre`
  /// would find `être` by `suis`.
  @override
  Set<String> searchVariants(String word, {bool inDocument = false}) {
    if (inDocument) return {word};
    final verb = FrenchWordForms.accentedVerb(word) ?? word;
    return {word, verb, ...FrenchWordForms.of(verb).all, ...wordsWith(word)};
  }

  /// [FrenchWordForms.wordsWith], kept for the last word: a search asks for
  /// the same one for each word it looks at.
  static Set<String> wordsWith(String word) {
    if (_last?.word != word) {
      _last = (word: word, words: FrenchWordForms.wordsWith(word));
    }
    return _last!.words;
  }

  static ({String word, Set<String> words})? _last;

  @override
  bool areWordForms(String a, String b) {
    final x = a.trim().toLowerCase(), y = b.trim().toLowerCase();
    return x != y &&
        (FrenchSentenceForms.distinctOf(x).contains(y) ||
            FrenchSentenceForms.distinctOf(y).contains(x));
  }

  /// The first two letters of the word and of each of its forms: `vais` and
  /// `aller` share `va`.
  @override
  Iterable<String> wordFormKeys(String text) => {
    ...super.wordFormKeys(text),
    for (final form in FrenchSentenceForms.distinctOf(text))
      ...super.wordFormKeys(form),
  };
}
