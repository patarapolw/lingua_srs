import '../language_support.dart';

/// Japanese: kana readings of words written in kanji, and the kanji of words
/// written in kana.
class JapaneseSupport extends LanguageSupport {
  const JapaneseSupport() : super.withCode('ja');

  /// Whether [text] has hiragana or katakana in it.
  static bool isWrittenIn(String text) => Scripts.kana.hasMatch(text);

  @override
  Set<WordForm> get formFields => const {WordForm.reading, WordForm.kanji};

  @override
  String get hanCharactersForm => 'kanji';

  /// Kana alone is the reading of a word (`寿司 (すし)`); kanji after a word
  /// written in kana are its kanji (`すし (寿司)`).
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    final latin = Scripts.latin.hasMatch(group);
    if (Scripts.kana.hasMatch(group) && !Scripts.han.hasMatch(group)) {
      return latin ? null : MapEntry('reading', group);
    }
    if (!Scripts.han.hasMatch(word) && Scripts.han.hasMatch(group) && !latin) {
      return MapEntry('kanji', group);
    }
    return null;
  }
}
