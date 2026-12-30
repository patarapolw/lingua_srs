import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reads of every language's lessons (`AppProvider.lessons`) in screens and
/// widgets. What the person sees and studies is of the language picked in
/// the language switch (`activeLessons`), so that languages never mix
/// (AGENTS.md, *State that belongs to a language*). These files read every
/// language's lessons for a reason: to find a lesson or word by id, to count
/// a sentence's uses across the library, to tell an empty library, or to find
/// the lessons a file imported before is in.
const _allowed = {
  'lib/views/ai/ai_discussion_dialog.dart': 3,
  'lib/views/lesson/lesson_detail_view.dart': 1,
  'lib/views/lesson/lesson_list_view.dart': 1,
  'lib/views/lesson/lesson_reader_view.dart': 3,
  'lib/views/sentence_pool_view.dart': 1,
  'lib/views/vocab/vocab_edit_dialog.dart': 6,
  'lib/views/vocab/vocab_pool_view.dart': 1,
  'lib/views/yaml_import_view/sources.dart': 2,
};

/// `provider.lessons` or `context.read<AppProvider>().lessons`, also with
/// the `.lessons` on the next line.
final _lessonsRead = RegExp(r'(\bprovider|AppProvider>\(\))\s*\.lessons\b');

/// Uses of the key that joins variants the language switch keeps apart
/// (`AiQuestionSuggestions.learnerKey`, `Lesson.aiInstructionsKeyOf`):
/// Mandarin's regions share `zh` (#340). Only AI state is kept by it: the AI
/// instructions by language, typed questions, suggested-question taps and
/// the question-offer log, and the screens that edit or name the AI instructions. Everything else
/// is kept as the switch keeps it, by `Lesson.languageKey`.
const _learnerKeyAllowed = {
  'lib/models/lesson.dart': 1,
  'lib/providers/app_provider/languages.dart': 1,
  'lib/providers/app_provider/settings.dart': 2,
  'lib/services/ai/ai_question_suggestions.dart': 2,
  'lib/services/ai/suggested_question_taps.dart': 3,
  'lib/services/ai/typed_questions.dart': 3,
  'lib/views/ai/ai_discussion_dialog.dart': 2,
  'lib/views/ai/ai_settings_dialog.dart': 1,
  'lib/views/settings_view.dart': 4,
};

/// A call of either.
final _learnerKeyUse = RegExp(r'\b(learnerKey|aiInstructionsKeyOf)\(');

/// How often [pattern] is in each Dart file under [roots], leaving out
/// lines that are comments when [skipComments].
Map<String, int> _uses(
  RegExp pattern,
  List<String> roots, {
  bool skipComments = false,
}) {
  final found = <String, int>{};
  for (final root in roots) {
    for (final entity in Directory(root).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      var text = entity.readAsStringSync();
      if (skipComments) {
        text = text
            .split('\n')
            .where((line) => !line.trimLeft().startsWith('//'))
            .join('\n');
      }
      final count = pattern.allMatches(text).length;
      if (count > 0) found[path] = count;
    }
  }
  return found;
}

void main() {
  test(
    'screens show the language picked in the switch, except where allowed',
    () {
      expect(
        _uses(_lessonsRead, ['lib/views', 'lib/widgets']),
        _allowed,
        reason:
            'Show and study the lessons of the language picked in the switch '
            '(activeLessons). If a new read of every language\'s lessons is '
            'needed, such as a lookup by id, add it to _allowed with the '
            'reason; when one goes, lower its count.',
      );
    },
  );

  test("only AI state is kept by the key that joins Mandarin's regions", () {
    expect(
      _uses(_learnerKeyUse, ['lib'], skipComments: true),
      _learnerKeyAllowed,
      reason:
          'Key state as the language switch does (Lesson.languageKey). '
          'learnerKey and aiInstructionsKeyOf are for AI state only (#340); '
          'a new AI use goes in _learnerKeyAllowed, and a language joins its '
          'variants in its LanguageSupport.aiInstructionsKey.',
    );
  });
}
