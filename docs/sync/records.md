# Records

What the app stores on the server, one record per piece of data. Building the records, noticing
changes (see [Change tracking](engine.md#change-tracking)), encrypting, splitting and decrypting
them (`SyncRecordCipher`), pulling and pushing them (see [Sync engine](engine.md#sync-engine)),
applying them to the app's data (see [Applying pulled records](engine.md#applying-pulled-records)),
and running syncs (see [When the app syncs](engine.md#when-the-app-syncs)) are implemented.

## What syncs

Everything a backup contains syncs, except what only makes sense on one device:

- **Syncs:** lessons and their Markdown, vocabulary entries, word details and SRS progress, the
  Sentence Pool, merge history, the history of senses split off words, saved AI discussions,
  questions typed in AI chats, the lesson tree's order, where each language's new cards go on from,
  which sentences review cards have shown (#584), study activity, and the settings listed below.
- **Stays on the device:** the DeepSeek key and the sync sign-in (secrets), which folders are
  expanded, how often each suggested AI question was tapped (#340), the review log of debug builds
  and `REVIEW_LOG` builds (#339, #361) and the question log of debug builds and `QUESTION_LOG`
  builds (#340), all kept in backups, the performance log of `PERF_LOG` builds (#367), which is not,
  the fingerprints of imported Markdown files (they are keyed by a path on this device), the audio
  and image caches, and one-off migration flags.

Android's own backup (to the Google account, and device-to-device transfer to a new phone) includes
only the preferences file, the lesson Markdown, the library database (lessons, shared vocab and
sentences, `files/library/`, #386, and AI chats, #477) and the review log (`files/review_log.jsonl`,
#425) (`android/app/src/main/res/xml/data_extraction_rules.xml`, and `backup_rules.xml` up to
Android 11), never secure storage. The secrets stay on the device, and secure storage restored on
another device could not be decrypted, since its key stays in the old device's Keystore.

The sync state's own file is not included either, but versions before #371 kept the sync state in
the preferences file, so a copy restored from a backup they made carries the old device's device id,
records and pull cursor; the app moves it to its file on the first load.

Secure storage keeps a mark of this device's id (`lingua_srs_sync_device_mark`); sync state without
a matching mark was restored, and `StorageService` starts it again with a new device id and forgets
the last sync time, as on a device a backup file was restored to. Devices from before the mark was
kept have none: one that is signed in has its state marked as its own, and one that is signed out
gets a new device id once.

Times inside records (a card's due date, last review and first review, a message's or merge's time)
are saved in UTC (`saved_time.dart`), so a record names the same instant on devices in different
time zones, and after a device changes zone. Times saved by older versions have no zone and are read
as the device's local time. The first sync after updating to UTC times pushes every card once, since
each card's saved text, and so its hash, changes.

## Kinds

| Kind | One record per | Contents | Conflicts |
| --- | --- | --- | --- |
| `lesson` | lesson | Title, unit, languages, and the vocabulary entries as `VocabItem.toJson()` writes them, without the shared fields (details and cards). | Newest wins. |
| `lesson_md` | lesson with Markdown | The lesson's Markdown. | Newest wins. |
| `vocab` | vocab id | The `SharedVocab` details (audio, TTS text, notes, disambiguation, their provenance and alternates), and each card's settings: enabled, suspended and when, front hint, back notes, card id. | Newest wins. |
| `card` | SRS card | Scheduling only: interval, repetitions, ease, due date, status, lapses and the review and mistake dates, plus the vocab id and direction. | Newest wins. |
| `sentence` | sentence | `Sentence.toJson()`. | Newest wins. |
| `merge` | merge record | `VocabMergeRecord.toJson()`. Undoing a merge deletes its record. | Newest wins. |
| `split` | sense split off a word as a new word (#478) | `VocabSplitRecord.toJson()`: the word split from and the new word (ids, word, meaning, reading and other forms), the sense as the AI suggested it, whether an AI suggested it, when, the examples the split added to the Sentence Pool, and what was changed on the original word afterwards (`originalUpdate`: its meaning, reading, other forms, TTS text, part of speech and front hints before and after, and the examples moved off it). Undoing a split deletes its record. | Newest wins. |
| `discussion` | saved AI discussion | Its messages. | Merged: the union of both sides' messages, by time. |
| `question` | question typed in an AI chat | `TypedQuestion.toJson()`: the language, whether it was a word or lesson chat, the question with the word or lesson title as a placeholder, how often it was sent and when last (#80). | Newest wins. |
| `activity` | device and day | That device's review count for the day, the same reviews counted per rating (`ratings`, such as `{"good": 3, "again": 1}`), how many of them started a new card (`newCards`), and its review times for 48 hours, which the 24-hour review limit is worked out from. Days counted before ratings and new cards were recorded, and records from older app versions, have no `ratings` or `newCards`, so a day's ratings can add up to less than its count. | None: only that device writes it. |
| `lesson_order` | account (one record) | The lesson tree's manual order. | Newest wins. |
| `new_card_lesson` | language (`Lesson.languageKey`) | The lesson whose new cards were last started in a review opened from it (`lessonId`), and when (`at`): the review of every lesson starts its new cards there (#225). | The later `at` wins. |
| `seen_sentence` | language (`Lesson.languageKey`) and sentence | When a review card of the language last showed the sentence with its answer (`lastShown`), and on how many cards (`count`) (#584). Not deleted when its sentence is: a device drops it at its next start. | Merged: the later `lastShown` and the larger `count`. |
| `settings` | account (one record) | Review limits per 24 hours (`maxReviews24h` and `maxNewCards24h`: the default sizes, which a language without its own uses. `null` is no limit and 0 is a limit of 0; an app from before #331 read 0 as no limit and can't read `null`, so every device needs the new app), autoplay, the pronunciation lines shown, whether AI features are shown, and the general custom AI instructions (`aiInstructions`). What is set for one language is in the four `language_…` kinds below. A record from before #494 also holds those by language; they are not read. | Newest wins. |
| `language_max_reviews` | language (`Lesson.languageKey`, such as `zh-tw`) | The 24-hour review limit of a language that has its own (`size`; `null` is no limit). A record per language, so a change in one language never overwrites another's (#494). A key an older app wrote for a variant that is now merged (`zh` for `zh-cn`, `de-at` for `de`) is read as the merged one. | Newest wins. |
| `language_max_new_cards` | language (`Lesson.languageKey`) | The same for the new-card limit. | Newest wins. |
| `language_ai_instructions` | language (`Lesson.aiInstructionsKeyOf`, such as `ko` or `zh`) | The learner's AI instructions for that language (`text`), added only to its chats. Mandarin's regions share `zh`, so a change made while Taiwan's or Mainland's is shown is the same record, and the later wins. | Newest wins. |
| `language_reading_style` | language (`Lesson.languageKey`, such as `zh-cn` or `yue`) | How the language's readings are shown, when not the default way (`style`: `otherTones`, tone numbers for pinyin and raised numbers for Jyutping, `toneColors`, and `ipa`, only when a word's IPA is shown). | Newest wins. |
| `pack` | large push | Many records of the kinds above, each with its own `updatedAt` (see [Packs](#packs)). | Never changed after it is written. |

Why it is split this way:

- **SRS progress is apart from everything else.** A review rewrites one `card` record (about 300
  bytes), not a lesson. Editing a card's back note on one device while reviewing it on another does
  not lose either change, because the note is in `vocab` and the schedule is in `card`.
- **Shared things are stored once.** Entries with the same vocab id share details and progress in
  the app, so they share one `vocab` record and its two `card` records, however many lessons contain
  the word.
- **Activity is never in conflict.** Each device writes only its own `activity` records, and the
  totals are the sums across devices, so two devices studying offline on the same day both count.
  The heatmap and the rolling review and new-card limits read these sums, so studying on two devices
  does not double the daily limit.
- **Activity by language.** An `activity` record also has `languages`: for each language reviewed
  that day (the lesson's language, such as `ko` or `zh-tw`; a share an older app records under a key
  that is now merged, such as `zh` or `de-at`, is added to `zh-cn` or `de`), its share of the
  record's `count`, `ratings`, `newCards` and review times. The app shows one language at a time and
  gives each its own 24-hour limits, so it reads the shares. Reviews made before languages were
  recorded, or on a device with an older app, are in the record's totals and in no share; each
  device counts them under one language it settled on (the one reviewed the most at the time). An
  older app ignores `languages` and keeps reading the totals. A day with no such reviews has no
  `languages`, so its record does not change.
- **A discussion is merged, not replaced.** Asking the AI about the same word on two devices would
  otherwise keep only one side's messages.
- **Seen sentences are a record each.** A review adds one small record to its `card` and `activity`
  ones, instead of rewriting a list that grows to thousands, and no device can overwrite the
  sentences another one saw. The larger count is kept rather than the sum, so a sentence shown on
  two devices before they sync is counted on one of them; new cards are ordered only by whether it
  was seen.
- **A typed question's count is not summed.** The newest record wins, so a question sent on two
  devices before they sync counts the uses of one of them. The count only orders the questions
  offered, so that is not worth a record per device as `activity` has.

Two devices reviewing the same card offline: the later review wins, and the earlier one is lost from
the schedule but still counted in activity. This app accepts that, because it is simpler than
replaying both reviews.

## Record ids

The server sees each record's kind and id, so an id must not give away content. A generated vocab id
is `auto-` and an unkeyed SHA-256 of the language, word and meaning, so anyone could test it against
a dictionary. An explicit `id` from a lesson file can be a plain word.

So the record id is a keyed hash of the local id:
`base64url(HMAC-SHA256(idKey, kind + ":" + localId))`, 43 characters, with
`idKey = HKDF(dataKey, "record-id")`. Only devices with the data key can compute it. The local id is
kept inside the encrypted data, so a pulled record maps back to it. An `activity` record's local id
is `<device id>:<YYYY-MM-DD>`, where the device id is random, made once per install, and kept with
the sync sign-in. A `question` record's local id is the language code, the chat kind and the
question's normalized text (lowercase, without spaces or punctuation): `ko:word:is{}formal`. The
single records use `lesson_order` and `settings` as their local ids. A language's limit or AI
instructions use the language's key, such as `ko`.

## Encrypted envelope

A record's `data` is:

```json
{"v": 1, "n": "<nonce, base64url>", "c": "<ciphertext, base64url>"}
```

The ciphertext is `AES-256-GCM(dataKey, gzip(JSON))`, with a random 96-bit nonce and
`kind + "\0" + record id` as associated data, so the server cannot move a record to another kind or
id. The JSON holds `localId`, `schema` (this kind's format version, starting at 1) and the contents.

A device that pulls a record with a `schema` newer than it understands keeps the record as it came
and does not overwrite it, and asks for the app to be updated. Otherwise an old version would push
back a record with the fields it does not know dropped.

## The data key on the device

A device unlocks the data key once per sign-in: it derives the keys from the password, downloads the
wrapped key with `GET /account`, and unwraps it. The unlocked key is kept in the keychain with the
server, the email and the account's `createdAt`, so a sync does not derive keys from the password
every time. Signing in, signing out or changing the sign-in removes it, so it is unlocked again for
the new sign-in.

## Large records

The Worker refuses `data` over 32 KB, which leaves about 24 KB of compressed content, roughly 80–100
KB of Markdown or JSON. Lesson Markdown, a long discussion, or a lesson with several hundred words
can be bigger. Such a record is split:

- Parts are stored as records of the same kind, with local ids made of the record's local id, a NUL
  character and the part number from 1. No id contains NUL, so a part cannot have the same id as
  another record. Each part holds a slice of up to 16 KB of the compressed bytes.
- The record itself then holds `parts` (the count) and `sha256` (of the whole compressed content)
  instead of the contents.
- Parts are pushed before the record that lists them. A device assembles the content only when every
  part is present and the hash matches; until then it keeps its own copy.
- Parts that are no longer needed (after the content shrinks) are deleted.

## Packs

A first sync uploads the whole library: at least a `vocab` and a `card` record per word, so
thousands of records, more than the Worker's daily write limit (see
[Staying inside the free plans](server.md#staying-inside-the-free-plans)) allows. Deleting a large
lesson can mean thousands of deletions too. A push of at least 200 records
(`SyncEngine.packThreshold`), counting deletions, therefore goes in packs, on any device and at any
time, such as after importing or deleting a large lesson:

- A pack is a record of kind `pack` whose contents list whole records, each with its kind, local id,
  `updatedAt`, schema and contents, and deletions, each with its kind, local id, `updatedAt` and
  `deleted: true` but no contents. Changes and deletions share packs. gzip shrinks a list of similar
  records several times, so one pack holds a few hundred records, and a library of 10,000 records
  costs a few dozen writes instead of 10,000.
- Its local id is the device id, the time and a number, so packs never replace each other. A pack is
  never changed or deleted after it is written; a later change to a record in it is pushed on its
  own, as usual.
- A pulled record replaces another copy of it only when its `updatedAt` is newer, whether the copies
  came in the same pull or not, and from a pack or on their own. An old copy in a pack, pulled after
  a newer one, is ignored. A deletion is one more copy: a deletion in a pack wins over older copies
  and loses to newer ones, so a record recreated later on another device comes back, and an older
  copy pulled afterwards does not.
- A deletion pushed on its own carries only the server id, so a pulled one is matched against the
  records in packs as well as this device's, and a record deleted after it was packed stays deleted
  on a device that joins later. A deletion in a pack carries its kind and local id, so it needs no
  matching.
- Records that were split, whether changed or deleted, and records too large for a pack, are pushed
  on their own, so their parts are replaced or deleted on the server. Fewer than 200 pending
  records, deletions included, are all pushed on their own.
- A pack has schema 3. Schema 2 packs, from before packs held deletions, are still read. An app from
  before packs, or from before they held deletions, reports that it needs an update instead of
  misreading one or ignoring its deletions.

A pack's contents stay on the server after its records change, so the server holds up to about twice
the library. Reading is not limited, and a device that joins later pulls them all once.

A deletion pushed on its own replaces the record's server row with an empty one. A deletion in a
pack doesn't touch that row: the old ciphertext stays on the server next to the pack, and devices
ignore it because the deletion is newer. So server storage only grows until compaction (#354)
exists. That is acceptable for one account, and well inside D1's free storage; it is the price of
pushing thousands of deletions in a few writes instead of over several days.

## Deleting

Deleting a lesson, sentence, merge or split record, discussion, typed question or Markdown pushes a
tombstone for it, and for its parts. When 200 or more records are pending, as after deleting a large
lesson, the deletions go in packs instead, a few writes for thousands of them (see [Packs](#packs));
a record that was split is still deleted on its own, with its parts. A typed question is deleted
when it is removed from the suggestions, or when it is one of the least recently used past the 100
kept.

`seen_sentence` records are not deleted with their sentence either: a device can't tell a deleted
sentence from one it hasn't pulled yet, and the record left behind is small. `vocab` and `card`
records are never deleted because a lesson was removed. Whether a word is still used depends on
every lesson on every device, and one device deleting the last lesson that it knows of while another
imports the word again would lose that word's progress. An unused `vocab` or `card` record costs a
few hundred bytes, and it brings the progress back if the word is imported again. Pruning them can
come later, once every device is known to be in sync.
