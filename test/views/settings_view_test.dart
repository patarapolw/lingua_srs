import 'dart:convert';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/question_log.dart';
import 'package:lingua_srs/services/perf_log.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_backup_folder.dart';

import 'package:lingua_srs/views/settings_view.dart';

import '../support/app_harness.dart';

void main() {
  setUpAppHarness();

  group('AI features setting', () {
    Finder discussionsTab() => find.descendant(
      of: find.byType(NavigationRail),
      matching: find.byIcon(Icons.forum_outlined),
    );

    testWidgets('turning AI off hides the tab, buttons and key field', (
      tester,
    ) async {
      final provider = await pumpApp(tester, {
        'lingua_srs_deepseek_api_key': 'test-key',
      });
      expect(provider.showAi, isTrue);
      expect(provider.canUseAi, isTrue);
      expect(discussionsTab(), findsOneWidget);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('AI features'));
      await tester.pumpAndSettle();
      final aiSwitch = find.descendant(
        of: find.ancestor(
          of: find.text('AI features'),
          matching: find.byType(Row),
        ),
        matching: find.byType(Switch),
      );
      await tester.tap(aiSwitch.first);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(provider.showAi, isFalse);
      expect(provider.canUseAi, isFalse);
      expect(find.text('DeepSeek API key'), findsNothing);
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      expect(prefs!.getBool('lingua_srs_show_ai'), isFalse);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(discussionsTab(), findsNothing);

      await openSuggestMerges(tester);
      await openMoreMergeOptions(tester);
      expect(find.text('Suggest with AI'), findsNothing);
      // Merging without AI stays.
      expect(find.text('Undo last merge'), findsOneWidget);
    });

    for (final size in const [
      Size(360, 640),
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('links to where to get a DeepSeek API key at '
          '${size.width.toInt()} × ${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        final launches = <MethodCall>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          launches.add(call);
          return true;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await pumpApp(tester);
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();

        final intro = find.textContaining(
          'Add your DeepSeek API key to ask',
          findRichText: true,
        );
        await tester.ensureVisible(intro);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tapOnText(
          find.textRange.ofSubstring('DeepSeek API key', descendentOf: intro),
        );
        await tester.pumpAndSettle();

        final launch = launches.singleWhere((call) => call.method == 'launch');
        expect(
          (launch.arguments as Map)['url'],
          'https://platform.deepseek.com/',
        );
      });
    }

    testWidgets('hides the edit dialog AI buttons even with a key', (
      tester,
    ) async {
      await pumpApp(tester, {
        'lingua_srs_deepseek_api_key': 'test-key',
        'lingua_srs_show_ai': false,
      });
      expect(discussionsTab(), findsNothing);
      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byIcon(Icons.auto_awesome, skipOffstage: false),
        findsNothing,
      );
    });
  });

  testWidgets('Storage: Clean up removes leftovers and says so', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    await tester.runAsync(() async {
      final lesson = await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 기차
      en: train
      examples:
        - ko: "**기차**를 타요."
          en: I take the **train**.
---
# Leftovers
''');
      await provider.deleteLesson(lesson.id);
    });
    await tester.pumpAndSettle();
    expect(provider.sentences, hasLength(1));

    Future<void> openCleanUp() async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Clean up…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clean up…'));
      await tester.pumpAndSettle();
    }

    await openCleanUp();
    expect(find.text('1 sentence of deleted lessons'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Remove selected'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(SnackBar, 'Removed 1 sentence.'),
      findsOneWidget,
    );
    expect(provider.sentences, isEmpty);

    await tester.tap(find.text('Clean up…'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing to clean up'), findsOneWidget);
  });

  group('performance log', () {
    tearDown(() => PerfLog.current = null);

    Future<void> openBackup(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Backup and restore'));
      await tester.pumpAndSettle();
    }

    testWidgets('no export in a build that records none', (tester) async {
      await pumpApp(tester);
      await openBackup(tester);
      expect(find.text('Export performance log'), findsNothing);
    });

    testWidgets('an export while it records', (tester) async {
      PerfLog.current = PerfLog(_NoSink());
      await pumpApp(tester);
      await openBackup(tester);
      expect(find.text('Export performance log'), findsOneWidget);
    });
  });

  group('question log (#340)', () {
    tearDown(() => QuestionLog.enabled = true);

    Future<void> openBackup(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Backup and restore'));
      await tester.pumpAndSettle();
    }

    testWidgets('no export in a build that records none', (tester) async {
      QuestionLog.enabled = false;
      await pumpApp(tester);
      await openBackup(tester);
      expect(find.text('Export question log'), findsNothing);
    });

    testWidgets('an export while it records, which says when the log is '
        'empty', (tester) async {
      QuestionLog.enabled = true;
      await pumpApp(tester);
      await openBackup(tester);
      final export = find.text('Export question log');
      expect(export, findsOneWidget);

      await tester.ensureVisible(export);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(export);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(SnackBar, 'No AI questions logged yet.'),
        findsOneWidget,
      );
    });
  });

  group('backup schedule (#356)', () {
    Future<void> openBackup(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Backup and restore'));
      await tester.pumpAndSettle();
    }

    testWidgets('says when the last backup was saved', (tester) async {
      final now = DateTime(2026, 12, 7, 10);
      BackupSchedule.clockForTesting = () => now;
      await pumpApp(tester, {
        BackupSchedule.prefsKey: jsonEncode(
          BackupScheduleState(
            lastBackupAt: now.subtract(const Duration(days: 3)),
          ).toJson(),
        ),
      });
      await openBackup(tester);
      expect(find.text('Last backup: 3 days ago.'), findsOneWidget);
    });

    testWidgets('the reminder can be turned off', (tester) async {
      final provider = await pumpApp(tester);
      await openBackup(tester);
      final toggle = find.byKey(const ValueKey('backup-reminder-switch'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(provider.backupSchedule.reminderOn, isFalse);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    });

    testWidgets('choose a folder, then turn automatic backup off', (
      tester,
    ) async {
      final provider = await pumpApp(tester);
      final folder = FakeBackupFolder();
      provider.backupFolderAccess = folder;
      await openBackup(tester);
      final choose = find.text('Choose folder');
      await tester.ensureVisible(choose);
      await tester.runAsync(() async {
        await tester.tap(choose);
        // The backup is written off the fake clock.
        for (var i = 0; i < 50 && folder.files.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(folder.files['tree-1'], hasLength(1));
      expect(
        find.textContaining('a backup is saved to Backups each day'),
        findsOneWidget,
      );
      expect(find.text('Last backup: today.'), findsOneWidget);

      await tester.ensureVisible(find.text('Turn off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(provider.backupSchedule.autoFolder, isNull);
      expect(find.text('Choose folder'), findsOneWidget);
    });

    testWidgets('shows a failed automatic backup', (tester) async {
      await pumpApp(tester, {
        BackupSchedule.prefsKey: jsonEncode(
          const BackupScheduleState(
            autoFolder: 'tree',
            autoFolderName: 'Backups',
            autoProblem: 'No permission for the folder.',
          ).toJson(),
        ),
      });
      final provider = tester
          .element(find.byType(Scaffold).first)
          .read<AppProvider>();
      provider.backupFolderAccess = FakeBackupFolder();
      await openBackup(tester);
      expect(
        find.text(
          'The last automatic backup failed: No permission for the folder.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no automatic backup where the platform has none', (
      tester,
    ) async {
      final provider = await pumpApp(tester);
      provider.backupFolderAccess = null;
      await openBackup(tester);
      expect(find.text('Automatic backup'), findsNothing);
      expect(find.text('Choose folder'), findsNothing);
    });
  });

  group('24-hour limits', () {
    const taiwan = '''
---
target: zh-TW
vocabulary:
  nouns:
    - zh: 學生
      en: student
---
# Taiwan 1
''';

    Future<void> saveReviewLimit(WidgetTester tester, String value) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, 'Max reviews per 24 hours');
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('set the limits of the language shown', (tester) async {
      final provider = await pumpApp(tester);
      await seed(
        tester,
        provider,
        'Korean 1',
        'nouns',
        '학생',
        'student',
        language: 'ko',
      );
      await tester.pumpAndSettle();

      // One language: no language is named, and the size is the default.
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('limits-language')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await saveReviewLimit(tester, '70');
      expect(provider.maxReviews24hOf('ko'), 70);

      await tester.runAsync(() => provider.importYaml(taiwan));
      await tester.pumpAndSettle();
      expect(provider.activeLanguage, 'zh-tw');

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Mandarin Chinese (Taiwan)'), findsWidgets);
      expect(find.byKey(const ValueKey('limits-language')), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Max reviews per 24 hours'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      await saveReviewLimit(tester, '20');
      expect(provider.maxReviews24hOf('zh-tw'), 20);
      expect(provider.maxReviews24hOf('ko'), 70);
    });
  });

  group('AI instructions by language', () {
    const taiwan = '''
---
target: zh-TW
vocabulary:
  nouns:
    - zh: 學生
      en: student
---
# Taiwan 1
''';

    Finder languageField() =>
        find.byKey(const ValueKey('language-ai-instructions'));

    Future<void> saveLanguageInstructions(
      WidgetTester tester,
      String label,
      String value,
    ) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, label);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('no lessons, no field for a language', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextField, 'Custom AI instructions'),
        findsOneWidget,
      );
      expect(languageField(), findsNothing);
    });

    testWidgets('edit the instructions of the language shown', (tester) async {
      final provider = await pumpApp(tester);
      await seed(
        tester,
        provider,
        'Korean 1',
        'nouns',
        '학생',
        'student',
        language: 'ko',
      );
      await tester.pumpAndSettle();

      // One language: the field is that language's.
      await saveLanguageInstructions(
        tester,
        'Korean AI instructions',
        'Give Hanja readings.',
      );
      expect(provider.languageAiInstructions('ko'), 'Give Hanja readings.');

      await tester.runAsync(() => provider.importYaml(taiwan));
      await tester.pumpAndSettle();
      expect(provider.activeLanguage, 'zh-tw');

      // Every Mandarin region shares one text, named without the region.
      await saveLanguageInstructions(
        tester,
        'Mandarin Chinese AI instructions',
        'Explain tones.',
      );
      expect(provider.languageAiInstructions('zh-CN'), 'Explain tones.');
      expect(provider.languageAiInstructions('ko'), 'Give Hanja readings.');
    });
  });

  group('language at the top right (#382)', () {
    const taiwan = '''
---
target: zh-TW
vocabulary:
  nouns:
    - zh: 學生
      en: student
---
# Taiwan 1
''';

    Finder reviewField() =>
        find.widgetWithText(TextField, 'Max reviews per 24 hours');
    Finder languageField() =>
        find.byKey(const ValueKey('language-ai-instructions'));

    /// Korean and Taiwanese Mandarin, with Settings open on Mandarin.
    Future<AppProvider> openSettings(WidgetTester tester) async {
      final provider = await pumpApp(tester);
      await seed(
        tester,
        provider,
        'Korean 1',
        'nouns',
        '학생',
        'student',
        language: 'ko',
      );
      await tester.runAsync(() => provider.importYaml(taiwan));
      await tester.pumpAndSettle();
      expect(provider.activeLanguage, 'zh-tw');
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      return provider;
    }

    Future<void> pick(WidgetTester tester, String language) async {
      await tester.tap(find.byKey(const ValueKey('language-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(language).last);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    Future<void> enter(WidgetTester tester, Finder field, String text) async {
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      await tester.pump();
    }

    String text(WidgetTester tester, Finder field) =>
        tester.widget<TextField>(field).controller!.text;

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the AI privacy note names no language', (tester) async {
      await openSettings(tester);
      final note = find.textContaining('DeepSeek receives your questions');
      await tester.ensureVisible(note);
      final text = tester.widget<Text>(note).data!;
      expect(text, contains('your vocabulary’s words and meanings'));
      expect(text, isNot(contains('Korean')));
    });

    testWidgets('the picker is in the app bar, left of Save', (tester) async {
      await openSettings(tester);
      final appBar = find.byType(AppBar);
      final picker = find.descendant(
        of: appBar,
        matching: find.byKey(const ValueKey('language-selector')),
      );
      expect(picker, findsOneWidget);
      expect(
        tester.getRect(picker).right,
        lessThanOrEqualTo(tester.getRect(find.text('Save')).left),
      );
    });

    testWidgets('the fields follow the language picked', (tester) async {
      final provider = await openSettings(tester);
      await tester.runAsync(
        () => provider.setMaxReviews24h(40, language: 'ko'),
      );
      await enter(tester, languageField(), 'Explain tones.');

      await pick(tester, 'Korean');
      expect(provider.activeLanguage, 'ko');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('limits-language'))).data,
        'Korean',
      );
      expect(text(tester, reviewField()), '40');
      expect(text(tester, languageField()), '');
      expect(
        find.widgetWithText(TextField, 'Korean AI instructions'),
        findsOneWidget,
      );
    });

    testWidgets(
      'the limits of the language come first, with a note on its AI instructions',
      (tester) async {
        await openSettings(tester);
        double top(Finder finder) => tester.getRect(finder).top;
        final heading = find.byKey(const ValueKey('limits-language'));
        final newCards = find.widgetWithText(
          TextField,
          'Max new cards per 24 hours',
        );
        expect(top(heading), lessThan(top(reviewField())));
        expect(top(reviewField()), lessThan(top(newCards)));
        // Its AI instructions are with the general ones, where AI features
        // are turned off; the group says so.
        final note = find.byKey(const ValueKey('language-ai-note'));
        expect(
          find.text(
            'Mandarin Chinese AI instructions are below, under AI features.',
          ),
          findsOneWidget,
        );
        expect(top(newCards), lessThan(top(note)));
        expect(top(note), lessThan(top(find.text('Backup and restore'))));
        expect(
          top(find.widgetWithText(TextField, 'Custom AI instructions')),
          lessThan(top(languageField())),
        );
      },
    );

    testWidgets('edits of each language are kept, and Save saves them all', (
      tester,
    ) async {
      final provider = await openSettings(tester);
      await enter(tester, reviewField(), '20');
      await enter(tester, languageField(), 'Explain tones.');
      await pick(tester, 'Korean');
      await enter(tester, reviewField(), '70');

      await pick(tester, 'Mandarin Chinese (Taiwan)');
      expect(text(tester, reviewField()), '20');
      expect(text(tester, languageField()), 'Explain tones.');

      await save(tester);
      expect(find.byType(BackButton), findsNothing);
      expect(provider.maxReviews24hOf('zh-tw'), 20);
      expect(provider.maxReviews24hOf('ko'), 70);
      expect(provider.languageAiInstructions('zh-TW'), 'Explain tones.');
      expect(provider.languageAiInstructions('ko'), '');
    });

    testWidgets('an edit in a language no longer shown still asks on back', (
      tester,
    ) async {
      final provider = await openSettings(tester);
      final before = provider.maxReviews24hOf('zh-tw');
      await enter(tester, reviewField(), '20');
      await pick(tester, 'Korean');

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(provider.maxReviews24hOf('zh-tw'), before);
    });

    testWidgets('switching languages alone is not a change', (tester) async {
      await openSettings(tester);
      await pick(tester, 'Korean');
      await pick(tester, 'Mandarin Chinese (Taiwan)');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byTooltip('Settings'), findsOneWidget);
    });

    testWidgets('a wrong limit in a language not shown stops Save', (
      tester,
    ) async {
      final provider = await openSettings(tester);
      await enter(tester, reviewField(), 'many');
      await pick(tester, 'Korean');
      await enter(tester, reviewField(), '70');

      await save(tester);
      expect(
        find.text(
          'Limits for Mandarin Chinese (Taiwan): '
          'Enter a whole number: 0 or more.',
        ),
        findsOneWidget,
      );
      expect(find.text('Settings'), findsOneWidget);
      expect(provider.maxReviews24hOf('ko'), isNot(70));
    });
  });

  group('full screen (#382)', () {
    Finder reviewField() =>
        find.widgetWithText(TextField, 'Max reviews per 24 hours');

    Future<AppProvider> openSettings(WidgetTester tester) async {
      final provider = await pumpApp(tester);
      await seed(
        tester,
        provider,
        'Korean 1',
        'nouns',
        '학생',
        'student',
        language: 'ko',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      return provider;
    }

    testWidgets('opens as a page with Save in the app bar', (tester) async {
      await openSettings(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Settings'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Save')),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsNothing);

      // Nothing changed: back leaves without asking.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('Settings'), findsOneWidget);
    });

    testWidgets('keeps the fields readable on a wide screen', (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await openSettings(tester);
      expect(tester.getSize(reviewField()).width, lessThanOrEqualTo(720));
    });

    testWidgets('back with unsaved changes asks to discard them', (
      tester,
    ) async {
      final provider = await openSettings(tester);
      final before = provider.maxReviews24hOf('ko');
      await tester.ensureVisible(reviewField());
      await tester.enterText(reviewField(), '7');
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      // Keep editing: Settings stays, with the edit.
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(tester.widget<TextField>(reviewField()).controller!.text, '7');

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing);
      expect(provider.maxReviews24hOf('ko'), before);
    });

    testWidgets('an edit put back as it was is not a change', (tester) async {
      await openSettings(tester);
      await tester.ensureVisible(reviewField());
      final opened = tester.widget<TextField>(reviewField()).controller!.text;
      await tester.enterText(reviewField(), '7');
      await tester.enterText(reviewField(), opened);
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('Save stores the changes and closes without asking', (
      tester,
    ) async {
      final provider = await openSettings(tester);
      await tester.ensureVisible(reviewField());
      await tester.enterText(reviewField(), '7');
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(provider.maxReviews24hOf('ko'), 7);
    });
  });

  testWidgets('About credits JMdict and its sentences, as their licences ask', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await pumpWith(tester, provider, const SettingsView());
    final credit = find.byKey(const ValueKey('jmdict-credit'));
    await tester.scrollUntilVisible(
      credit,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.descendant(
        of: credit,
        matching: find.textContaining('Electronic Dictionary Research'),
      ),
      findsOneWidget,
    );
    // And its example sentences, from Tatoeba, whose licence asks for it.
    final tatoeba = find.byKey(const ValueKey('tatoeba-credit'));
    await tester.scrollUntilVisible(
      tatoeba,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.descendant(of: tatoeba, matching: find.textContaining('Tatoeba')),
      findsOneWidget,
    );
  });

  testWidgets('About credits the Korean Basic Dictionary, as its licence '
      'asks', (tester) async {
    final provider = await loadedProvider(tester);
    await pumpWith(tester, provider, const SettingsView());
    final credit = find.byKey(const ValueKey('krdict-credit'));
    await tester.scrollUntilVisible(
      credit,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    for (final text in [
      'Korean Basic Dictionary',
      'National Institute of Korean Language',
      'CC BY-SA 2.0 KR',
    ]) {
      expect(
        find.descendant(of: credit, matching: find.textContaining(text)),
        findsOneWidget,
      );
    }
  });

  testWidgets('About credits Wiktionary, as its licence asks', (tester) async {
    final provider = await loadedProvider(tester);
    await pumpWith(tester, provider, const SettingsView());
    final credit = find.byKey(const ValueKey('wiktionary-credit'));
    await tester.scrollUntilVisible(
      credit,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    for (final text in [
      'Words of Mandarin, Cantonese, Spanish, French, German, Italian, '
          'Portuguese, Russian and Vietnamese',
      'contributors of English Wiktionary, extracted by Kaikki',
      'CC BY-SA 4.0',
    ]) {
      expect(
        find.descendant(of: credit, matching: find.textContaining(text)),
        findsOneWidget,
      );
    }
  });

  // Each opens a page that is in English whatever the browser's language.
  for (final (credit, url) in const [
    ('jmdict-credit', 'https://www.edrdg.org/edrdg/licence.html'),
    (
      'tatoeba-credit',
      'https://creativecommons.org/licenses/by/2.0/fr/deed.en',
    ),
    (
      'krdict-credit',
      'https://krdict.korean.go.kr/eng/kboardPolicy/copyRightTermsInfo',
    ),
    (
      'wiktionary-credit',
      'https://creativecommons.org/licenses/by-sa/4.0/deed.en',
    ),
  ]) {
    testWidgets('$credit opens its licence in English', (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final launches = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        launches.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final provider = await loadedProvider(tester);
      await pumpWith(tester, provider, const SettingsView());
      final tile = find.byKey(ValueKey(credit));
      await tester.scrollUntilVisible(
        tile,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();

      final launch = launches.singleWhere((call) => call.method == 'launch');
      expect((launch.arguments as Map)['url'], url);
    });
  }
}

class _NoSink implements PerfLogSink {
  @override
  Future<void> append(String lines) async {}

  @override
  Future<String> read() async => '';
}
