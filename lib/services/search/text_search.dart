import '../../languages/language_support.dart';
import 'accents.dart';

/// Search over a word's or sentence's text and its translation, in any
/// language. Words are split by script, and Hangul, Japanese and Chinese
/// words are also matched by the pairs of characters they share, since their
/// words aren't always spaced apart. Accents that a query leaves out are
/// ignored ([Accents]). A language's own forms of a word (a
/// Korean stem without its endings) come from
/// [LanguageSupport.searchVariants].
abstract final class TextSearch {
  /// Whether every word of [query] is in [targetText] or [translationText]:
  /// as written, as a form of the same word, or by at least half of its
  /// character pairs. An empty query matches everything.
  ///
  /// [target] is the language of [targetText], when known: its own forms of a
  /// word (French `parlons` for `parler`) are then looked for there, and not
  /// in the translation ([LanguageSupport.searchesOnlyOwnText]).
  static bool matches({
    required String query,
    required String targetText,
    required String translationText,
    LanguageSupport? target,
  }) {
    final normalizedQuery = normalize(query);
    if (normalizedQuery.isEmpty) return true;

    final text = normalize(targetText);
    final translation = normalize(translationText);
    if (Accents.contains(text, normalizedQuery) ||
        Accents.contains(translation, normalizedQuery)) {
      return true;
    }

    final queryWords = words(normalizedQuery);
    if (queryWords.isEmpty) return false;
    final document = _tokens('$text $translation');
    final own = target != null && target.searchesOnlyOwnText ? target : null;
    final ownDocument = own == null ? const <String>{} : _tokens(text);
    // In its own language, a query can have fewer words to find.
    final ownQuery = own?.searchQuery(normalizedQuery);
    if (own != null && ownQuery != null && ownQuery != normalizedQuery) {
      final ownWords = words(ownQuery);
      if (ownWords.isNotEmpty &&
          ownWords.every(
            (word) => own.searchVariants(word).any(ownDocument.contains),
          )) {
        return true;
      }
    }
    return queryWords.every((word) {
      final variants = _variants(word);
      if (variants.any(document.contains)) return true;
      if (own != null && own.searchVariants(word).any(ownDocument.contains)) {
        return true;
      }

      final queryBigrams = _bigrams(word);
      if (queryBigrams.isEmpty) return false;
      final sharedBigrams = queryBigrams.where(document.contains).length;
      return sharedBigrams >= (queryBigrams.length + 1) ~/ 2;
    });
  }

  /// The tokens a document is searched by: its words, their forms
  /// ([LanguageSupport.searchVariants]) and character pairs.
  static Set<String> tokenize(String text) => _tokens(normalize(text));

  /// Whether [text] has kana or Han characters: Japanese or Chinese.
  static bool hasKanaOrHan(String text) => text.runes.any(isKanaOrHan);

  /// [text] without HTML tags and Markdown emphasis, in lowercase.
  static String normalize(String text) {
    return text
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'[*_`~]'), '')
        .toLowerCase()
        .trim();
  }

  /// The words of [text]: runs of Hangul, of kana and Han characters
  /// (Japanese and Chinese, which mix them within a word: 食べる), and of
  /// other letters, accents and digits (`école`, `дом`), each a word of its
  /// own. Anything else ends a word (#293).
  static List<String> words(String text) {
    final words = <String>[];
    final current = StringBuffer();
    var currentScript = _Script.other;

    void flush() {
      if (current.isEmpty) return;
      words.add(current.toString());
      current.clear();
    }

    for (final rune in text.runes) {
      final script = _scriptOf(rune);
      if (script == _Script.other) {
        flush();
        continue;
      }
      if (current.isNotEmpty && currentScript != script) flush();
      currentScript = script;
      current.writeCharCode(rune);
    }
    flush();
    return words;
  }

  static _Script _scriptOf(int rune) {
    if (isHangul(rune)) return _Script.hangul;
    if (isKanaOrHan(rune)) return _Script.kanaHan;
    final isAsciiWord =
        (rune >= 0x30 && rune <= 0x39) ||
        (rune >= 0x61 && rune <= 0x7a) ||
        (rune >= 0x41 && rune <= 0x5a);
    if (isAsciiWord) return _Script.letters;
    if (rune < 0x80) return _Script.other;
    return _letter.hasMatch(String.fromCharCode(rune))
        ? _Script.letters
        : _Script.other;
  }

  static final _letter = RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true);

  /// Whether [rune] is a Hangul syllable or jamo.
  static bool isHangul(int rune) =>
      (rune >= 0xac00 && rune <= 0xd7a3) ||
      (rune >= 0x1100 && rune <= 0x11ff) ||
      (rune >= 0x3130 && rune <= 0x318f);

  /// Kana (with the long vowel mark ー and half-width katakana) and Han
  /// characters, the scripts of Japanese and Chinese words.
  static bool isKanaOrHan(int rune) =>
      (rune >= 0x3040 && rune <= 0x30ff) || // hiragana, katakana
      (rune >= 0x31f0 && rune <= 0x31ff) || // katakana extensions
      (rune >= 0xff66 && rune <= 0xff9f) || // half-width katakana
      rune == 0x3005 || // 々
      (rune >= 0x3400 && rune <= 0x4dbf) ||
      (rune >= 0x4e00 && rune <= 0x9fff) ||
      (rune >= 0xf900 && rune <= 0xfaff) ||
      (rune >= 0x20000 && rune <= 0x3134f);

  static Set<String> _tokens(String text) {
    final tokens = <String>{};
    for (final word in words(text)) {
      tokens.addAll(_variants(word, inDocument: true));
      tokens.addAll(_bigrams(word));
      tokens.add(Accents.fold(word));
    }
    return tokens;
  }

  /// [word] and the forms that the rules of languages with a script of their
  /// own give it. The others' would change words of any language that shares
  /// their letters ([LanguageSupport.searchesOnlyOwnText]).
  static Set<String> _variants(String word, {bool inDocument = false}) => {
    word,
    for (final language in LanguageSupport.all)
      if (!language.searchesOnlyOwnText)
        ...language.searchVariants(word, inDocument: inDocument),
  };

  /// Pairs of neighbouring characters of a Hangul word, or of a Japanese or
  /// Chinese one, whose words aren't spaced apart: a part of a word is found
  /// by the pairs it shares with it (学生 in 学生们, 食べ in 食べる).
  static Set<String> _bigrams(String word) {
    final runes = word.runes.toList(growable: false);
    if (runes.length < 2 ||
        !(runes.every(isHangul) || runes.every(isKanaOrHan))) {
      return const {};
    }
    return {
      for (var index = 0; index < runes.length - 1; index++)
        String.fromCharCodes(runes.skip(index).take(2)),
    };
  }
}

/// The scripts [TextSearch] splits words by.
enum _Script { hangul, kanaHan, letters, other }
