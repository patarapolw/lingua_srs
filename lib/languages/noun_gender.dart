/// The gender of a noun, read from its notes.
library;

import '../models/vocab_item.dart';
import '../services/dictionary/dictionary_note.dart';

/// Reads the gender of a noun from the line of its notes that has the word
/// and its gender, as Wiktionary writes it: `maison f (plural maisons)`. A
/// word made from Wiktionary has that line, in the dictionary's block
/// ([DictionaryNote.grammar]) or, imported before there was one, by itself. A
/// learner can write one.
///
/// It is not a field of its own, so words imported before have it too, and a
/// word whose notes don't say it has none: a gender is never guessed.
abstract final class NounGender {
  /// What each gender is called, for a screen reader.
  static const _names = {'m': 'masculine', 'f': 'feminine', 'n': 'neuter'};

  /// What stands beside a gender, and is not shown: whether a Russian noun is
  /// animate, and whether two genders are of two meanings.
  static const _beside = {
    'or', 'by', 'sense', 'same', 'meaning', 'anim', 'inan', 'sg', 'pl', //
  };

  static final _brackets = RegExp(r'\([^()]*\)');
  static final _spaces = RegExp(r'\s+');

  /// The gender of [vocab] as a card shows it: `m`, `f pl`, `m or f`. Null
  /// when its notes don't say one, and for a verb or adjective, which goes
  /// with either.
  static String? of(VocabItem vocab) {
    if (vocab.notes.isEmpty || VocabItem.isVerbOrAdjective(vocab.pos)) {
      return null;
    }
    // Russian has its stress marked there, as in the reading.
    final words = {
      vocab.targetWord.trim(),
      ...vocab.readings,
    }.where((word) => word.isNotEmpty).toList();
    final genders = <String>{};
    var plural = true;
    for (final line in vocab.notes.split('\n')) {
      final text = switch (DictionaryNote.readLine(line)) {
        (DictionaryNote.grammar, final grammar) => grammar,
        _ => line.trim(),
      };
      for (final word in words) {
        if (!text.startsWith('$word ')) continue;
        final found = _read(text.substring(word.length));
        if (found == null) continue;
        genders.addAll(found.genders);
        plural &= found.plural;
        break;
      }
    }
    return genders.isEmpty
        ? null
        : '${genders.join(' or ')}${plural ? ' pl' : ''}';
  }

  /// [gender], what [of] gave, in words: `masculine or feminine`.
  static String spoken(String gender) => gender
      .split(' ')
      .map((part) => part == 'pl' ? 'plural' : _names[part] ?? part)
      .join(' ');

  /// The genders in [text], what a line has after the word, or null when it
  /// has something else there. `plural` when the noun is only a plural.
  static ({Set<String> genders, bool plural})? _read(String text) {
    // Brackets say when a gender is used (`m or (Louisiana) f`), or start
    // the word's forms.
    final parts = text
        .replaceAll(_brackets, ' ')
        // Forms cut short, or with brackets inside.
        .split('(')
        .first
        .trim()
        .split(_spaces);
    if (parts.any((p) => !_names.containsKey(p) && !_beside.contains(p))) {
      return null;
    }
    final genders = parts.where(_names.containsKey).toSet();
    if (genders.isEmpty) return null;
    return (
      genders: genders,
      plural: parts.join(' ').split(' or ').every((p) => p.endsWith(' pl')),
    );
  }
}
