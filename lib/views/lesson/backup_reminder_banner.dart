/// The reminder on the lesson list to save a backup when the last one is
/// old, or when an automatic backup failed (#356).
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/app_provider.dart';
import '../../services/storage/backup_schedule.dart';

/// How long ago [time] was, as the reminder and Settings say it: "today",
/// "yesterday" or "12 days ago", by calendar day.
String backupAgeText(DateTime time, DateTime now) {
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(time.year, time.month, time.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  return '$days days ago';
}

class BackupReminderBanner extends StatelessWidget {
  /// Opens Settings at *Backup and restore*.
  final VoidCallback onOpenBackup;

  const BackupReminderBanner({super.key, required this.onOpenBackup});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AppProvider>();
    final schedule = provider.backupSchedule;
    final theme = Theme.of(context);
    final failed = schedule.autoFolder != null && schedule.autoProblem != null;
    final last = schedule.lastBackupAt;
    final String title;
    final String detail;
    if (failed) {
      title = 'Automatic backup failed';
      detail = '${schedule.autoProblem}';
    } else {
      title = last == null
          ? 'No backup yet'
          : 'Last backup ${backupAgeText(last, BackupSchedule.now())}';
      detail =
          'A backup file keeps your lessons and progress if this device is '
          'lost or reset.';
    }
    final onColor = theme.colorScheme.onTertiaryContainer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        key: const ValueKey('backup-reminder'),
        color: failed
            ? theme.colorScheme.errorContainer
            : theme.colorScheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2, right: 12),
                    child: Icon(
                      failed ? Icons.sync_problem : Icons.backup_outlined,
                      color: failed
                          ? theme.colorScheme.onErrorContainer
                          : onColor,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: failed
                                ? theme.colorScheme.onErrorContainer
                                : onColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: failed
                                ? theme.colorScheme.onErrorContainer
                                : onColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: provider.snoozeBackupReminder,
                      child: const Text('Remind me in a week'),
                    ),
                    TextButton(
                      onPressed: onOpenBackup,
                      child: Text(failed ? 'Open settings' : 'Back up'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
