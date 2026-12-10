/// Lesson files for tests. Tests are in Japanese unless they are about
/// another language (AGENTS.md), so the helpers here and in
/// `app_harness.dart` and `shared_vocab_fixtures.dart` default to it.
library;

/// A lesson of [language] named [title] whose sections are [words], each
/// `(word, reading, meaning)`; an empty reading is left out.
String lessonOfWords(
  String title,
  String language,
  Map<String, List<(String, String, String)>> words, {
  Map<String, String> extra = const {},
}) {
  final yaml = StringBuffer(
    '---\ntarget: $language\nmeaning: en\nvocabulary:\n',
  );
  for (final MapEntry(key: section, value: entries) in words.entries) {
    yaml.write('  $section:\n');
    for (final (word, reading, meaning) in entries) {
      yaml.write('    - target: $word\n');
      if (reading.isNotEmpty) yaml.write('      reading: $reading\n');
      yaml.write('      meaning: $meaning\n');
      for (final MapEntry(:key, :value) in extra.entries) {
        yaml.write('      $key: $value\n');
      }
    }
  }
  yaml.write('---\n# $title\n');
  return yaml.toString();
}
