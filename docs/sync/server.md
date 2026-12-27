# The sync server

## Server address

The address of the hosted Worker is not in git. It is read at build time from the `SYNC_ENDPOINT`
setting:

```
cp env.example.json env.json    # env.json is git-ignored
flutter run --dart-define-from-file=env.json
flutter build apk --dart-define-from-file=env.json
flutter clean                                   # before a Windows release build, see below
flutter build windows --release --dart-define-from-file=env.json
```

Add
`--dart-define=GIT_DESCRIBE=$(git describe --tags --always --dirty) --dart-define=GIT_BRANCH=$(git branch --show-current)`
to a build you install, so *About* shows which commit and branch it is from
([release.md](../release.md#building)).

Windows release builds keep only the icons the app uses in their copy of the icon font, and the
Flutter tool does not redo that step when only Dart code changes: its inputs leave out the compiled
app (`app.dill`). An incremental release build then ships the font from an earlier build, and icons
added since are blank (#124). Android builds were not affected. Run `flutter clean` first, or build
with `--no-tree-shake-icons`, which ships the whole font (about 1.6 MB).

In VS Code, run the `lingua_srs (sync server)` launch configurations, and use the `(sync server)`
tasks to build. In Android Studio or IntelliJ, run the shared `lingua_srs (sync server, …)`
configurations, which pass the flag as *Additional run args*. In both editors, the profile and
release ones are `lingua_srs (sync server, logging, …)`: they also pass
`--dart-define=REVIEW_LOG=true`, `--dart-define=PERF_LOG=true` and
`--dart-define=QUESTION_LOG=true`, which record the review log, the performance log and the question
log (see [Logs for developers](../features/backup.md#logs-for-developers), #361, #367, #340), so
build public releases from the terminal without it.

Both need `env.json` to exist; the plain configurations work without it, and then the app has no
Sync section. The **Build** menu in Android Studio does not pass the flag, so build from the
terminal or a task.

The flag also reads a `.env` file, and either format works; JSON is used here because it is strict,
and every editor understands it. Either way the values are compiled into the app, so only put things
in it that you could print on the app's own screen.

The address ends up inside the shipped app, so it is configuration and not a secret; keeping it out
of git stops forks and test builds from pointing at the hosted server. A build without it has no
Sync section in Settings. `http://` is only accepted for a local Worker (`localhost`, `127.0.0.1`,
`10.0.2.2`).

## Running your own

```
cd worker
npm install
cp wrangler.example.jsonc wrangler.jsonc    # git-ignored; put your real values here
npx wrangler d1 create lingua-srs-sync      # copy its database_id into wrangler.jsonc
npm run migrate                             # applies migrations/ to that database
npx wrangler secret put RESEND_API_KEY      # a Resend key, for a domain you verified there
npm run deploy
```

Set `MAIL_FROM` in `wrangler.jsonc` to an address on the domain you verified with Resend. The
example config sets `workers_dev` and `preview_urls` so that `wrangler deploy` does not warn: the
Worker is served on its `workers.dev` address until you move it to your own domain (see
[admin.md](../admin.md#serve-sync-from-your-own-domain)), and preview URLs, which would expose every
uploaded version with the production database attached, are off. Then build the app with
`SYNC_ENDPOINT` set to the Worker's address (see [Server address](#server-address)).
`wrangler.jsonc` and `.dev.vars` are git-ignored, so your database id and address never reach git.

Apply database migrations to the configured D1 database before deploying Worker code that depends on
them. If a pairing request fails with a server error after an update, check
`npx wrangler d1 migrations list DB --remote` and apply pending migrations with `npm run migrate`;
the Worker needs the `pairing_invites` table created by migration `0002_pairing_invites.sql`.
Recovery codes need the columns added by `0003_recovery_codes.sql`; without them, making a code
fails with a server error.

For local development, `cp .dev.vars.example .dev.vars`, run `npm run migrate:local` and
`npm run dev`. Confirmation codes are printed to the console instead of being emailed. `npm test`
runs the tests against a local D1.

## Staying inside the free plans

Cloudflare's free plans have no bill: past their daily limits requests simply fail, so the worst
case is that sync pauses until the next UTC day while every app keeps working offline. The Worker
adds its own limits so one account, or a flood of signups, cannot use everything up. They are
settings in `wrangler.jsonc`:

- `MAX_EMAILS_PER_DAY` (default 50): confirmation emails sent across all accounts. Keep it under
  your email provider's free limit (Resend's free plan allows 100 a day). When it is reached,
  signups answer `429 signups_paused` until the next UTC day.
- `MAX_WRITES_PER_DAY` (default 2000): records, inbox items and recovery codes one account can write
  per UTC day, answered with `429 quota_exceeded` and a `Retry-After`. Reading is not limited.
- A record is at most 32 KB, a push 100 records and 1 MB, an inbox item 64 KB.

A changed record costs about three D1 row writes (the row and its two indexes), so the free plan's
100,000 writes a day is roughly 30,000 record changes. The app should merge repeated changes to one
card into a single record and push in batches.

Failed sign-ins and recovery attempts per address are not limited by the Worker, which cannot count
attempts without spending D1 writes on them. Each operator sets up the limit in Cloudflare (#130):
serve the Worker from a custom domain, add a rate limiting rule for `/v1/*` there (the free plan
allows one rule, which is enough), rebuild the app with the new `SYNC_ENDPOINT`, and only then set
`workers_dev` to `false`, because rules apply to traffic through your own domain and not to the
`workers.dev` address. The steps, in order, are in
[Serve sync from your own domain](../admin.md#serve-sync-from-your-own-domain). Whether a given
server has the rule depends on its operator having done them.
