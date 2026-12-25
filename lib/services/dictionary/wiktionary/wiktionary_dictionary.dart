/// Wiktionary's page: the tag page ([DictionaryTagsView]) with the tags,
/// credits and lessons of its words in one language.
library;

import '../../../languages/language_support.dart';
import '../../../models/vocab_merge_record.dart';
import '../../../views/dictionary_tags_view.dart';
import '../tag_dictionary.dart';
import '../word_fill.dart';
import 'wiktionary_data.dart';
import 'wiktionary_index.dart';
import 'wiktionary_lessons.dart';
import 'wiktionary_store.dart';

/// Wiktionary as the tag page shows it, for the language of [lessons].
class WiktionaryDictionary
    extends TagDictionary<WiktionaryIndex, WiktionaryWord> {
  final WiktionaryLessons lessons;

  /// What the words' readings are called (`pinyin`), when they have them.
  final String? readings;

  /// Tags the page names as examples.
  final String examples;

  WiktionaryDictionary(
    this.lessons, {
    this.readings,
    this.examples = 'foods or medicine',
  });

  /// The entry of the import screen's *Import from* that opens the page.
  ImportFormat get importFormat => ImportFormat.dictionary(
    name: name,
    generate: (context) => DictionaryTagsView.open(context, this),
  );

  @override
  String get language => lessons.language;

  @override
  String get name => WiktionaryLessons.name;

  @override
  String get folder => lessons.folder;

  @override
  String get key => 'wiktionary';

  @override
  String get about =>
      'The ${lessons.source.name} words of English Wiktionary, a free '
      'dictionary anyone can edit, with '
      '${readings == null ? '' : '$readings, '}English meanings and some '
      'example sentences. Download it once to make lessons from its tags, '
      'such as $examples. It stays on this device and works offline.';

  @override
  String get searchHint => 'Search tags, e.g. food';

  @override
  List<String> get kindLabels => [
    for (final kind in WiktionaryTagKind.values) kind.label,
  ];

  /// None: no language but Mandarin has levels, and there only a few thousand
  /// words have one, so with one ticked most subjects would seem nearly empty.
  @override
  String? get startTag => null;

  @override
  String withoutStartTag(String count) => '';

  // The licence asks for its authors, a link and what was changed. Each
  // word links to its own page.
  @override
  List<CreditPart> get credits => [
    (text: 'By the contributors of ', url: null),
    (text: 'English Wiktionary', url: 'https://en.wiktionary.org/'),
    (text: ', extracted by ', url: null),
    (text: 'Kaikki', url: lessons.source.kaikkiUrl),
    (text: ' and converted for this app, used under ', url: null),
    (text: WiktionaryLessons.licence, url: WiktionaryStore.licenceUrl),
    (text: '.', url: null),
  ];

  @override
  late final WiktionaryStore store = WiktionaryStore.of(lessons.source);

  @override
  Future<Map<String, List<WordFill>>?> lookUp(List<WordToFill> words) async {
    final found = await store.find({for (final word in words) word.word});
    if (found == null) return null;
    final (header, entries) = found;
    return {
      for (final word in words)
        word.key: lessons.fills(word, entries, header.tags),
    };
  }

  @override
  Future<List<WiktionaryWord>> newWords(
    WiktionaryIndex index,
    Set<String> codes,
    List<int> places,
    List<VocabGroup> saved,
  ) async => lessons.newWordsInBackground(
    await store.entries(places),
    codes: codes,
    tags: index.tags,
    saved: saved,
    limit: places.length,
  );

  @override
  List<GeneratedLesson> write(
    WiktionaryIndex index,
    List<WiktionaryWord> words, {
    required List<String> path,
    required int first,
    required int perLesson,
  }) => lessons.write(
    words,
    path: path,
    first: first,
    perLesson: perLesson,
    tags: index.tags,
  );
}
