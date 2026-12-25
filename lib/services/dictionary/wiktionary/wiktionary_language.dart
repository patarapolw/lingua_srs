/// The languages whose words the app takes from English Wiktionary, and
/// what their files are called. Plain Dart, for `tool/wiktionary/build.dart`.
library;

/// A language of Wiktionary's words, as a dictionary to download.
class WiktionaryLanguage {
  /// The code of its lessons, without a region (`es`).
  final String code;

  /// Its name in English (`Spanish`).
  final String name;

  /// The heading its entries are under on Wiktionary's pages, which is also
  /// what Kaikki calls its file: *Chinese* for Mandarin and Cantonese.
  final String section;

  /// The fewest entries a sound file has: with fewer, the source is damaged
  /// or has changed, and the tool fails. About two thirds of those there
  /// were in October 2026.
  final int fewest;

  const WiktionaryLanguage(
    this.code,
    this.name, {
    String? section,
    required this.fewest,
  }) : section = section ?? name;

  static const mandarin = WiktionaryLanguage(
    'zh',
    'Mandarin',
    section: 'Chinese',
    fewest: 100000,
  );

  static const cantonese = WiktionaryLanguage(
    'yue',
    'Cantonese',
    section: 'Chinese',
    fewest: 70000,
  );

  /// Those with no rules of their own (`WiktionaryWordsJson`), by code.
  static const others = {
    'es': WiktionaryLanguage('es', 'Spanish', fewest: 65000),
    'fr': WiktionaryLanguage('fr', 'French', fewest: 55000),
    'de': WiktionaryLanguage('de', 'German', fewest: 55000),
    'it': WiktionaryLanguage('it', 'Italian', fewest: 70000),
    'pt': WiktionaryLanguage('pt', 'Portuguese', fewest: 38000),
    'ru': WiktionaryLanguage('ru', 'Russian', fewest: 35000),
    'vi': WiktionaryLanguage('vi', 'Vietnamese', fewest: 17000),
  };

  static final all = [mandarin, cantonese, ...others.values];

  /// The start of its files' names: `wiktionary-spanish`.
  String get file => 'wiktionary-${name.toLowerCase()}';

  /// Where Kaikki shows its extract of the language.
  String get kaikkiUrl => 'https://kaikki.org/dictionary/$section/';
}
