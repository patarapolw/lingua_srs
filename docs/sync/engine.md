# How a sync runs

## Change tracking

The device notices changes by comparing contents instead of marking each edit, so no edit path can
be missed. `SyncSnapshot` builds every record from the app's state, and `SyncChangeTracker` keeps a
hash of each one: the first 16 bytes (128 bits) of the SHA-256 of its canonical JSON, as base64url
without padding, 22 characters.

The hash is only compared for equality on this device and never sent, so 128 bits is plenty. Sync
states saved before #371 held the full SHA-256 as 64 hexadecimal digits (version 1 of the state);
they are shortened when loaded, which gives the same hash the new code makes for the same data, so
no record looks changed and nothing is pushed again.

A record whose hash changed gets `updatedAt` set to the time the change was noticed and becomes
pending. A record that is gone becomes a pending deletion, except `vocab` and `card` records, and
records the server never had. Those are forgotten instead, since a deletion would cost a write and
change nothing: on a first sync, for example, lessons and sentences this device merges into pulled
copies with other ids. A record counts as on the server once a pull has shown it, or once a push
holding it has started, since a push can reach the server without its reply reaching the device.

The first run after signing in sees every record as new, which is how data from before sync gets
pushed. If the device clock has been set back, the new `updatedAt` is still later than the last one.

