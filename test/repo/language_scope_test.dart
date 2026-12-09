import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reads of every language's lessons (`AppProvider.lessons`) in screens and
/// widgets. What the person sees and studies is of the language picked in
/// the language switch (`activeLessons`), so that languages never mix
/// (AGENTS.md, *State that belongs to a language*). These files read every
/// language's lessons for a reason: to find a lesson or word by id, to count
/// a sentence's uses across the library, or to tell an empty library.
const _allowed = {
  'lib/views/ai/ai_discussion_dialog.dart': 3,
  'lib/views/lesson/lesson_detail_view.dart': 1,
  'lib/views/lesson/lesson_list_view.dart': 1,
  'lib/views/lesson/lesson_reader_view.dart': 3,
  'lib/views/sentence_pool_view.dart': 1,
  'lib/views/vocab/vocab_edit_dialog.dart': 6,
  'lib/views/vocab/vocab_pool_view.dart': 1,
};

/// `provider.lessons` or `context.read<AppProvider>().lessons`, also with
/// the `.lessons` on the next line.
final _lessonsRead = RegExp(r'(\bprovider|AppProvider>\(\))\s*\.lessons\b');

void main() {
  test(
    'screens show the language picked in the switch, except where allowed',
    () {
      final found = <String, int>{};
      for (final root in ['lib/views', 'lib/widgets']) {
        for (final entity in Directory(root).listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final path = entity.path.replaceAll(r'\', '/');
          final count = _lessonsRead
              .allMatches(entity.readAsStringSync())
              .length;
          if (count > 0) found[path] = count;
        }
      }

      expect(
        found,
        _allowed,
        reason:
            'Show and study the lessons of the language picked in the switch '
            '(activeLessons). If a new read of every language\'s lessons is '
            'needed, such as a lookup by id, add it to _allowed with the '
            'reason; when one goes, lower its count.',
      );
    },
  );
}
