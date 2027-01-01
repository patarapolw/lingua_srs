import 'dart:convert';

import '../../languages/language_support.dart';
import '../../models/ai_discussion_message.dart';
import '../../models/vocab_item.dart';
import '../yaml_parser_service.dart';
import 'lesson_ai_prompt.dart';
import 'split_update_suggestions.dart';

/// Changes to a word's own entry, suggested in its AI chat: a meaning or
/// reading that is wrong, and fields the word should have that are empty.
/// How the AI is asked for them, and how they are read out of an answer,
/// ready for `SplitUpdateDialog`. Changes are by [VocabSource.formFields]
/// name, and [meaningField] for the meaning.
class EntryChangeSuggestions {
  /// The key of the word's meaning among the changes.
  static const meaningField = 'meaning';

  /// How the collapsed block of suggested changes opens.
  static const summaryTag = '<details>\n<summary>Entry changes</summary>';

  /// The fields that may be filled in when [vocab] has none, by name, each
  /// with when a word has it and how it is written. An entry for one kanji
  /// has its on'yomi and kun'yomi, and any other what its language says
  /// ([LanguageSupport.aiEntryFields]).
  static Map<String, String> _fillable(VocabItem vocab, String language) =>
      vocab.isKanjiEntryIn(LanguageSupport.of(language))
      ? const {
          VocabSource.onyomiField:
              "the kanji's one or two most common on'yomi, in katakana",
          VocabSource.kunyomiField:
              "the kanji's one or two most common kun'yomi, in hiragana, with "
              'a dot before the '
              'okurigana (た.べる). A kanji '
              'nearly always read by its on\'yomi has none',
        }
      : LanguageSupport.of(language).aiEntryFields(vocab.targetWord, language);

  /// The names of the readings and forms of [vocab] that may be changed: those
  /// that may be filled in, those it has already, and *Also written*.
  static List<String> _fields(VocabItem vocab, String language) {
    final fillable = _fillable(vocab, language);
    return [
      for (final field in VocabSource.formFields)
        if (fillable.containsKey(field) ||
            field == VocabSource.variantsField ||
            vocab.formOf(field).trim().isNotEmpty)
          field,
    ];
  }

