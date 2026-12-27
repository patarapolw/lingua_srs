# Worker API

Routes live under `/v1`. Except for the first two and the two recovery routes, they need
`Authorization: Basic base64(email:authKey)`; a wrong email or key is always
`401 invalid_credentials`. An unconfirmed account gets `403 email_not_confirmed` on normal account
operations, but can use `DELETE /account` with its correct credentials to delete the pending account
and code. Bodies are JSON, errors are `{"error": "<code>"}`, and nothing is cached.

| Route | Purpose |
| --- | --- |
| `POST /accounts` | Starts an account ([Creating an account](accounts.md#creating-an-account)). `400 invalid_account`, `429 signups_paused`, `502 email_failed`. |
| `POST /accounts/confirm` | Body `{email, authKey, code}`. Returns `{status: "verified"}`; every failure is `400 invalid_code`. |
| `POST /accounts/recovery` | Body `{email, recoveryKey}`. Returns `{wrappedDataKey}`, the data key wrapped by the recovery code. No authentication: the code is the credential. Every failure is `400 invalid_recovery`. |
| `POST /accounts/recovery/complete` | Body `{email, recoveryKey, authKey, wrappedDataKey, kdf}`. Replaces the password as `PUT /account` does and uses up the code. Returns `{status: "ok"}`; every failure is `400 invalid_recovery`. |
| `GET /account` | Returns `{wrappedDataKey, kdf, createdAt}`. `createdAt` (milliseconds) identifies the account ([Other devices](accounts.md#other-devices-after-a-deletion-a-password-change-or-a-recovery)). |
| `PUT /account` | Changes the password with `{authKey, wrappedDataKey, kdf?}`; the data is untouched. |
| `DELETE /account` | Deletes the account and everything in it. Also available to an unconfirmed account with the correct credentials. |
| `PUT /account/recovery` | Sets or replaces the recovery code with `{recoveryKey, wrappedDataKey}`: the auth key derived from the code, of which only a hash is stored, and the data key wrapped by the code. Returns `{status: "ok", createdAt}`. Counts as one write against the daily limit (`429 quota_exceeded`); `400 invalid_recovery`. |
| `POST /account/pairing` | Creates a short-lived one-time pairing invite and returns its token. The body contains only the encrypted pairing payload. |
| `GET /pairings/{token}` | Redeems and consumes an invite, returning its encrypted payload. No authentication: the 256 bit token is the secret. |
| `GET /changes?since=N&limit=M` | Records changed after cursor `N` (default 0), oldest change first, at most 500. Returns `{records, cursor, hasMore}`. |
| `POST /changes` | Body `{records: [...]}`, 1 to 100 records. Returns `{accepted: n}`. |
| `GET /inbox` | Returns `{items: [{id, text, createdAt}]}`, at most 100. |
| `POST /inbox` | Body `{text}`, up to 64 KB. Returns `201 {id}`; `429 inbox_full` at 100 items. |
| `DELETE /inbox/{id}` | Removes an item once imported or dismissed. Removing a missing item is not an error. |

A record is `{kind, id, updatedAt, deleted, data}`. `kind` is lowercase letters, digits and `_`;
`id` is up to 128 characters; `data` is the encrypted envelope, an object of up to 32 KB that the
server never looks inside. `updatedAt` is milliseconds on the device clock, and a date more than a
day ahead is refused, because it would win every conflict for good. A deleted record stays as a
tombstone and its `data` is dropped.

## Conflicts

The record with the newest `updatedAt` wins. An older or equal copy is ignored and not counted in
`accepted`, so repeating a push is harmless. Every stored change gets the account's next `seq`, and
that is the pull cursor, so a device never misses a change however its clock drifts.

## Dictionary inbox

The dictionary app signs in with the same email and password, like another device, so it can encrypt
what it posts. The text is in the [lesson format](../lesson-format.md) (a new lesson, or a lesson
name plus the new vocab to add). LinguaSRS decrypts and lists the inbox, shows the existing import
preview and validation, and only then imports. All parsing stays in `YamlParserService`.

## D1 schema

The ordered migrations in `worker/migrations/` define the schema. In short:

- `accounts`: `email` (key), `auth_hash` (SHA-256 of the auth key), `wrapped_data_key`, `kdf`,
  `verified_at`, `created_at`, and the recovery code's `recovery_hash` (SHA-256 of the recovery auth
  key), `recovery_wrapped_data_key` and `recovery_created_at`, all null until a code is made
  (migration `0003_recovery_codes.sql`).
- `email_codes`: one pending code per email, stored as a hash, with its attempts and expiry.
- `records`: `(email, kind, id)` is the key; `seq`, `updated_at`, `deleted` and the encrypted
  `data`; indexed by `(email, seq)` for pulling.
- `inbox`: encrypted items waiting to be imported.
- `usage`: the daily counters behind [the limits](server.md#staying-inside-the-free-plans).
- `pairing_invites`: hashed one-time tokens, encrypted credentials and expiry times.

A stored record is changed by an upsert that only applies when the incoming `updatedAt` is newer,
and that gives it the account's next `seq` in the same statement.
