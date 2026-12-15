import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/views/sentence_pool_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:lingua_srs/widgets/emphasis_text.dart';
import 'package:lingua_srs/widgets/markdown/markdown_notes_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';

/// Opening the words that use a sentence from its editor in the Sentence
/// Pool (#526).
void main() {
  setUpAppHarness();

  /// The text both words share as an example.
  const sentenceText = '寿司を食べます';

  /// A provider with two Japanese lessons: *Food* with 寿司 (すし, sushi)
  /// and *Verbs* with 食べる (たべる, to eat), both with the example
  /// 寿司を食べます, each stressing its own word.
  Future<AppProvider> withSharedSentence(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() async {
      await provider.importYaml('''
---
target: ja
meaning: en
vocabulary:
  nouns:
    - target: 寿司
      reading: すし
      meaning: sushi
      examples:
        - target: "**寿司**を食べます"
          meaning: I eat sushi
---
# Food
''');
      await provider.importYaml('''
---
target: ja
meaning: en
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      examples:
        - target: "寿司を**食べ**ます"
          meaning: I eat sushi
---
# Verbs
''');
    });
    expect(provider.sentences, hasLength(1));
    return provider;
  }

  Sentence shared(AppProvider provider) => provider.sentences.single;

  /// Mounts the Sentence Pool in a window of [size] at [textScale].
  Future<void> pumpPool(
    WidgetTester tester,
    AppProvider provider, {
    Size size = const Size(1200, 2400),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: const MaterialApp(home: SentencePoolView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inEditor(Finder finder) => find.descendant(
    of: find.ancestor(
      of: find.text('Edit Sentence'),
      matching: find.byType(AlertDialog),
    ),
    matching: finder,
  );

  /// Opens the first sentence of the pool in its editor.
  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.byType(EmphasisText).first);
    await tester.pumpAndSettle();
    expect(find.text('Edit Sentence'), findsOneWidget);
  }

  /// Lets a closed sentence editor dispose of its fields, which it does a
  /// second after closing.
  Future<void> closed(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
  }

  /// The sentence editor's *Used by N words* button, which opens the menu
  /// of the words that use it.
  final usersButton = find.byKey(const ValueKey('sentence-users-button'));

  /// Opens the menu of the words that use the sentence.
  Future<void> openWords(WidgetTester tester) async {
    await tester.tap(usersButton);
    await tester.pumpAndSettle();
  }

  /// Opens the word [word] from the menu of the words that use the sentence.
  Future<void> openWord(WidgetTester tester, String word) async {
    await openWords(tester);
    await tester.tap(find.text(word));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsOneWidget);
  }

  /// Closes the word editor with Android's system Back.
  Future<void> closeWord(WidgetTester tester) async {
    await tester.runAsync(() => tester.binding.handlePopRoute());
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
  }

  testWidgets('the Used by button lists each word that uses the sentence, with '
      'its lesson', (tester) async {
    final provider = await withSharedSentence(tester);
    await pumpPool(tester, provider);
    await openEditor(tester);

    expect(
      inEditor(find.text('Changing the text changes it for all of them.')),
      findsOneWidget,
    );
    await openWords(tester);
    expect(find.text('寿司'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    // The menu opens under the button.
    expect(
      tester.getTopLeft(find.text('寿司')).dy,
      greaterThan(tester.getBottomLeft(usersButton).dy),
    );
    expect(find.text('食べる'), findsOneWidget);
    expect(find.text('Verbs'), findsOneWidget);
    // In the order of the lessons, each word above its lesson.
    expect(
      tester.getTopLeft(find.text('寿司')).dy,
      lessThan(tester.getTopLeft(find.text('Food')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Food')).dy,
      lessThan(tester.getTopLeft(find.text('食べる')).dy),
    );
  });

  testWidgets('a word in the menu opens in the word editor on top of the '
      'sentence editor, and Back returns to it', (tester) async {
    final provider = await withSharedSentence(tester);
    await pumpPool(tester, provider);
    await openEditor(tester);

    await openWord(tester, '食べる');
    final editor = tester.widget<VocabEditDialog>(find.byType(VocabEditDialog));
    expect(editor.vocab.targetWord, '食べる');
    expect(editor.vocab.reading, 'たべる');
    final verbs = provider.lessons.singleWhere((l) => l.title == 'Verbs');
    expect(editor.lessonId, verbs.id);
    expect(find.text('Edit Sentence'), findsOneWidget);

    await closeWord(tester);
    expect(find.text('Edit Sentence'), findsOneWidget);
  });

  testWidgets('a sentence no word uses has no Used by button, nor does adding '
      'one', (tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(
      () => provider.addSentenceToPool(
        Sentence(targetText: sentenceText, translationText: 'I eat sushi'),
      ),
    );
    await pumpPool(tester, provider);
    await openEditor(tester);
    expect(usersButton, findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Sentence'));
    await tester.pumpAndSettle();
    expect(find.text('Add Sentence to Pool'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('Used by'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Cancel'));
    await closed(tester);
  });

  testWidgets('a word unlinked from the sentence leaves the menu and the '
      'count, and the menu goes with the last one', (tester) async {
    final provider = await withSharedSentence(tester);
    await pumpPool(tester, provider);
    await openEditor(tester);
    expect(inEditor(find.text('Used by 2 words')), findsOneWidget);

    /// Opens [word] from the menu, unlinks it as its editor would, and
    /// closes the editor.
    Future<void> unlink(String word) async {
      await openWord(tester, word);
      provider.lessons
          .expand((l) => l.vocabularies)
          .singleWhere((v) => v.targetWord == word)
          .sentenceIds
          .clear();
      await closeWord(tester);
    }

    await unlink('食べる');
    expect(inEditor(find.text('Used by 1 word')), findsOneWidget);
    await openWords(tester);
    expect(find.text('寿司'), findsOneWidget);
    expect(find.text('食べる'), findsNothing);

    await tester.tap(find.text('寿司'));
    await tester.pumpAndSettle();
    provider.lessons
        .expand((l) => l.vocabularies)
        .singleWhere((v) => v.targetWord == '寿司')
        .sentenceIds
        .clear();
    await closeWord(tester);
    expect(find.text('Edit Sentence'), findsOneWidget);
    expect(inEditor(find.textContaining('Used by')), findsNothing);
    expect(usersButton, findsNothing);
  });

  testWidgets('a change the word editor made to the sentence shows in the '
      'fields not edited here, and Save keeps it', (tester) async {
    final provider = await withSharedSentence(tester);
    await pumpPool(tester, provider);
    await openEditor(tester);

    // A note typed here before the word is opened.
    await tester.tap(inEditor(find.text('Add sentence note')));
    await tester.pumpAndSettle();
    await tester.enterText(
      inEditor(
        find.descendant(
          of: find.byType(MarkdownNotesField),
          matching: find.byType(EditableText),
        ),
      ),
      'Polite form.',
    );

    await openWord(tester, '寿司');
    // What the word editor saves to the pool sentence, which every word
    // that uses it shares.
    await tester.runAsync(() async {
      final sentence = provider.getSentenceById(shared(provider).id)!
        ..translationText = 'I am eating sushi';
      await provider.updateSentenceInPool(sentence);
    });
    await closeWord(tester);

    expect(
      inEditor(find.widgetWithText(TextField, 'I am eating sushi')),
      findsOneWidget,
    );
    expect(inEditor(find.text('Polite form.')), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(shared(provider).translationText, 'I am eating sushi');
    expect(shared(provider).notes, 'Polite form.');
    await closed(tester);
  });

  testWidgets('a field edited here keeps the edit when the word editor '
      'changed it too', (tester) async {
    final provider = await withSharedSentence(tester);
    await pumpPool(tester, provider);
    await openEditor(tester);

    await tester.enterText(
      inEditor(find.widgetWithText(TextField, 'I eat sushi')),
      'I eat some sushi',
    );
    await openWord(tester, '寿司');
    await tester.runAsync(() async {
      final sentence = provider.getSentenceById(shared(provider).id)!
        ..translationText = 'I am eating sushi';
      await provider.updateSentenceInPool(sentence);
    });
    await closeWord(tester);

    expect(
      inEditor(find.widgetWithText(TextField, 'I eat some sushi')),
      findsOneWidget,
    );
  });

  testWidgets('the sentence editor closes when the sentence is gone after '
      'the word editor', (tester) async {
    final provider = await withSharedSentence(tester);
    await pumpPool(tester, provider);
    await openEditor(tester);

    await openWord(tester, '寿司');
    await tester.runAsync(
      () => provider.deleteSentenceFromPool(shared(provider)),
    );
    await closeWord(tester);

    expect(find.text('Edit Sentence'), findsNothing);
    await closed(tester);
  });

  /// A provider with one Japanese lesson, *Many*, of [count] words, each
  /// with the example 寿司を食べます.
  Future<AppProvider> withManyWords(WidgetTester tester, int count) async {
    final provider = await loadedProvider(tester);
    final words = StringBuffer();
    for (var i = 0; i < count; i++) {
      final n = i.toString().padLeft(2, '0');
      words.write(
        '    - target: 語$n\n'
        '      meaning: word $n\n'
        '      examples:\n'
        '        - target: "**寿司**を食べます"\n'
        '          meaning: I eat sushi\n',
      );
    }
    final lesson = await tester.runAsync(
      () => provider.importYaml(
        '---\ntarget: ja\nmeaning: en\nvocabulary:\n  nouns:\n'
        '$words---\n# Many\n',
      ),
    );
    expect(lesson!.vocabularies, hasLength(count));
    expect(provider.sentences, hasLength(1));
    return provider;
  }

  testWidgets('at a short line of text, the warning starts at the edge of '
      'the Used by button, not centred', (tester) async {
    final provider = await withSharedSentence(tester);
    // Text scale 0.5: the warning fits on one line with room to spare.
    await pumpPool(
      tester,
      provider,
      size: const Size(1440, 900),
      textScale: 0.5,
    );
    await openEditor(tester);
    expect(
      tester
          .getTopLeft(
            inEditor(
              find.text('Changing the text changes it for all of them.'),
            ),
          )
          .dx,
      tester.getTopLeft(usersButton).dx,
    );
  });

  for (final (name, size) in [
    ('a phone', const Size(360, 640)),
    ('a desktop window', const Size(1440, 900)),
  ]) {
    testWidgets('on $name, a sentence used by 40 words has a menu that fits '
        'the screen and scrolls to the last word', (tester) async {
      final provider = await withManyWords(tester, 40);
      await pumpPool(tester, provider, size: size, textScale: 1.3);
      await openEditor(tester);
      await openWords(tester);
      expect(tester.takeException(), isNull);

      // The menu stays inside the window, starting at the first word.
      final menu = find.byWidgetPredicate((w) => w is PopupMenuItem<int>);
      final screen = Offset.zero & size;
      for (final element in menu.evaluate()) {
        final box = element.renderObject! as RenderBox;
        if (!box.hasSize) continue;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        // Items laid out off screen are scrolled out of the menu's view.
        if (rect.top >= size.height || rect.bottom <= 0) continue;
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
      }
      expect(screen.contains(tester.getCenter(find.text('語00'))), isTrue);
      expect(find.text('語39').hitTestable(), findsNothing);

      final scrollable = find
          .ancestor(of: find.text('語00'), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.text('語39'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(screen.contains(tester.getCenter(find.text('語39'))), isTrue);
      await tester.tap(find.text('語39'));
      await tester.pumpAndSettle();
      final editor = tester.widget<VocabEditDialog>(
        find.byType(VocabEditDialog),
      );
      expect(editor.vocab.targetWord, '語39');
    });
  }

  for (final (name, size) in [
    ('a phone', const Size(360, 640)),
    ('the foldable unfolded', const Size(750, 832)),
    ('the foldable on its side', const Size(832, 750)),
    ('a desktop window', const Size(1440, 900)),
  ]) {
    testWidgets('on $name at text scale 1.3, the Used by button and its words '
        'are on screen', (tester) async {
      final provider = await withSharedSentence(tester);
      await pumpPool(tester, provider, size: size, textScale: 1.3);
      await openEditor(tester);
      expect(tester.takeException(), isNull);

      final screen = Offset.zero & size;
      expect(screen.contains(tester.getCenter(usersButton)), isTrue);
      // The warning under the button starts at the same edge.
      expect(
        tester
            .getTopLeft(
              inEditor(
                find.text('Changing the text changes it for all of them.'),
              ),
            )
            .dx,
        tester.getTopLeft(usersButton).dx,
      );
      // The dialog's title is still there beside it.
      expect(tester.getRect(find.text('Edit Sentence')).width, greaterThan(0));

      await openWords(tester);
      expect(tester.takeException(), isNull);
      for (final word in ['寿司', '食べる']) {
        expect(screen.contains(tester.getCenter(find.text(word))), isTrue);
      }

      await tester.tap(find.text('食べる'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsOneWidget);
    });
  }
}
