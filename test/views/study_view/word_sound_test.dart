import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// How a word sounds, under it on the back of its card (#675).
void main() {
  setUpAppHarness();

  Future<AppProvider> openReview(
    WidgetTester tester,
    Size size, {
    required String word,
    required String notes,
    String language = 'fr',
    bool on = true,
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: $language
meaning: en
title: Words
vocabulary:
  nouns:
    - target: $word
      meaning: a meaning
      notes: |-
        $notes
'''),
    ))!;
    if (on) await tester.runAsync(() => provider.toggleWordSound(language));
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    return provider;
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
  }

  final ipaSwitch = find.byKey(const ValueKey('pronunciation-vocabulary-ipa'));

  Future<void> showAnswer(WidgetTester tester) async {
    final button = find.text('Show Answer').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  final sound = find.byKey(const ValueKey('back-sound'));

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('is on the back only, under the word ($name)', (tester) async {
      await openReview(tester, size, word: 'maison', notes: 'IPA: /mɛ.zɔ̃/');
      expect(find.text('/mɛ.zɔ̃/'), findsNothing);

      await showAnswer(tester);

      expect(tester.widget<Text>(sound).data, '/mɛ.zɔ̃/');
      expect(
        tester.getRect(sound).top,
        greaterThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('back-word'))).bottom,
        ),
      );
      expect(
        tester.getRect(sound).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('a meaning')).top),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long one wraps on a phone', (tester) async {
    await openReview(
      tester,
      const Size(360, 640),
      word: 'enseignant-chercheur en linguistique',
      notes: 'IPA: /ɑ̃.sɛ.ɲɑ̃.ʃɛʁ.ʃœʁ ɑ̃ lɛ̃.ɡɥis.tik ɑ̃ lɛ̃.ɡɥis.tik/',
    );
    await showAnswer(tester);
    expect(tester.getRect(sound).right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a word whose notes don\'t say it has no line', (tester) async {
    await openReview(
      tester,
      const Size(360, 640),
      word: 'maison',
      notes: 'My own note',
    );
    await showAnswer(tester);
    expect(sound, findsNothing);
  });

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('unfolded', const Size(750, 832)),
    ('on its side', const Size(832, 750)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('is off until switched on in the menu ($name)', (tester) async {
      final provider = await openReview(
        tester,
        size,
        word: 'maison',
        notes: 'IPA: /mɛ.zɔ̃/',
        on: false,
      );
      await openMenu(tester);
      await tester.ensureVisible(ipaSwitch);
      await tester.tap(ipaSwitch, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(provider.showWordSound('fr'), isFalse, reason: 'on the front');
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await showAnswer(tester);
      expect(sound, findsNothing);

      await openMenu(tester);
      expect(find.text('Pronunciation cue'), findsOneWidget);
      expect(find.text('RR'), findsNothing);
      expect(find.text('Sentence'), findsNothing);
      await tester.ensureVisible(ipaSwitch);
      await tester.pumpAndSettle();
      final rect = tester.getRect(ipaSwitch);
      expect(rect.right, lessThanOrEqualTo(size.width));
      expect(rect.bottom, lessThanOrEqualTo(size.height));
      await tester.tap(ipaSwitch);
      await tester.pumpAndSettle();
      expect(sound, findsOneWidget);

      await tester.tap(ipaSwitch);
      await tester.pumpAndSettle();
      expect(sound, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the switch covers the dictionary\'s notes, not one\'s own', (
    tester,
  ) async {
    final provider = await openReview(
      tester,
      const Size(360, 640),
      word: 'maison',
      notes: [
        '```wiktionary maison',
        'grammar: maison f',
        'ipa: /mɛ.zɔ̃/',
        '```',
        '',
        'IPA: [mine]',
      ].join('\n        '),
      on: false,
    );
    await showAnswer(tester);
    Finder noted(String text) =>
        find.textContaining(text, findRichText: true, skipOffstage: false);
    expect(sound, findsNothing);
    expect(noted('IPA: /mɛ.zɔ̃/'), findsNothing);
    expect(noted('maison f'), findsWidgets);
    expect(noted('IPA: [mine]'), findsWidgets);

    await tester.runAsync(() => provider.toggleWordSound('fr'));
    await tester.pumpAndSettle();
    expect(sound, findsOneWidget);
    expect(noted('IPA: /mɛ.zɔ̃/'), findsWidgets);
  });

  testWidgets('a word whose notes don\'t say it has no switch', (tester) async {
    await openReview(
      tester,
      const Size(360, 640),
      word: 'maison',
      notes: 'My own note',
    );
    await showAnswer(tester);
    await openMenu(tester);
    expect(find.text('Pronunciation cue'), findsNothing);
  });

  testWidgets('Korean\'s vocabulary switch covers it there', (tester) async {
    final provider = await openReview(
      tester,
      const Size(360, 640),
      word: '배',
      notes: 'IPA: [pɛː]',
      language: 'ko',
      on: false,
    );
    await showAnswer(tester);
    expect(sound, findsNothing);
    await tester.runAsync(
      () => provider.toggleIpa(PronunciationTarget.vocabulary),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(sound).data, '[pɛː]');
  });
}
