import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:lingua_srs/views/lesson/backup_reminder_banner.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  final now = DateTime(2026, 12, 7, 10);

  /// The app with one lesson and [state] saved as this device's backup
  /// state.
  Future<void> pumpWithBackup(
    WidgetTester tester,
    BackupScheduleState state,
  ) async {
    BackupSchedule.clockForTesting = () => now;
    final provider = await pumpApp(tester, {
      BackupSchedule.prefsKey: jsonEncode(state.toJson()),
    });
    // Disables automatic backups whatever the test platform offers.
    provider.backupFolderAccess = null;
    await seed(tester, provider, 'Fruit', 'nouns', 'りんご', 'apple');
    await tester.pumpAndSettle();
  }

  final banner = find.byKey(const ValueKey('backup-reminder'));

  testWidgets('no reminder while the last backup is recent', (tester) async {
    await pumpWithBackup(
      tester,
      BackupScheduleState(
        lastBackupAt: now.subtract(const Duration(days: 13)),
        changedSince: now.subtract(const Duration(days: 1)),
      ),
    );
    expect(banner, findsNothing);
  });

  testWidgets('no reminder on a fresh install', (tester) async {
    BackupSchedule.clockForTesting = () => now;
    await pumpApp(tester);
    expect(banner, findsNothing);
  });

  testWidgets('reminds, and Remind me in a week hides it', (tester) async {
    await pumpWithBackup(
      tester,
      BackupScheduleState(
        lastBackupAt: now.subtract(const Duration(days: 20)),
        changedSince: now.subtract(const Duration(days: 3)),
      ),
    );
    expect(banner, findsOneWidget);
    expect(find.text('Last backup 20 days ago'), findsOneWidget);

    await tester.tap(find.text('Remind me in a week'));
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
  });

  testWidgets('Back up opens Settings at Backup and restore', (tester) async {
    await pumpWithBackup(
      tester,
      BackupScheduleState(changedSince: now.subtract(const Duration(days: 15))),
    );
    expect(find.text('No backup yet'), findsOneWidget);

    await tester.tap(find.text('Back up'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    final title = find.text('Backup and restore');
    expect(title, findsOneWidget);
    // Scrolled to it.
    final top = tester.getTopLeft(title).dy;
    expect(top, greaterThanOrEqualTo(0));
    expect(top, lessThan(tester.view.physicalSize.height / 2));
    expect(find.text('No backup saved on this device yet.'), findsOneWidget);
  });

  testWidgets('says when an automatic backup failed', (tester) async {
    await pumpWithBackup(
      tester,
      BackupScheduleState(
        lastBackupAt: now.subtract(const Duration(days: 2)),
        autoFolder: 'tree',
        autoProblem: 'No permission for the folder.',
      ),
    );
    expect(find.text('Automatic backup failed'), findsOneWidget);
    expect(find.text('No permission for the folder.'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
  });

  for (final size in const [
    Size(360, 640),
    Size(750, 832),
    Size(832, 750),
    Size(1440, 900),
  ]) {
    testWidgets('fits $size with large text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpWithBackup(
        tester,
        BackupScheduleState(
          lastBackupAt: now.subtract(const Duration(days: 20)),
          changedSince: now.subtract(const Duration(days: 3)),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(banner, findsOneWidget);
      for (final label in ['Remind me in a week', 'Back up']) {
        final button = find.text(label);
        expect(button, findsOneWidget);
        final rect = tester.getRect(button);
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: banner, matching: find.byType(RichText)),
      )) {
        expect(paragraph.didExceedMaxLines, isFalse);
      }
    });
  }

  test('ages are counted by calendar day', () {
    final at = DateTime(2026, 12, 7, 0, 30);
    expect(backupAgeText(DateTime(2026, 12, 7, 0, 1), at), 'today');
    expect(backupAgeText(DateTime(2026, 12, 6, 23, 59), at), 'yesterday');
    expect(backupAgeText(DateTime(2026, 11, 27, 12), at), '10 days ago');
  });
}
