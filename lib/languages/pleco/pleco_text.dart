/// Reads Pleco's text export: the plain format Pleco also imports, a card
/// a line, unlike the XML ([PlecoFlashcards]) easy to write by hand or with
/// a script.
library;

import '../mandarin/pinyin.dart';

/// A card of a Pleco text export, as written.
class PlecoTextCard {
  final String simplified;
  final String traditional;

  /// The pinyin, with tone numbers (`mei2//shi4`) or tone marks, or empty.
  final String pinyin;

  /// The Cantonese reading, in Jyutping, or empty.
  final String jyutping;
  final String definition;

  /// The categories it is listed under, in the file's order.
  final List<String> categories = [];

  PlecoTextCard({
    required this.simplified,
    required this.traditional,
    required this.pinyin,
    this.jyutping = '',
    required this.definition,
  });
}

/// The format: `刺猬[刺蝟]`, a tab, `ci4wei5`, a tab and the definition, on
/// one line. A line `// HSK 3.0 (2026)/Level 1` is the category of the cards
/// under it. The traditional form, the pinyin and the definition can be
/// missing, and the pinyin can have tone marks. A card with a Cantonese
/// reading has it in braces after the pinyin (`xue2sheng5{hok6 saang1}`),
/// in Jyutping whichever system Pleco shows. Pleco's manual describes the format
/// (*Flashcards*, *Import / Export File Format*); it leaves the XML
/// undocumented.
///
/// It has no review progress and no link to the dictionary entry a card is
/// from, which the XML has.
abstract final class PlecoText {
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);

  /// Pinyin with a tone number.
  static final _pinyin = RegExp(r"^[\p{L}:/'’·,\- ]+[1-5]", unicode: true);

  static final _headword = RegExp(r'^([^\[\]]+)\[([^\[\]]+)\]$');

  static final _lineEnd = RegExp(r'\r\n?|\n');

  /// A card's Cantonese reading, as the export writes it: Jyutping in braces.
  static final _cantonese = RegExp(r'\s*\{([^{}]*)\}');

  /// The pinyin in [reading], a card's second field, without the Cantonese
  /// after it. Left in, it would be shown as pinyin and be part of the word's
  /// id, so the word would not be the one imported without it.
  static String _mandarin(String reading) =>
      reading.replaceAll(_cantonese, '').trim();

  /// The Cantonese reading in [reading], a card's second field, or empty.
  static String _jyutping(String reading) =>
      _cantonese.firstMatch(reading)?.group(1)?.trim() ?? '';

  static bool _isPinyin(String text) {
    if (_pinyin.hasMatch(text)) return true;
    final words = text.split(RegExp(r"[\s/'’·,-]+")).where((w) => w.isNotEmpty);
    return words.isNotEmpty &&
        words.every((word) => Pinyin.syllableCount(word) != null);
  }

  /// Whether [text] is such an export rather than YAML, going by its first
  /// lines: each a category or a card, with a card that has pinyin, or a
  /// category and a card without.
  static bool isExport(String text) {
    var pinyin = false;
    var words = false;
    var categories = false;
    for (final line
        in text
            .split(_lineEnd)
            .where((line) => line.trim().isNotEmpty)
            .take(50)) {
      if (line.startsWith('//')) {
        categories = true;
        continue;
      }
      final fields = line.split('\t');
      if (!_han.hasMatch(fields[0])) {
        // An English to Chinese card: `word`, a tab and its definition.
        if (categories && fields.length == 2) continue;
        return false;
      }
      words = true;
      final reading = fields.length > 1 ? _mandarin(fields[1]) : '';
      if (reading.isEmpty) continue;
      if (!_isPinyin(reading)) return false;
      pinyin = true;
    }
    return pinyin || categories && words;
  }

  /// The cards of [text], each once, in the order they first come up: the
  /// order of the XML export of the same cards, so that both make the same
  /// lessons. A card in several categories is listed under each. English to
  /// Chinese cards, whose headword isn't Chinese, are left out.
  static List<PlecoTextCard> cards(String text) {
    final cards = <String, PlecoTextCard>{};
    String? category;
    for (final line in text.split(_lineEnd)) {
      if (line.trim().isEmpty) continue;
      if (line.startsWith('//')) {
        final name = line.substring(2).trim();
        category = name.isEmpty ? null : name;
        continue;
      }
      final fields = line.split('\t');
      final headword = fields[0].trim();
      if (!_han.hasMatch(headword)) continue;
      final forms = _headword.firstMatch(headword);
      final card = cards.putIfAbsent(
        line.trim(),
        () => PlecoTextCard(
          simplified: (forms?[1] ?? headword).trim(),
          traditional: (forms?[2] ?? headword).trim(),
          pinyin: fields.length > 1 ? _mandarin(fields[1]) : '',
          jyutping: fields.length > 1 ? _jyutping(fields[1]) : '',
          definition: fields.skip(2).join(' ').trim(),
        ),
      );
      if (category != null && !card.categories.contains(category)) {
        card.categories.add(category);
      }
    }
    return cards.values.toList();
  }
}