Reading and hashing every record takes about a second on a library of 11,000 words, so it never
holds the UI isolate in one go (#371). `SyncSnapshot.build` takes which records exist at once, but
builds each record's contents only when it is first read, from the app's objects as they are then,
and keeps them. `SyncChangeTracker.trackInSlices` reads and hashes them in slices of about 8 ms and
lets frames be drawn between slices. A record edited after it was read is noticed by the next check.
The pull reads only the records it needs.

The tracker also keeps the pull cursor and a random device id, which names this device's `activity`
records. It is stored on the device only, never in a backup, and a restore leaves it alone.

It holds a record for everything in the library (about 100,000 on a large library), so it has a file
of its own, `sync_state.json` in the app support folder (`SyncStateStore`), instead of a preference:
in SharedPreferences, every save copied the whole state over the platform channel, and Android
rewrote the whole preferences file.

A save encodes and writes the file off the UI isolate, to a temporary file that is then renamed over
the old one, so a crash mid-write never leaves half a state. It is saved only when something in it
changed (`SyncChangeTracker.revision`): noting local changes that finds none, and a sync with
nothing to pull or push, write nothing (#371).

a state that cannot be read starts again, which only means every record is pushed once more. The
first load after updating moves a state from the preference `lingua_srs_sync_state`, where versions
before #371 kept it, to the file and removes the preference. The web demo, which has no files and no
sync, keeps it in that preference. Records in the file use short field names (`h` for the hash, `t`
for `updatedAt`; version 2 of the state).

Signing out forgets the records and the cursor but keeps the device id, so signing in again does not
count this device's activity twice. Restoring a backup on a signed-in device is seen as edits:
records missing from the backup become deletions.

Changes are checked by `AppProvider.trackSyncChanges`. The sync engine calls it before each sync,
and calls after edits come with scheduling (steps 4 and 6 in #2).

## Sync engine

`SyncEngine.sync` runs one sync of an account:

1. `GET /account`. A `createdAt` different from the one the data key was unlocked with means the
   account was re-created: it stops, changes nothing, and reports it. A `401` stops the same way.
2. Notes local changes ([Change tracking](#change-tracking)).
3. Pulls everything after the stored cursor and decrypts it. Parts are kept until their head
   arrives. A record that cannot be decrypted or put together is skipped and counted.
4. Decides each pulled record:
   - its own push coming back, or a version it already has: nothing to do;
   - written by a newer app (a newer `schema`): left alone here and never pushed over, and reported;
   - changed on this device too: the newer `updatedAt` wins, except AI discussions, whose messages
     are merged and pushed, and a sentence this device edited that another device deleted, whose
     edit is kept and pushed with a newer `updatedAt` (another device deletes a sentence when it
     merges duplicates, #90);
   - otherwise applied.
5. Applies the pulled records through a `SyncRecordStore`, notes what they now hash to so they are
   not pushed back, and moves the cursor. The state is saved once, just before the push starts, with
   what the pull brought and which records the server may now have; a sync that stops before then
   only pulls the same changes again.
6. Pushes what is still pending: packs when there are many (see [Packs](records.md#packs)), holding
   changes and deletions, whole records, or parts followed by their head, deletions as tombstones,
   and tombstones for parts a record no longer needs. A record counts as pushed once the batch
   holding it, and all its parts, reaches the server, so a push stopped partway goes on from there
   next time. The state is saved again when the push ends or stops, so a sync saves it at most
   twice. The app sends at most 100 records and about 900 KB a request, under the Worker's 1 MB body
   limit; packs are near 32 KB each, so a batch of them holds about 28.

## Applying pulled records

`SyncApplier` is the reverse of `SyncSnapshot`, and `AppProvider` is the engine's store: it applies
a batch, saves only what changed, and updates the screens.

- A word's details (`vocab`) and its cards' progress (`card`) are changed in place, so every lesson
  with that word and any open study screen see the change. A lesson pulled with new words gets their
  details and progress from the same batch. A `vocab` or `card` record for a word that no lesson on
  this device uses is dropped.
- A pulled lesson keeps this device's Markdown until a `lesson_md` record changes it.
- Other devices' `activity` records are kept apart from this device's counts
  (`lingua_srs_sync_remote_activity`). The activity calendar and the rolling 24-hour review limit
  add them up; the new-card limit already counts every device, because it comes from the cards'
  first-review dates.
- Merge history keeps the newest 20 records, as on one device.

## When the app syncs

While a device is signed in, the app syncs on its own (`SyncScheduler`, in `main.dart`):

- when it starts, or right after signing in;
- when it comes back to the foreground;
- 20 seconds after the last change in the app, if a record actually changed. Each change restarts
  the wait, so a study session syncs once it pauses, not after every card;
- again on its own after a sync that could not reach the server, or that the server failed (5xx):
  after 30 seconds, then waiting twice as long each time, up to 5 minutes, until a sync goes
  through. A rejected sign-in or a re-created account is not retried.

*Sync now* in Settings syncs at once. Settings also shows when this device last synced and, if the
last sync stopped or was incomplete, why: no connection, a sign-in the server no longer accepts, a
re-created account, records from a newer version of the app, or records that could not be read. None
of these change the data on the device, and the app keeps working offline.

A sync unlocks the data key only when it has none for this sign-in. The key is kept with the auth
key, so later syncs do not derive keys from the password. Signing out or into another account clears
the sync state and the last sync time; a new password for the same account keeps them.

## Joining an account with data

Signing in on a device that already has lessons and progress merges them with what the account has,
on that device's first sync:

- **Stamps.** Until a device has pulled once, a record it sees for the first time is stamped with
  when it last really changed, not with the time of signing in: a card's last review, a discussion's
  latest message, or when a typed question was last sent. Anything else is stamped 0, so the
  account's copy wins. Edits made after that are stamped as usual.
- **Words.** A word imported on both devices without an explicit `id` has the same generated id on
  both, so it is one `vocab` record, but its cards have different ids. The card reviewed more
  recently keeps its progress, under the account's card id, and it is pushed back if it came from
  this device.
- **Lessons.** Each device gives a lesson its own id. On the first sync, a local lesson with the
  same title (ignoring case) and folder as a pulled lesson is merged into the pulled one, keeping
  the words only this device has. Its Markdown keeps the account's text and adds, at the end, each
  block (text between blank lines) that only this device has. Lessons that only one side has stay as
  they are. After the first sync, lessons with the same name are kept apart.
- **Anything the app keeps of its own** instead of a pulled copy, such as a newer card or a merged
  lesson, is pushed back with a newer `updatedAt`, so the other devices get it too.

The same sentence imported separately on two devices arrives as two records with different ids. As
soon as a sync applies it, the app merges sentences of a language with the same text into one and
points the words at it, as it does at startup. Every device keeps the same copy (the one with a
recording, then the smallest id), so the copy removed on one device is the one removed on the others
too. Choosing by list order instead made each device keep its own copy and delete the other's,
losing the sentence everywhere (#90).

The same text in two languages stays two sentences (#612). A sentence's language is that of the
words using it, else of its lesson, else its own `language`; one whose lesson isn't on this device
yet is left alone, as a push that stopped partway may bring the lesson later. Where words of two
languages use one sentence, as before #612, each other language gets a copy with the id
`<id>-<language>` (`…-yue`), the same on every device. A device on an app version from before #612
merges them again when it syncs, and the next updated device to sync gives the copies back, with the
notes of the one that was kept: update every device before importing the lessons again.

A pulled sentence's text also gets each word's emphasis fitted to it, as an edit on this device
would, in case the lesson record holding that emphasis is older.

## Write budget

A review writes one `card` record. The engine merges repeated changes to a record into one push, and
writes a day's `activity` record once per push rather than once per review. The Worker allows 2,000
record writes per account per day, which covers several hundred reviews a day even when each one is
pushed on its own. A first sync, or any push of 200 records or more, deletions included, goes in
packs (see [Packs](records.md#packs)), so a whole library, or deleting a large lesson, fits in a
day's limit. If a push does pass the limit, it stops with `429 quota_exceeded`, the batches that got
through stay marked as pushed, and the next sync after midnight UTC sends only the rest.