  /// The system prompt's part on suggesting changes to [vocab]: its entry as
  /// saved, when to suggest a change, and the YAML to write it in.
  static String instructions(VocabItem vocab, {required String language}) {
    final fields = _fields(vocab, language);
    final saved = {
      meaningField: vocab.translation,
      for (final field in fields) field: vocab.formOf(field),
    };
    final empty = {
      for (final MapEntry(:key, :value) in _fillable(vocab, language).entries)
        if (vocab.formOf(key).trim().isEmpty) key: value,
    };
    return [
      'The saved entry of "${vocab.targetWord}": ${jsonEncode(saved)}.',
      'Check this entry silently before every answer, whatever the question '
          'is about:',
      '- The saved meaning: is it a sense "${vocab.targetWord}" really has, '
          'and the one its example sentences use?',
      '- Each saved reading or form: work out yourself how this word is read '
          'and written, then compare. A saved reading is no evidence: it may '
          'be that of the same characters in another word. Never teach a '
          'reading only because it is saved.',
      if (empty.isNotEmpty) ...[
        '- Each empty field, which is missing when this word has one:',
        for (final MapEntry(:key, :value) in empty.entries)
          '  - `$key`: $value',
      ],
      'When a value is wrong or missing, you must end the answer with the '
          'block below, also when the question does not touch on it. When '
          'none is, never mention the check, not even that the entry is fine, and leave '
          'the block out. '
          'Never suggest a change only to reword a value that is right, to '
          'add synonyms or nuances, or to write a reading in another '
          'notation, and leave out what is rare or what you are not sure of: the '
          'entry need not be complete. A sense that '
          'the saved meaning does not cover is not a mistake in it. When the '
          'saved meaning is a wrong sense, the change is the meaning it '
          'should be corrected to. Do not repeat a change suggested earlier '
          'in this conversation unless the learner asks.',
      'In the answer, say in one short sentence what is wrong or missing. '
          'Then, after its text, put this collapsed block in exactly this '
          'format, with the blank lines, and with only the fields to change, '
          'each with its whole new value, never blank. `$meaningField` is '
          'short, like a dictionary gloss. Separate alternatives of a '
          'reading or form with " / ". Quote every value.',
      '$summaryTag\n'
          '\n'
          '```yaml\n'
          'entry_changes:\n'
          '${[
            for (final field in [meaningField, ...fields]) '  $field: "..."\n',
          ].join()}'
          '```\n'
          '\n'
          '</details>',
      'The learner can then edit the changes and save them.',
    ].join('\n');
  }

  /// A note for the newest question of [history], naming the fields of
  /// [vocab] that are empty and may be filled in, and the other forms it has,
  /// such as its Hanja, which may be those of another word: the AI often
  /// passes over them when only the system prompt asks. Left out are those an
  /// earlier answer suggested, which the learner may not have wanted. Null
  /// when none is left.
  static String? reminder(
    VocabItem vocab, {
    required String language,
    required List<AiDiscussionMessage> history,
  }) {
    final suggested = {
      for (final message in history)
        if (message.role == 'assistant')
          ...fromAnswer(message.content, language: language).keys,
    };
    final open = {
      for (final MapEntry(:key, :value) in _fillable(vocab, language).entries)
        if (!suggested.contains(key)) key: value,
    };
    final empty = [
      for (final MapEntry(:key, :value) in open.entries)
        if (vocab.formOf(key).trim().isEmpty) '`$key` ($value)',
    ];
    // Not the readings: asked about one that is right, the AI only remarks
    // on it.
    final saved = [
      for (final MapEntry(:key, :value) in open.entries)
        if (_writtenForms.contains(key) && vocab.formOf(key).trim().isNotEmpty)
          '`$key` "${vocab.formOf(key).trim()}" ($value)',
    ];
    if (empty.isEmpty && saved.isEmpty) return null;
    return [
      '[Entry check:',
      if (empty.isNotEmpty)
        'the entry of "${vocab.targetWord}" has no ${empty.join(' and no ')}. '
            'Does this word have one that is not the same as the word itself?',
      if (saved.isNotEmpty)
        'the entry of "${vocab.targetWord}" has the ${saved.join(' and the ')}. '
            'Is it that of another word written or read alike, or otherwise '
            'wrong, for the meaning "${vocab.translation}"?',
      'If so, end the answer with the entry_changes block, whatever the '
          'question is. If not, do not mention this.]',
    ].join(' ');
  }

  /// The forms that say how a word is written, not how it is read.
  static const _writtenForms = {
    VocabSource.simplifiedField,
    VocabSource.traditionalField,
    VocabSource.hanjaField,
    VocabSource.kanjiField,
  };

  /// The changes suggested in an AI [answer]: those of the first fenced code
  /// block whose root is `entry_changes:`. Empty if there is none, or if it
  /// cannot be read.
  static Map<String, String> fromAnswer(
    String answer, {
    required String language,
  }) {
    final yaml = LessonAiPrompt.yamlBlock(answer, root: 'entry_changes');
    if (yaml == null) return const {};
    try {
      return YamlParserService.parseEntryChanges(yaml, language: language);
    } on FormatException {
      return const {};
    }
  }

  /// Those of [changes] that fit [vocab]. Left out are a form that only
  /// repeats the word, a field the word doesn't have, a romanization given as
  /// a reading ([LanguageSupport.isRomanized]), and a Simplified, Traditional
  /// or *Also written* form the word has already ([_newForms]).
  static Map<String, String> usable(
    Map<String, String> changes,
    VocabItem vocab, {
    required String language,
  }) {
    if (changes.isEmpty) return const {};
    final support = LanguageSupport.of(language);
    final fields = _fields(vocab, language);
    final usable = <String, String>{};
    for (final MapEntry(key: field, :value) in changes.entries) {
      if (field == meaningField) {
        usable[field] = value;
        continue;
      }
      if (!fields.contains(field) || value == vocab.targetWord.trim()) continue;
      if (field == VocabSource.readingField && support.isRomanized(value)) {
        continue;
      }
      final text = _newForms(field, value, vocab, changes);
      if (text.isNotEmpty) usable[field] = text;
    }
    return usable;
  }

  /// [value], suggested for [field], without what [vocab] has already: empty
  /// when nothing is left. *Also written* loses each alternative that is the
  /// word or another of its forms, saved or among [changes]. A Simplified or
  /// Traditional form is dropped whole when each alternative is the word, or,
  /// while the field is empty, another saved form; one that replaces a wrong
  /// form is kept. Any other field is returned as it is.
  static String _newForms(
    String field,
    String value,
    VocabItem vocab,
    Map<String, String> changes,
  ) {
    final isVariants = field == VocabSource.variantsField;
    if (!isVariants &&
        field != VocabSource.simplifiedField &&
        field != VocabSource.traditionalField) {
      return value;
    }
    final known = {
      vocab.targetWord.trim(),
      if (isVariants || vocab.formOf(field).trim().isEmpty)
        for (final other in {..._writtenForms, VocabSource.variantsField})
          if (other != field) ...[
            ...VocabItem.variantsOf(vocab.formOf(other)),
            if (isVariants) ...VocabItem.variantsOf(changes[other] ?? ''),
          ],
    };
    final forms = VocabItem.variantsOf(value);
    final fresh = [
      for (final form in forms)
        if (!known.contains(form)) form,
    ];
    if (fresh.length == forms.length) return value;
    return isVariants
        ? fresh.join(VocabItem.variantsSeparator)
        : fresh.isEmpty
        ? ''
        : value;
  }

  /// [changes] as `SplitUpdateDialog` fills them in.
  static SplitUpdateSuggestion asUpdate(Map<String, String> changes) =>
      SplitUpdateSuggestion(
        meaning: changes[meaningField],
        reading: changes[VocabSource.readingField],
        forms: {
          for (final MapEntry(:key, :value) in changes.entries)
            if (key != meaningField && key != VocabSource.readingField)
              key: value,
        },
      );

  /// Whether [vocab] has each of [changes] as it is saved now.
  static bool areSaved(Map<String, String> changes, VocabItem vocab) =>
      changes.entries.every(
        (change) =>
            change.value ==
            (change.key == meaningField
                    ? vocab.translation
                    : vocab.formOf(change.key))
                .trim(),
      );
}
