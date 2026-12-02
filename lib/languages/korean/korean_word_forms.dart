/// The forms of a Korean word that `SuggestedVocabularyHints` points out
/// ([KoreanSupport.wordRoots]).
///
/// Two words are forms of each other when they share a root, where the root
/// is the word itself (a noun) or what is left without one of
/// [_koreanSuffixes]:
/// - 하다, 되다, 시키다: 공부 ↔ 공부하다 ↔ 공부되다 ↔ 공부시키다
/// - 스럽다, 롭다, 답다: 자연 ↔ 자연스럽다, 자유 ↔ 자유롭다
/// - 있다, 없다: 맛 ↔ 맛있다 ↔ 맛없다
/// - 적 and the adverb 히, after a root of 2 syllables or more: 경제 ↔
///   경제적, 조용하다 ↔ 조용히
/// - the adverb 이 only against 하다, as 깨끗이 ↔ 깨끗하다; against a noun it
///   would take 오이 for a form of 오.
///
/// A suffix is only taken off a word longer than it, so 하다 and 되다 have
/// no root. Endings that are too often part of an unrelated word are left
/// out: -기 (감기 is not a form of 감다), -게 (가게 is not 가다), and -이
/// after a verb (나이 is not 나다).
abstract final class KoreanWordForms {
  static const _koreanSuffixes = [
    '시키다',
    '스럽다',
    '하다',
    '되다',
    '롭다',
    '답다',
    '있다',
    '없다',
  ];

  /// Endings that make an adverb or adjective from a root of at least
  /// 2 syllables, and match any other form of that root.
  static const _koreanLongRootEndings = ['적', '히'];

  /// The roots of a compact Korean [word] (no spaces), each with what it was taken from:
  /// the word itself (''), or the suffix or ending taken off.
  static Iterable<(String root, String suffix)> roots(String word) sync* {
    if (word.isEmpty) return;
    yield (word, '');
    for (final suffix in _koreanSuffixes) {
      if (word.length > suffix.length && word.endsWith(suffix)) {
        yield (word.substring(0, word.length - suffix.length), suffix);
      }
    }
    if (word.length >= 3) {
      final root = word.substring(0, word.length - 1);
      final ending = word.substring(word.length - 1);
      if (_koreanLongRootEndings.contains(ending) || ending == '이') {
        yield (root, ending);
      }
    }
  }

  /// Whether two different words that share a root, taken off as [a] and
  /// [b], are forms of each other.
  static bool formsOfEachOther(String a, String b) {
    if (a == b) return false; // Two words of one kind, such as two nouns.
    if (a == '이') return b == '하다';
    if (b == '이') return a == '하다';
    return true;
  }
}
