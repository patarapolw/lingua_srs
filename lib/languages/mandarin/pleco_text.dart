/// Reads Pleco's text export: the plain format Pleco also imports, a card
/// a line, unlike the XML ([PlecoFlashcards]) easy to write by hand or with
/// a script.
library;

/// A card of a Pleco text export, as written.
class PlecoTextCard {
  final String simplified;
  final String traditional;

  /// The pinyin with tone numbers (`mei2//shi4`).
  final String pinyin;
  final String definition;

  /// The categories it is listed under, in the file's order.
  final List<String> categories = [];

  PlecoTextCard({
    required this.simplified,
    required this.traditional,
    required this.pinyin,
    required this.definition,
  });
}

/// The format: `刺猬[刺蝟]`, a tab, `ci4wei5`, a tab and the definition, on
/// one line. A line `// HSK 3.0 (2026)/Level 1` is the category of the cards
/// under it. The traditional form and the definition can be missing.
///
/// It has no review progress and no link to the dictionary entry a card is
/// from, which the XML has.
abstract final class PlecoText {
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);

  /// Pinyin with a tone number.
  static final _pinyin = RegExp(r"^[\p{L}:/'’·,\- ]+[1-5]", unicode: true);

  static final _headword = RegExp(r'^([^\[\]]+)\[([^\[\]]+)\]$');

  static final _lineEnd = RegExp(r'\r\n?|\n');

  /// Whether [text] is such an export rather than YAML, going by its first
  /// lines: each a category or a card, and one card at least.
  static bool isExport(String text) {
    var cards = 0;
    for (final line
        in text
            .split(_lineEnd)
            .where((line) => line.trim().isNotEmpty)
            .take(50)) {
      if (line.startsWith('//')) continue;
      final fields = line.split('\t');
      if (fields.length < 2 ||
          !_han.hasMatch(fields[0]) ||
          !_pinyin.hasMatch(fields[1].trim())) {
        return false;
      }
      cards++;
    }
    return cards > 0;
  }

  /// The cards of [text], each once, in the order they first come up: the
  /// order of the XML export of the same cards, so that both make the same
  /// lessons. A card in several categories is listed under each.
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
      if (headword.isEmpty) continue;
      final forms = _headword.firstMatch(headword);
      final card = cards.putIfAbsent(
        line.trim(),
        () => PlecoTextCard(
          simplified: (forms?[1] ?? headword).trim(),
          traditional: (forms?[2] ?? headword).trim(),
          pinyin: fields.length > 1 ? fields[1].trim() : '',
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
