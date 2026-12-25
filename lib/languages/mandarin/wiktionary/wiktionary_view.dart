/// Wiktionary's page: the tag page ([DictionaryTagsView]) with the tags,
/// credits and lessons of its Mandarin words.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/vocab_merge_record.dart';
import '../../../services/dictionary/tag_dictionary.dart';
import '../../../services/dictionary/word_fill.dart';
import '../../../views/dictionary_tags_view.dart';
import '../../language_support.dart';
import 'wiktionary_data.dart';
import 'wiktionary_index.dart';
import 'wiktionary_lessons.dart';
import 'wiktionary_store.dart';

/// Opened from *Import from* in the import screen, for Mandarin.
abstract final class WiktionaryView {
  /// Shows the page, and returns the lessons made, or null. [language] says
  /// the region they are for (`zh-tw`).
  static Future<List<GeneratedLesson>?> open(
    BuildContext context,
    String language,
  ) => DictionaryTagsView.open(context, WiktionaryDictionary(language));
}

/// Wiktionary as the tag page shows it.
class WiktionaryDictionary
    extends TagDictionary<WiktionaryIndex, WiktionaryWord> {
  @override
  final String language;

  WiktionaryDictionary(this.language);

  @override
  String get name => WiktionaryLessons.folder;

  @override
  String get key => 'wiktionary';

  @override
  String get about =>
      'The Mandarin words of English Wiktionary, a free dictionary anyone can '
      'edit, with pinyin, English meanings and some example sentences. '
      'Download it once to make lessons from its tags, such as foods, '
      'medicine or chengyu. It stays on this device and works offline.';

  @override
  String get searchHint => 'Search tags, e.g. food';

  @override
  List<String> get kindLabels => [
    for (final kind in WiktionaryTagKind.values) kind.label,
  ];

  /// None: only a few thousand words have a level, so with one ticked most
  /// subjects would seem nearly empty.
  @override
  String? get startTag => null;

  @override
  String withoutStartTag(String count) => '';

  // The licence asks for its authors, a link and what was changed. Each
  // word links to its own page.
  @override
  List<CreditPart> get credits => const [
    (text: 'By the contributors of ', url: null),
    (text: 'English Wiktionary', url: 'https://en.wiktionary.org/'),
    (text: ', extracted by ', url: null),
    (text: 'Kaikki', url: 'https://kaikki.org/dictionary/Chinese/'),
    (text: ' and converted for this app, used under ', url: null),
    (text: WiktionaryLessons.licence, url: WiktionaryStore.licenceUrl),
    (text: '.', url: null),
  ];

  @override
  WiktionaryStore get store => WiktionaryStore.instance;

  @override
  Future<Map<String, List<WordFill>>?> lookUp(List<WordToFill> words) async {
    final found = await store.find({for (final word in words) word.word});
    if (found == null) return null;
    final (header, entries) = found;
    return {
      for (final word in words)
        word.key: WiktionaryLessons.fills(word, entries, language, header.tags),
    };
  }

  @override
  Future<List<WiktionaryWord>> newWords(
    WiktionaryIndex index,
    Set<String> codes,
    List<int> places,
    List<VocabGroup> saved,
  ) async => WiktionaryLessons.newWordsInBackground(
    await store.entries(places),
    language: language,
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
    required List<int> numbers,
    required int perLesson,
  }) => WiktionaryLessons.write(
    words,
    language: language,
    path: path,
    numbers: numbers,
    perLesson: perLesson,
    tags: index.tags,
  );
}
