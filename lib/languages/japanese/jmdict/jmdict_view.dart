/// The JMdict page: the tag page ([DictionaryTagsView]) with JMdict's tags,
/// credits and lessons.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/vocab_merge_record.dart';
import '../../../services/dictionary/tag_dictionary.dart';
import '../../../services/dictionary/word_fill.dart';
import '../../../views/dictionary_tags_view.dart';
import '../../language_support.dart';
import 'jmdict_data.dart';
import 'jmdict_index.dart';
import 'jmdict_lessons.dart';
import 'jmdict_store.dart';

/// Opened from *Import from* in the import screen, for Japanese.
abstract final class JmdictView {
  /// Shows the page, and returns the lessons made, or null.
  static Future<List<GeneratedLesson>?> open(BuildContext context) =>
      DictionaryTagsView.open(context, JmdictDictionary());

  /// The tags of a kind shown before *Show all*.
  static const shownTags = DictionaryTagsView.shownTags;

  /// The choices of words per lesson.
  static const lessonSizes = DictionaryTagsView.lessonSizes;
}

/// JMdict as the tag page shows it.
class JmdictDictionary
    extends TagDictionary<JmdictIndex, (JmdictEntry, JmdictSense)> {
  @override
  String get name => JmdictLessons.folder;

  @override
  String get key => 'jmdict';

  @override
  String get language => 'ja';

  @override
  String get about =>
      'A free Japanese–English dictionary. Download it once to make lessons '
      'from its tags, such as food, polite or common words. It stays on this '
      'device and works offline.';

  @override
  String get searchHint => 'Search tags, e.g. food';

  @override
  List<String> get kindLabels => [
    for (final kind in JmdictTagKind.values) kind.label,
  ];

  @override
  String get startTag => JmdictTag.common.code;

  @override
  String withoutStartTag(String count) =>
      'No common words here. Untick common words to see $count.';

  // The licence asks for this wherever the dictionary is used.
  @override
  List<CreditPart> get credits => const [
    (text: 'JMdict is the property of the ', url: null),
    (
      text: 'Electronic Dictionary Research and Development Group',
      url: JmdictStore.licenceUrl,
    ),
    (
      text:
          ', used under its licence (CC BY-SA 4.0). Its example sentences '
          'are from the ',
      url: null,
    ),
    (text: 'Tatoeba Project', url: JmdictStore.examplesLicenceUrl),
    (text: ' (CC BY 2.0 FR).', url: null),
  ];

  @override
  JmdictStore get store => JmdictStore.instance;

  @override
  Future<Map<String, List<WordFill>>?> lookUp(List<WordToFill> words) async {
    final found = await store.find({
      for (final word in words) ...[
        word.word,
        ?JmdictLessons.suruNoun(word.word),
      ],
    });
    if (found == null) return null;
    final (header, entries) = found;
    return {
      for (final word in words)
        word.key: JmdictLessons.fills(word, entries, header.tags),
    };
  }

  @override
  Future<List<(JmdictEntry, JmdictSense)>> newWords(
    JmdictIndex index,
    Set<String> codes,
    List<int> places,
    List<VocabGroup> saved,
  ) async => JmdictLessons.newWordsInBackground(
    await store.entries(places),
    codes: codes,
    tags: index.tags,
    saved: saved,
    limit: places.length,
  );

  @override
  List<GeneratedLesson> write(
    JmdictIndex index,
    List<(JmdictEntry, JmdictSense)> words, {
    required List<String> path,
    required List<int> numbers,
    required int perLesson,
  }) => JmdictLessons.write(
    words,
    path: path,
    numbers: numbers,
    perLesson: perLesson,
    tags: index.tags,
  );
}
