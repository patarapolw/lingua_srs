/// *Add kanji card…* in the word editor's ⋮ menu: makes an entry of one of
/// the word's Han characters, in any language written with them.
///
/// It needs no AI, no network and no download. The entry is filled in with
/// what the word says of the character, and for Chinese also with what the
/// dictionary says, if it is on the device. The learner writes the rest.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../languages/language_support.dart';
import '../../languages/word_characters.dart';
import '../../models/lesson.dart';
import '../../models/vocab_item.dart';
import '../../providers/app_provider.dart';
import '../../services/dictionary/word_fill.dart';
import '../../services/yaml_parser_service.dart';
import 'vocab_edit_dialog.dart';

/// The characters of [vocab] that can have a card; none for one that is a
/// character itself.
List<WordCharacter> charactersOfWord(
  VocabItem vocab,
  LanguageSupport language,
) => vocab.isCharacterEntry
    ? const []
    : language.wordCharacters(
        word: vocab.targetWord,
        reading: vocab.reading,
        simplified: vocab.simplified,
        traditional: vocab.traditional,
        hanja: vocab.hanja,
        kanji: vocab.kanji,
      );

/// Asks which character of [vocab] to add, and opens the word editor on it as
/// a new entry of [lesson]. Completes with the entry once saved, else null.
Future<VocabItem?> addCharacterCard(
  BuildContext context,
  VocabItem vocab,
  Lesson lesson,
) async {
  final provider = context.read<AppProvider>();
  final support = LanguageSupport.of(lesson.targetLanguage);
  final picked = await showDialog<WordCharacter>(
    context: context,
    builder: (_) => CharacterPickerDialog(
      title: 'Add ${support.characterName} card',
      characters: charactersOfWord(vocab, support),
      isAdded: (character) =>
          provider.characterEntry(character, lesson.languageKey) != null,
      language: lesson.targetLanguage,
    ),
  );
  if (picked == null) return null;
  final fill = await _fillOf(picked, lesson, support);
  if (!context.mounted) return null;
  final entry = characterEntryOf(picked, lesson, fill: fill);
  final saved = await VocabEditDialog.show(
    context,
    entry,
    lessonId: lesson.id,
    isNew: true,
  );
  if (saved != true) return null;
  await provider.addVocabToLesson(lesson.id, entry);
  return entry;
}

/// The likeliest meaning the dictionary on the device has for [character],
/// read as in the word. Null when it has none, or isn't downloaded, or the
/// language's dictionary is of words only.
Future<WordFill?> _fillOf(
  WordCharacter character,
  Lesson lesson,
  LanguageSupport support,
) async {
  if (!support.charactersAreWords) return null;
  final dictionary = support.wordDictionary(lesson.targetLanguage);
  if (dictionary == null ||
      (lesson.hasMeaningLanguage &&
          Lesson.languageCodeOf(lesson.meaningLanguage) !=
              dictionary.meaningLanguage)) {
    return null;
  }
  final word = WordToFill(
    character.character,
    reading: character.reading,
    forms: {
      if (character.traditional.isNotEmpty)
        'traditional': character.traditional,
    },
  );
  try {
    return (await dictionary.lookUp([word]))?[word.key]?.firstOrNull;
  } catch (_) {
    // A damaged file: the card is made without it.
    return null;
  }
}

/// The new entry of [character] in [lesson], in the lesson's section of
/// characters or a new one, filled in from the word and from [fill].
@visibleForTesting
VocabItem characterEntryOf(
  WordCharacter character,
  Lesson lesson, {
  WordFill? fill,
}) {
  final support = LanguageSupport.of(lesson.targetLanguage);
  final sections = support.characterSections;
  final path =
      lesson.vocabularies
          .map((vocab) => vocab.effectiveSectionPath)
          .where(
            (path) =>
                path.isNotEmpty &&
                sections.contains(path.last.trim().toLowerCase()),
          )
          .firstOrNull ??
      [sections.first];
  String filled(String own, String key) =>
      own.isNotEmpty ? own : YamlParserService.formText(fill?.entry[key] ?? '');
  return VocabItem(
    targetWord: character.character,
    translation: fill?.meaning ?? '',
    reading: filled(character.reading, support.readingKey),
    kunyomi: character.kunyomi,
    simplified: filled(character.simplified, 'simplified'),
    traditional: filled(character.traditional, 'traditional'),
    // Its source and licence are in the note.
    notes: fill?.entry['notes'] as String? ?? '',
    pos: path.last,
    sectionPath: [...path],
  );
}

/// The characters of a word to pick one from, each with how the word reads
/// it. One that has a card already can't be picked.
class CharacterPickerDialog extends StatelessWidget {
  const CharacterPickerDialog({
    super.key,
    required this.title,
    required this.characters,
    required this.isAdded,
    required this.language,
  });

  final String title;
  final List<WordCharacter> characters;
  final bool Function(String character) isAdded;
  final String language;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(title),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final character in characters)
                _tile(context, theme, character),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, ThemeData theme, WordCharacter character) {
    final added = isAdded(character.character);
    final reading = character.kunyomi.isNotEmpty
        ? character.kunyomi
        : LanguageSupport.of(language)
              .displayReading(character.reading, language);
    return ListTile(
      key: ValueKey('character-${character.character}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      enabled: !added,
      leading: Text(
        character.character,
        style: theme.textTheme.headlineMedium?.copyWith(
          color: added ? theme.disabledColor : theme.colorScheme.primary,
        ),
      ),
      title: Text(reading.isEmpty ? 'Add card' : reading),
      subtitle: added ? const Text('Already in your lessons') : null,
      trailing: Icon(added ? Icons.check : Icons.chevron_right),
      onTap: () => Navigator.pop(context, character),
    );
  }
}
