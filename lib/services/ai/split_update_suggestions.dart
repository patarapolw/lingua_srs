import 'dart:convert';

import '../../models/ai_discussion_message.dart';
import '../../models/vocab_split_record.dart';
import 'new_word_suggestions.dart';
import 'vocab_ai_service.dart';

/// One word of a split as the AI reads it for [SplitUpdateSuggestions]: its
/// word, meaning, reading and other forms, its part of speech, its
/// text-to-speech text, and the hint its card shows.
typedef SplitWord = ({SplitSense sense, String pos, String tts, String hint});

/// What an AI suggests changing after a sense was split off a word (#478),
/// for the learner to accept or edit. A field the AI left out, or that must
/// not be blank and came back blank, is null: it stays as it is.
class SplitUpdateSuggestion {
  const SplitUpdateSuggestion({
    this.meaning,
    this.reading,
    this.forms = const {},
    this.tts,
    this.hint,
    this.newWordHint,
    this.examples = const {},
  });

  /// The original's meaning without the split-off sense.
  final String? meaning;

  /// The reading of the original's own sense.
  final String? reading;

  /// The original's other forms by [SplitSense.formFields] name, only those
  /// it has; blank for a form only the new word has.
  final Map<String, String> forms;

  /// What a voice says for the original, when its word alone may be read as
  /// the new word is.
  final String? tts;

  /// The front hints that tell the two words apart, for the original and for
  /// the new word.
  final String? hint;
  final String? newWordHint;

  /// By the id of each example the AI was given: whether it uses only the
  /// new word's sense, so the original can lose it.
  final Map<String, bool> examples;
}

/// Asks an AI how to change a word after a sense was split off it (#478),
/// and reads its reply.
class SplitUpdateSuggestions {
  /// The request. [examples] are those both words have, with the original's
  /// marking, numbered from 1 in the order given; those past
  /// [NewWordSuggestions.maxSavedExamples] are not sent.
  static List<AiDiscussionMessage> messages({
    required String targetLanguage,
    required String meaningLanguage,
    required SplitWord original,
    required SplitWord newWord,
    required List<String> examples,
  }) {
    // Decided here, not left to the AI, which then gave no hints.
    final alike = _alike(original, newWord);
    final format = jsonEncode({
      'meaning': '...',
      'reading': '...',
      'forms': {'<name>': '...'},
      'tts': '...',
      if (alike) ...{'hint': '...', 'new_word_hint': '...'},
      'examples_of_new_word_only': [1, 3],
    });
    return [
      AiDiscussionMessage(
        role: 'system',
        content: [
          'You help a learner of $targetLanguage, whose language is '
              '$meaningLanguage, tidy up their flashcards. One sense of the '
              'word ORIGINAL was just saved as a word of its own, NEW. '
              'ORIGINAL still has the details of both. Suggest how to change '
              'it so that the two words do not overlap.',
          'Reply with only a JSON object, in exactly this format: $format',
          '`meaning`: the meaning of ORIGINAL without the sense of NEW, in '
              '$meaningLanguage. Take out only what NEW covers and keep the '
              'wording of the rest; when nothing overlaps, repeat it as it '
              'is. Never leave it blank.',
          '`reading`: the reading of the sense ORIGINAL keeps, in the '
              'notation its reading is saved in. When it lists several, keep '
              'only those of that sense. Leave it out when ORIGINAL has no '
              'reading.',
          '`forms`: only the forms ORIGINAL has, by the same names, each '
              'without what belongs only to NEW, and with the rest as it is '
              'written.',
          '`tts`: only when the two words are written alike but read '
              'differently, or ORIGINAL has a `tts`: a short text in '
              '$targetLanguage that a text-to-speech voice reads as '
              'ORIGINAL is read, such as the kana of a Japanese word in '
              'kanji. Leave it out when unsure.',
          if (alike)
            '`hint` and `new_word_hint`: always give both, since the two '
                'words are written alike: 1 to 3 words in $meaningLanguage, '
                'shown on the front of the card of ORIGINAL and of NEW so '
                'that the learner knows which is asked. The learner then has '
                'to recall the meaning, so a hint must not give it away: use '
                'no word of either meaning, no synonym and no reading. Name '
                'what the sense is about, or where it is used: "fruit" and '
                '"body part" for "pear" and "stomach", "with a pen" and '
                '"clothing" for "to write" and "to put on (a hat)".',
          '`examples_of_new_word_only`: the numbers of the example sentences '
              'that use the word only in the sense of NEW, judged by what the '
              'word means, and how it is read, in that sentence. Leave out '
              'those that use the sense ORIGINAL keeps, and those that could '
              'be either.',
        ].join('\n\n'),
      ),
      AiDiscussionMessage(
        role: 'user',
        content: [
          'ORIGINAL: ${jsonEncode(_describe(original))}',
          'NEW: ${jsonEncode(_describe(newWord))}',
          if (examples.isNotEmpty)
            NewWordSuggestions.savedExamplesList(original.sense.word, examples),
        ].join('\n\n'),
      ),
    ];
  }

  /// Whether the two words are written alike, so that each needs a hint.
  static bool _alike(SplitWord a, SplitWord b) =>
      a.sense.word.trim() == b.sense.word.trim();

  static Map<String, dynamic> _describe(SplitWord word) => {
    ...word.sense.toJson(),
    if (word.pos.isNotEmpty) 'part_of_speech': word.pos,
    if (word.tts.isNotEmpty) 'tts': word.tts,
    if (word.hint.isNotEmpty) 'hint': word.hint,
  };

  /// The suggestion in a reply to [messages]. [exampleIds] are the ids of
  /// the examples given there, in the same order. Throws a
  /// [FormatException] for a reply that is not a JSON object.
  static SplitUpdateSuggestion parse(
    String reply, {
    required SplitWord original,
    required SplitWord newWord,
    required List<String> exampleIds,
  }) {
    final json = jsonDecode(reply);
    if (json is! Map) throw const FormatException('Expected a JSON object.');
    final alike = _alike(original, newWord);
    // Narrowed, never added: a word may have none because its language needs
    // none, and the AI then gives a romanization (들다 "deulda").
    final hasReading = original.sense.reading.isNotEmpty;
    final forms = json['forms'];
    final numbers = json['examples_of_new_word_only'];
    return SplitUpdateSuggestion(
      meaning: _text(json['meaning']),
      reading: hasReading ? _text(json['reading']) : null,
      forms: {
        if (forms is Map)
          for (final field in original.sense.forms.keys)
            if (forms[field] case final String form) field: form.trim(),
      },
      tts: _text(json['tts']),
      hint: alike ? _hint(json['hint']) : null,
      newWordHint: alike ? _hint(json['new_word_hint']) : null,
      examples: {
        // Without a list, the ticks stay as they are.
        if (numbers is List)
          for (final (index, id)
              in exampleIds.take(NewWordSuggestions.maxSavedExamples).indexed)
            id: numbers.contains(index + 1),
      },
    );
  }

  static String? _text(Object? value) {
    final text = value is String ? value.trim() : '';
    return text.isEmpty ? null : text;
  }

  static String? _hint(Object? value) => _text(VocabAiPrompts.cleanHint(value));
}
