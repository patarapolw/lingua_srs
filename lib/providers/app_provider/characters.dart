part of '../app_provider.dart';

/// Single Han characters apart from words (#211): entries of the section of
/// characters, and the migration of those saved before it was `character:`.
mixin _CharactersArea on _AppProviderState {
  /// Brings the character entries saved before #211 up to date, and says whether anything changed:
  ///
  /// - an entry in the section of characters of its lesson's language, or
  ///   in the one it had before (`kanji`, `hanzi`, `hanja` …), is marked as
  ///   a character ([VocabItem.isCharacter]);
  /// - that section is named `character`;
  /// - one whose id was made from its word and meaning as a word's is
  ///   given a character's ([YamlParserService.generatedVocabId]), so it is
  ///   never the word written the same way. An `id` written in the file, or
  ///   one given in the app, stays.
  ///
  /// A character that shared its cards with such a word keeps a copy of
  /// them, progress included, with card ids made from the word's, so that
  /// every device splits them alike. Entries of one character still share
  /// one set of cards.
  ///
  /// Nothing is saved here. Run again, it changes nothing.
  @override
  bool _migrateCharacterEntries() {
    var changed = false;
    // Old id → the character entries to move off it.
    final moving = <String, List<(VocabItem, String)>>{};
    for (final lesson in _lessons) {
      final support = LanguageSupport.of(lesson.targetLanguage);
      for (final vocab in lesson.vocabularies) {
        if (!vocab.isCharacter &&
            vocab.categoryLabels.any(support.isCharacterSection)) {
          vocab.isCharacter = true;
          changed = true;
        }
        if (!vocab.isCharacter) continue;
        final section = YamlParserService.withCharacterSection(
          vocab.sectionPath,
          support,
        );
        if (!_sameNames(section, vocab.sectionPath)) {
          vocab.sectionPath = section;
          changed = true;
        }
        if (support.isCharacterSection(vocab.pos) &&
            vocab.pos != LanguageSupport.characterSection) {
          vocab.pos = LanguageSupport.characterSection;
          changed = true;
        }
        if (vocab.idIsExplicit) continue;
        final asWord = YamlParserService.generatedVocabId(
          lesson.targetLanguage,
          vocab.targetWord,
          vocab.translation,
        );
        if (vocab.id != asWord) continue;
        final asCharacter = YamlParserService.generatedVocabId(
          lesson.targetLanguage,
          vocab.targetWord,
          vocab.translation,
          isCharacter: true,
        );
        moving.putIfAbsent(vocab.id, () => []).add((vocab, asCharacter));
      }
    }
    if (moving.isEmpty) return changed;
    // The ids words still have, after the characters move off them.
    final wordIds = {
      for (final vocab in _lessons.expand((lesson) => lesson.vocabularies))
        if (!vocab.isCharacter) vocab.id,
    };
    for (final MapEntry(key: oldId, value: entries) in moving.entries) {
      // One copy for every entry of the character that shares the cards.
      final copies = <SharedVocab, SharedVocab>{};
      for (final (vocab, newId) in entries) {
        if (wordIds.contains(oldId)) {
          vocab.shared = copies.putIfAbsent(
            vocab.shared,
            () => vocab.shared.copyWithProgress(
              (cardId) => const Uuid().v5(
                Namespace.url.value,
                '$cardId/${LanguageSupport.characterSection}',
              ),
            ),
          );
        }
        vocab.id = newId;
      }
    }
    return true;
  }
}
