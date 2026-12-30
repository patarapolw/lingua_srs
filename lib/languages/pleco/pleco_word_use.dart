import '../mandarin/pinyin.dart';
import 'pleco_flashcards.dart';

/// How much the words of a Pleco export are used in its own definitions, to
/// put the common ones first: an export doesn't say how common a word is,
/// and its order is mostly alphabetical.
///
/// A word counts once for each other word whose example sentences use it. It
/// is a guess: a rare word can still come early.
class PlecoWordUse {
  final Map<PlecoCard, int> _uses = Map.identity();

  /// Counts the words of [cards] in the examples of all of them.
  PlecoWordUse(Iterable<PlecoCard> cards) {
    final byForm = <String, List<PlecoCard>>{};
    var longest = 0;
    for (final card in cards) {
      for (final form in {card.simplified, card.traditional}) {
        (byForm[form] ??= []).add(card);
        if (form.length > longest) longest = form.length;
      }
    }
    for (final card in cards) {
      final used = Set<PlecoCard>.identity();
      for (final quote in card.definition.quotes) {
        final chinese = quote.chinese;
        // A longer word wherever it is written.
        for (var start = 0; start < chinese.length; start++) {
          for (
            var end = start + 2;
            end <= chinese.length && end - start <= longest;
            end++
          ) {
            used.addAll(byForm[chinese.substring(start, end)] ?? const []);
          }
        }
        // One character is often only a part of a word, as 经 is of 经济, so
        // it counts where the pinyin has it alone, read as the card is.
        for (final (character, reading) in _alone(chinese, quote.pinyin)) {
          used.addAll(
            (byForm[character] ?? const []).where(
              (other) => other.pinyin.toLowerCase() == reading,
            ),
          );
        }
      }
      for (final other in used) {
        if (other.simplified == card.simplified) continue;
        _uses[other] = (_uses[other] ?? 0) + 1;
      }
    }
  }

  /// [cards], the most used first; of those used as much, the ones with more
  /// examples of their own; then in the order given.
  List<PlecoCard> commonFirst(List<PlecoCard> cards) {
    final sorted = cards.indexed.toList()
      ..sort((a, b) {
        final byUse = (_uses[b.$2] ?? 0).compareTo(_uses[a.$2] ?? 0);
        if (byUse != 0) return byUse;
        final byExamples = b.$2.definition.quotes.length.compareTo(
          a.$2.definition.quotes.length,
        );
        return byExamples != 0 ? byExamples : a.$1.compareTo(b.$1);
      });
    return [for (final (_, card) in sorted) card];
  }

  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _notLetters = RegExp(r'[^\p{L}\p{M}]', unicode: true);

  /// The characters of [chinese] that are words of their own in [pinyin],
  /// which has spaces between words, with their readings in lowercase. None
  /// when the two don't have as many syllables.
  static List<(String, String)> _alone(String chinese, String pinyin) {
    final characters = [
      for (final match in _han.allMatches(chinese)) match[0]!,
    ];
    final alone = <(String, String)>[];
    var at = 0;
    for (final word in pinyin.split(RegExp(r'\s+'))) {
      if (!word.contains(RegExp(r'[\p{L}\p{N}]', unicode: true))) continue;
      final count = PlecoDefinition.syllableCount(word);
      if (count == null || at + count > characters.length) return const [];
      if (count == 1) {
        alone.add((
          characters[at],
          word.replaceAll(_notLetters, '').toLowerCase(),
        ));
      }
      at += count;
      // The 儿 of an erhua (`fānggér`) has no syllable of its own.
      if (at < characters.length &&
          characters[at] == '儿' &&
          Pinyin.plain(word.replaceAll(_notLetters, '')).endsWith('r') &&
          Pinyin.plain(word.replaceAll(_notLetters, '')) != 'er') {
        at++;
      }
    }
    return at == characters.length ? alone : const [];
  }
}
