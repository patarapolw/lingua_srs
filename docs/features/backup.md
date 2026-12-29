# Backup, restore and export

Keeping a copy of your lessons and progress, and taking lessons out of the app.

## Backup

**Settings → Backup and restore → Back up** saves everything in one file,
`lingua_srs_backup.json`: your lessons, progress, sentences, AI chats and settings.

These are not in it:

- the DeepSeek API key and the sync password;
- saved recordings and images, which are downloaded again when needed.

### Automatic backup

On Android, Windows and Linux, the app can save a backup by itself. **Choose folder**, in *Backup
and restore*, picks where, and saves the first one at once.

- **When:** once a day at most, if you studied or edited something, when you leave the app or open
  it.
- **How many:** the newest 5 are kept. Other files in the folder are not touched.
- **If it fails**, for example because the folder was deleted, the lesson list says so, and Settings
  says why.
- **Turn off** stops it, and leaves the files that were saved.

### Reminder

The lesson list reminds you when your last backup is 14 days old and you have studied or edited
since. An automatic backup counts too. **Remind me in a week** hides the reminder for now, and
*Remind me to back up*, in *Backup and restore*, turns it off.

### Android's own backup

If backup is on in Android's settings, Android also copies your lessons, progress and settings to
your Google account, and to a new phone. There, enter the DeepSeek API key and sign in to sync
again.

Google allows 25 MB for each app, so a large collection may be left out. Don't rely on it alone:
save a backup file too.

## Restore

**Settings → Backup and restore → Restore** opens a backup file. After you confirm, it replaces all
your lessons and progress on this device. Your DeepSeek API key and sync sign-in stay.

If the file is damaged or isn't a backup, nothing is changed.

## Export

*Export as ZIP*, in the menu of a lesson or folder, saves its lessons as Markdown files, in the same
folders as in the app. You can edit them and
[import them again](../lesson-format/importing.md).

Your progress is not in the ZIP. Use a backup for that.

## Logs for developers

The app can record three logs on the device, for working on the app itself. The released app records
none of them. Each log is one file with a JSON object per line, never synced, and saved with its
*Export …* button in *Backup and restore*.

| Log | On in | In backups | File in the app's support folder |
| --- | --- | --- | --- |
| Review log | debug builds, `REVIEW_LOG` | yes | `review_log.jsonl` |
| Question log | debug builds, `QUESTION_LOG` | yes | `question_log.jsonl` |
| Performance log | profile and release builds with `PERF_LOG` | no | `performance_log.jsonl` |

- **Turning one on:** build with its flag, such as `--dart-define=REVIEW_LOG=true`. Keep the flags
  out of `env.json`, so that public releases are built without them.
- **In the editors**, the `(logging, …)` configurations for VS Code, Android Studio and IntelliJ
  pass all three. So does the VS Code task *Flutter: profile update with sync server and logging
  (keep data)*.
- **The web demo** has no files, so it keeps the first two in its preferences, and has no
  performance log.

### Review log

The review log is for comparing the scheduler with FSRS (#339), and for comparing rules for
[leeches](../leeches.md) (#651). It has every rating that changes a card's schedule. *Cram (Practice
Only)*, Recent Mistakes and previews are not in it.

Each entry has:

- the card, its word, direction and language;
- the time, the rating and the kind of session;
- the days since the last review, and the interval that was planned;
- the card's schedule before and after, with the ratings of its last 8 reviews: `1` to `4`
  for *Again*, *Hard*, *Good* and *Easy*, as the keys in a review, and `0` for an older review that
  wasn't *Again*, whose rating wasn't saved;
- how long it took to show the answer, and then to rate it;
- how long the card's hint and notes were, and how many examples the word had, but not their text. A
  change shows that the word was worked on between two reviews.

Some entries need care in an analysis:

- **Older entries** don't have the last 8 reviews, or the hint, notes and examples.
- **The last 8 reviews** are the ones that count for [leeches](../leeches.md#the-rule-now).
- **Repeats:** a card rated again in the same session is logged too, since FSRS learns from it. Its
  schedule doesn't change, and the entry has `"scheduled": false`.
- **Undo** removes an entry, and rating a card again after going back updates it.
- **Pleco:** each card reviewed in Pleco gets one entry, with `"session": "imported"` and Pleco's
  own data under `imported`. It has no schedule from before. Importing again replaces it if it
  changed.

`dart tool/review_log_report.dart <export> [library.db]` prints a report: how well cards are
remembered, the daily load, repeats, and the leeches. It never prints meanings or sentences. Exports
are personal data, so keep them outside the checkout.

### Question log

The question log is for ordering the suggested questions of AI chats (#340). It has an entry for
each time a chat offered questions, with:

- the time, the chat, its language, and its word or lesson;
- the questions in the order shown. Each is marked `typed` (without its text), `fixed` (with how
  often it was tapped in the last 7 days) or `ai`;
- whether *Suggested next questions* and *All questions* were opened;
- which question was picked, and how it ended: `chip` or `sheet` (sent as it was), `edited`, `typed`
  or `closed`.

### Performance log

The performance log is for finding what is slow on a phone in daily use, without a cable (#367). It
has:

- **each run:** the build mode, the platform and the time a frame may take;
- **longer work:** starting up, loading, syncing, importing, backing up and restoring, with any
  error;
- **frequent work**, such as saving, when it takes 100 ms or more;
- **slow frames**, of 50 ms or more, with their build, raster and wait times;
- **totals** every 10 minutes, and when the app goes to the background.

Saves are named by what they write: `save.lessons` for every lesson, `save.sentences`, and
`save.words` for only the words whose cards changed. A `save.lessons` inside a `save.words` means
that every lesson had to be saved after all.

The file is cut to its newest 2 MB when it passes 4 MB.
