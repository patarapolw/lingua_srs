# Backup, restore and export

Keeping a copy of your lessons and progress, and taking lessons out of the app.

## Backup

- **Backup**: **Settings** (gear icon) ➔ *Backup and restore* saves a `lingua_srs_backup.json` file with your lessons, study progress, sentences, shared vocabulary and merge history, AI discussions, lesson Markdown and app settings. The DeepSeek API key and the sync password are not included, and neither are the audio and image caches, which are downloaded again when needed.
- **When the last backup was saved** (#356): *Backup and restore* says when this device last saved a backup file (*Last backup: 3 days ago.*), by hand or automatically. When the last one is 14 days old and you studied or edited lessons since, the lesson list shows a reminder, with *Back up*, which opens *Backup and restore*, and *Remind me in a week*. With no backup yet, it shows 14 days after the first change, and never with no lessons; on the first start after updating from a version without it, with lessons already saved, it shows at once, as there may never have been a backup. *Remind me to back up* in *Backup and restore* turns it off. This is kept on the device only: never in a backup, and a restore leaves it as it was.
- **Automatic backup** (Android, Windows and Linux; #356): *Choose folder* in *Backup and restore* picks a folder and saves a backup there at once. From then on, when the app goes to the background (or starts), it saves another if a day has passed since the last backup and you studied or edited since, as `lingua_srs_backup_YYYY-MM-DD.json`, and keeps the newest 5 of those files; other files in the folder are never touched. On Android the folder is picked with the system's file picker, and the app keeps its access to it after restarts. *Change folder* picks another, and *Turn off* stops it, leaving the files saved. When a backup there fails (the folder was deleted, or its access lost, as on a new phone that Android's own backup restored the app to), Settings says why, and the lesson list shows *Automatic backup failed* until one succeeds. An automatic backup counts as a backup for the reminder. macOS, iOS and the web demo have no automatic backup, as they lose access to a picked folder when the app quits; they keep the reminder.
- **Android device backup**: if backup is on in Android's settings, Android copies the lessons, progress and settings to the Google account and to a new phone, but never the DeepSeek API key or the sync sign-in; sign in and enter the key again there. Google limits an app's backup to 25 MB, so a large collection may be left out; then use a backup file or sync.

## Restore

- **Restore**: pick a backup file; after a confirmation it replaces the app data on this device, and the DeepSeek API key and sync sign-in stay. A file in another format or version, or with invalid data, is rejected before anything is replaced.

## Export

- **Export as ZIP**: choose *Export as ZIP* in the menu of a lesson, or of a unit or folder in the lesson list. Each lesson becomes a Markdown file with YAML frontmatter, placed in folders that mirror its `::` hierarchy, so the ZIP can be imported again (see [lesson-format.md](../lesson-format.md)). File names are made safe for common file systems, and lessons with the same name get their ID added. Review progress is not part of an export; use a backup for that.

## Logs for developers

- **Review log (debug builds, or builds with `REVIEW_LOG`)**: every rating that changes a card's
  schedule is recorded, to measure the scheduler before deciding between a modified SM-2 and FSRS
  (#339).
  - **What is logged.** It covers review sessions, *Cram and Update Schedules* and the new cards of
    *Learn New Words*; *Cram (Practice Only)*, mistakes practice and previews add nothing.
    - **Repeats in a session.** A card that comes back in the same session after *Again* is logged
      each time it is rated again too, since FSRS-6 and FSRS-7 learn short-term memory from same-day
      reviews (#339). Such a repeat changes nothing else: not the card's schedule, the 24-hour
      review count, the daily counts or the *Again*s leeches count.
      - Its entry is marked `"scheduled": false`, so an analysis of SM-2 can leave it out; its
        before and after states are both the schedule the card's first rating in the session gave
        it, and its last review is the card's previous rating, the first or an earlier repeat.
        Entries without the field changed the schedule, as every entry did before repeats were
        logged.
    - Undo removes a review's entry, a repeat's included, and re-rating an answered card updates it.
  - Each entry has the card and word, the direction, the language, the time, the rating and the kind
    of session; when the card was last reviewed and the days since, against the interval it was
    scheduled for; the card's status, interval, repetitions, ease, lapses and due date before and
    after; and two answer times: from showing the card to showing its answer, and from showing the
    answer to rating it (missing when the answer was never shown, as after Undo).
  - **Reviews from Pleco.** Words imported from a Pleco export (#209) bring the reviews made in
    Pleco: each card Pleco reviewed gets one entry for them, marked `"session": "imported"` (#426),
    dated with Pleco's last review and rated with its last grade, with what Pleco kept under
    `imported`: the grades (1 to 6, oldest first), the first review time, the interval, the ease and
    the times answered wrong.
    - Pleco keeps no time for each grade, so the entry has no before state and no days since the
      last review; its after state is what the import gives a new card, which a replay starts from.
    - Importing the export again adds no second entry, and adds one for cards imported before the
      log, so importing it now fills in cards studied before the log started; an entry that differs
      from what a new import reads, as after Pleco reviews the card again, or after #426 corrected
      the order of the grades, is replaced. Undo and re-rating never change these entries.
  - **Where it is kept.** The log is kept on the device in a file of its own, `review_log.jsonl` in
    the app's support folder, where a rating adds one line and only undo and re-rating write it
    again (#425); versions before #425 kept it in the preferences, and the first start after
    updating moves it to the file (the web demo, which has no files, keeps it there). It is in
    backups, which carry it as before, so older backups still restore it, and in Android's own
    backup; it is never synced.
  - *Export review log* in *Backup and restore* saves the file as it is, as
    `lingua_srs_review_log.jsonl`: one JSON object per review, in the order they were recorded, with
    `"scheduled": false` only on repeats.
  - **Builds that record it.** Profile and release builds record nothing and have no export, unless
    they were built with `--dart-define=REVIEW_LOG=true` (#361), which the maintainer uses to
    collect scheduling data from their own study without a slow debug build (for example
    `flutter build apk --dart-define-from-file=env.json --dart-define=REVIEW_LOG=true`; the flag is
    kept out of `env.json` so public releases are built without it).
    - The `lingua_srs (logging, profile …)` and `lingua_srs (sync server, logging, …)`
      configurations for VS Code, Android Studio and IntelliJ pass it, the latter with `env.json`
      too, and so does the VS Code task *Flutter: release update with sync server and logging (keep
      data)*, which builds a release APK and installs it over the app on a connected device, keeping
      its data.
  - **Report:** `dart tool/review_log_report.dart <export> [library.db]` reports on an exported log, with plain Dart: retention by interval, language, direction and ease, Hard against Good, recall after a lapse, the ease floor, the daily load, the repeats within a session, and the cards the leech rule lists, named from the app's `library.db` when it is given. It prints counts and shares, and on the leech list each card's word (with `library.db`) or word id; never the log, meanings or sentences. Exports and libraries are personal study data: keep them outside the checkout, so they can't be committed (#339).
- **Question log (debug builds, or builds with `QUESTION_LOG`)**: every turn of an AI chat that
  offered questions is recorded, so the next look at the order of the suggested questions can tell a
  habit from the pull of the first chip (#340).
  - A turn is a new chat's first questions or the follow-ups after an answer; its entry is written
    when a question is sent or the chat is closed with nothing sent.
  - Each entry has
    - the time, the chat and its turn (0 for a new chat, which joins it to the chat's messages), the
      language, whether it is a word or lesson chat and its word or lesson;
    - the chips in the order shown, each with its kind: a question typed before (`typed`, without
      its text), a fixed one with its template and how often it was tapped on that turn in the last
      7 days (`fixed`), or one the AI suggested with its text (`ai`);
    - for follow-ups, whether the panel was open at any time;
    - whether *More…* was offered, how often *All questions* was opened, and the position of the
      question picked there;
    - the position of the chip picked; and how the turn ended: `chip` or `sheet` (a picked question
      sent as it was), `edited` (a picked question changed before it was sent), `typed` (a question
      of your own, with chips showing) or `closed`.
  - **Where it is kept.** It is kept on the device in a file of its own, `question_log.jsonl` in the
    app's support folder, where a turn adds one line (the web demo keeps it in the preferences); it
    is in backups and never synced.
  - *Export question log* in *Backup and restore* saves it as `lingua_srs_question_log.jsonl`, one
    JSON object per turn.
  - **Builds that record it.** Profile and release builds record nothing and have no export, unless
    they were built with `--dart-define=QUESTION_LOG=true`, a flag of its own, so either log can be
    on without the other; the configurations and the task that pass `REVIEW_LOG` pass it too.
- **Performance log (builds with `PERF_LOG`)**: to find what feels slow on a phone used for days,
  with no `adb` or DevTools attached (#367), profile and release builds made with
  `--dart-define=PERF_LOG=true` time what the app does. Debug builds never record it, since their
  timings say little about a release, and neither does the web.
  - It keeps:
    - each run's build mode, platform and frame budget (from the display's refresh rate);
    - how long reading the preferences took at startup and the size of each large value;
    - startup to the first frame, loading, each sync (with what it pulled and pushed), reading and
      importing lessons, applying imported reviews, backups and restores, each with its error when
      it fails;
    - frequent work (saving lessons and sentences, each preference write by key, tracking sync
      changes) when it takes 100 ms or more. Saves are named by what they write: `saveState` saves
      every lesson (`save.lessons`) and the sentences (`save.sentences`), after an edit; `saveCards`
      saves only the words holding the cards a rating, an undo, a suspend or a reset changed
      (`save.words`, #484), and a `save.lessons` inside `save.words` means that save fell back to
      saving every lesson, as the first after a restore does;
    - frames that take 50 ms or more, with their build, raster and wait times (the wait grows while
      the UI isolate is busy);
    - and every 10 minutes and whenever the app goes to the background, totals since the last ones:
      frames drawn, frames over budget, the slowest frame, and the count, total and longest time of
      each operation.
  - **Where it is kept.** It is a file of its own on the device (`performance_log.jsonl` in the
    app's support folder, trimmed to its newest 2 MB once it passes 4 MB), never in backups and
    never synced.
  - *Export performance log* in *Backup and restore* saves it as `lingua_srs_performance_log.jsonl`,
    one JSON object per line with a `kind` and the time `at`.
  - **Builds that record it.** The configurations and the task that pass `REVIEW_LOG` pass
    `PERF_LOG` too. A build installed from one of them keeps recording after the cable is unplugged.
