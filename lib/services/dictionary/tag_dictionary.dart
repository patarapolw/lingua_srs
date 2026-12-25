/// What the tag page (`DictionaryTagsView`) asks of a dictionary whose tags
/// lessons are made from (JMdict, krdict).
library;

import '../../languages/language_support.dart';
import '../../models/vocab_merge_record.dart';
import 'dictionary_file.dart';
import 'dictionary_store.dart';
import 'word_fill.dart';

/// A piece of a dictionary's credit, linked to [url] when it has one.
typedef CreditPart = ({String text, String? url});

/// A dictionary whose tags lessons are made from, with its download
/// ([store]) and the lessons it writes. [I] is its index of tags and [W] a
/// word it makes a lesson of.
abstract class TagDictionary<I extends DictionaryIndex, W> {
  /// Its name: the page's title (`JMdict`).
  String get name;

  /// The lessons' top folder. A dictionary with several languages has one for
  /// each: lessons in the same folder with the same name are one lesson,
  /// whatever their languages.
  String get folder => name;

  /// What the keys of the page's widgets start with (`jmdict`), for tests.
  String get key;

  /// The language of its words and lessons (`ja`).
  String get language;

  /// What it is, shown before it is downloaded.
  String get about;

  /// An example in the search field (`Search tags, e.g. food`).
  String get searchHint;

  /// The heading of each kind of tag, by [DictionaryTag.kindIndex].
  List<String> get kindLabels;

  /// The tag ticked when the page opens, or null: most of a tag's words are
  /// rare ones, and with this ticked, picking a subject gives the words to
  /// learn first (JMdict's common words).
  String? get startTag;

  /// What the page says when the tags find no word with [startTag] ticked,
  /// while [count] words would without it.
  String withoutStartTag(String count);

  /// Who made it and its licence, which the page shows under its name.
  List<CreditPart> get credits;

  DictionaryStore<Object?, I, Object?> get store;

  /// The language of its meanings, a code: it can't fill in the words of a
  /// lesson whose meanings are in another.
  String get meaningLanguage => 'en';

  /// What the dictionary has for each of [words], by [WordToFill.key], the
  /// likeliest meaning first; empty for a word it doesn't have. Null when it
  /// isn't downloaded.
  Future<Map<String, List<WordFill>>?> lookUp(List<WordToFill> words);

  /// The words of the entries at [places] ([DictionaryIndex.matching]) that
  /// lessons can have: not in [saved] yet, nor duplicates of a saved word.
  /// Runs off the UI where it can.
  Future<List<W>> newWords(
    I index,
    Set<String> codes,
    List<int> places,
    List<VocabGroup> saved,
  );

  /// Lessons of [perLesson] words each, in order, in the folder [path], their
  /// names counting from [first] (`DictionaryLessons.split`).
  List<GeneratedLesson> write(
    I index,
    List<W> words, {
    required List<String> path,
    required int first,
    required int perLesson,
  });
}
