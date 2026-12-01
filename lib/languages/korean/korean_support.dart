import '../language_support.dart';

/// Korean: a word's Hangul is how it is read, and its Hanja how a
/// Sino-Korean word is written.
class KoreanSupport extends LanguageSupport {
  const KoreanSupport() : super.withCode('ko');

  /// Whether [text] has Hangul in it.
  static bool isWrittenIn(String text) => Scripts.hangul.hasMatch(text);

  @override
  Set<WordForm> get formFields => const {WordForm.hanja};

  @override
  String get hanCharactersForm => 'hanja';

  /// Han characters with no Latin letters, after a word: its Hanja.
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    if (Scripts.han.hasMatch(group) && !Scripts.latin.hasMatch(group)) {
      return MapEntry('hanja', group);
    }
    return null;
  }

  /// The stem of a `-다` word (`먹` for `먹다`, found in `먹어요`), and the
  /// part before `하다` of a `-하다` verb (`공부` for `공부하다`).
  @override
  Iterable<String> wordStems(String word) => [
    if (word.endsWith('하다') && word.length > 2)
      word.substring(0, word.length - 2),
    if (word.endsWith('다') && word.length > 1)
      word.substring(0, word.length - 1),
  ];

  @override
  bool get hasPronunciationLine => true;
}
