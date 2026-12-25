/// The Korean Basic Dictionary's page: the tag page ([DictionaryTagsView])
/// with krdict's tags, credits and lessons.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/vocab_merge_record.dart';
import '../../../services/dictionary/tag_dictionary.dart';
import '../../../services/dictionary/word_fill.dart';
import '../../../views/dictionary_tags_view.dart';
import '../../language_support.dart';
import 'krdict_data.dart';
import 'krdict_index.dart';
import 'krdict_lessons.dart';
import 'krdict_store.dart';

/// Opened from *Import from* in the import screen, for Korean.
abstract final class KrdictView {
  /// Shows the page, and returns the lessons made, or null.
  static Future<List<GeneratedLesson>?> open(BuildContext context) =>
      DictionaryTagsView.open(context, KrdictDictionary());
}

/// krdict as the tag page shows it.
class KrdictDictionary extends TagDictionary<KrdictIndex, KrdictEntry> {
  @override
  String get name => KrdictLessons.folder;

  @override
  String get key => 'krdict';

  @override
  String get language => 'ko';

  @override
  String get about =>
      'A free Korean dictionary for learners, with English meanings and '
      'example sentences. Download it once to make lessons from its tags, '
      'such as beginner words, food or ordering food. It stays on this '
      'device and works offline.';

  @override
  String get searchHint => 'Search tags, e.g. food or 음식';

  @override
  List<String> get kindLabels => [
    for (final kind in KrdictTagKind.values) kind.label,
  ];

  @override
  String get startTag => KrdictTag.beginner;

  @override
  String withoutStartTag(String count) =>
      'No beginner words here. Untick beginner to see $count.';

  // The licence asks for its author and source wherever it is used.
  @override
  List<CreditPart> get credits => const [
    (text: 'The Korean Basic Dictionary (한국어기초사전) is by the ', url: null),
    (
      text: 'National Institute of Korean Language',
      url: KrdictStore.licenceUrl,
    ),
    (
      text:
          ', used under CC BY-SA 2.0 KR. It names its tags in Korean only: '
          'the English names were translated by AI for this app, and may be '
          'wrong.',
      url: null,
    ),
  ];

  @override
  KrdictStore get store => KrdictStore.instance;

  @override
  Future<Map<String, List<WordFill>>?> lookUp(List<WordToFill> words) async {
    final found = await store.find({for (final word in words) word.word});
    if (found == null) return null;
    final (header, entries) = found;
    return {
      for (final word in words)
        word.key: KrdictLessons.fills(word, entries, header.tags),
    };
  }

  @override
  Future<List<KrdictEntry>> newWords(
    KrdictIndex index,
    Set<String> codes,
    List<int> places,
    List<VocabGroup> saved,
  ) async => KrdictLessons.newWordsInBackground(
    await store.entries(places),
    saved: saved,
    limit: places.length,
  );

  @override
  List<GeneratedLesson> write(
    KrdictIndex index,
    List<KrdictEntry> words, {
    required List<String> path,
    required int first,
    required int perLesson,
  }) => KrdictLessons.write(
    words,
    path: path,
    first: first,
    perLesson: perLesson,
    tags: index.tags,
  );
}
