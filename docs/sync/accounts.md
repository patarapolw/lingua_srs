# Accounts and keys

## Accounts

An account is an **email** (its unique identifier, lowercase) and a **password** the user chooses. A
device signs in by:

- typing the email and password,
- choosing *Use copied link* after copying a one-time pairing link from a signed-in device, which
  works on a desktop that cannot scan a QR code and asks to confirm first,
- scanning the one-time pairing link's QR code on a mobile device opens the app, which asks to
  confirm and then signs in.

```text
linguasrs://pair?token=<one-time-token>#<encryption-key>
```

The link contains no plaintext password. The device encrypts the pairing credentials with a random
key in the URL fragment; the Worker stores only the encrypted payload and a hash of the one-time
token. The link expires after 10 minutes and can be redeemed only once. It is still a bearer
credential granting access to the account, so only share it with a device you control. Copy it to
the clipboard for desktop sign-in, or scan the QR code on mobile. Pairing credentials are stored in
the device's secure storage and are never included in a backup.

Before a pairing link signs a device in, the app shows the email and the server and asks. A link can
come from anywhere (a message, a web page, a poster with a QR code), and signing in to someone
else's account would sync this device's lessons into it. A release build also follows pairing links
only to the built-in server, so a link cannot move the device onto another one; debug and profile
builds allow a local Worker. A link that carries a password itself is not accepted.

An email or a password can contain any characters, including spaces, emoji and characters from any
script. The same text typed on different devices can be different characters (an accent typed as one
character or as a letter and a combining mark, full-width letters and digits), and equivalent
spellings must give the same account and the same keys.

So the email is trimmed, put in Unicode form NFKC, lowercased and put in NFKC again, in the app and
in the Worker alike, and the password is put in NFKC before key derivation. The saved password stays
exactly as typed, with its spaces, and plain ASCII is unchanged, so accounts with an ASCII password
are not affected.

The one thing that cannot be kept is half of a surrogate pair (an invalid character with no UTF-8
form), which is refused instead of being silently changed. A text field cannot hold a newline, so
one pasted into the password field is dropped. The tests build their awkward characters at random
from a seed instead of writing them out, so they cover more than anyone thought of, and a failure
can be replayed from its seed. A password may even start with a byte order mark (U+FEFF); the saved
sign-in link is read with a decoder of its own, because the standard one would drop that character.

## Keys

The password never leaves the device. Everything the server sees is derived from it on the device:

```text
master  = Argon2id(password, salt = "linguasrs:" + email)
authKey = HKDF(master, "auth")      sent as the Basic credential email:authKey
wrapKey = HKDF(master, "wrap")      never leaves the device
```

The app computes Argon2id with hashlib's pure Dart implementation off the UI isolate, so key
derivation does not depend on loading a platform-native library (`serverpod_argon2` failed to load
on Android). hashlib replaced cryptography_plus's `DartArgon2id` (#167): it is about twice as fast
and gives the same bytes, so existing accounts keep their keys. A known-answer test and a comparison
with `DartArgon2id` in `test/services/sync/sync_account_crypto_test.dart` guard this.

Argon2id is slow on purpose, so the app derives these keys **once per sign-in**, not once per step.
It keeps the last derived keys in memory only (never on disk, in preferences or in logs), matched on
email and password, and reuses them for creating and confirming an account, the sign-in check and
the first sync that unlocks the data key. The keys are dropped when that sync has unlocked the data
key, after a failed sign-in or password change, on sign-out and account deletion, and after five
minutes at the latest. Changing the password replaces them with the keys of the new password. The
derived bytes are unchanged, so existing accounts keep working.

The server stores only `SHA-256(authKey)`, not the auth key itself.

Records are encrypted with a random 256-bit **data key** created with the account. The server keeps
it wrapped: `AES-256-GCM(wrapKey, dataKey)`. A new device signs in, downloads the wrapped key and
unwraps it. Because the password only wraps the data key, **changing the password re-wraps one key
and re-encrypts nothing**. Each record is `AES-256-GCM(dataKey, data)` with a random nonce and the
record's `kind` and `id` as associated data, so a record cannot be swapped for another.

The server can still see the email, each record's `kind` and `id`, `updatedAt`, whether it is
deleted, and sizes. A record's `id` is a keyed hash, so it does not reveal the word or lesson behind
it (see [Record ids](records.md#record-ids)). Everything inside `data` is hidden.

If the password is forgotten and no device is signed in, only a recovery code (below) can unlock the
data. The email can be used to reset the account, but not to bring the data back.

### Recovery code

A recovery code is a second way to unwrap the data key, for when the password is forgotten and no
device is signed in (#127). The device makes it and the server never sees it:

```text
secret       = 160 random bits                 the code, shown once
recoveryAuth = HKDF(secret, "recovery-auth")   sent; the server stores SHA-256(recoveryAuth)
recoveryWrap = HKDF(secret, "recovery-wrap")   never leaves the device
```

The server gets `recoveryAuth` and `AES-256-GCM(recoveryWrap, dataKey)`. Both are derived with a
zero salt, as the password keys are.

HKDF and AES-256-GCM are the same primitives as the password keys (`SyncAccountCrypto`), with labels
of their own. The secret is random rather than chosen, so it needs no Argon2id: 160 bits cannot be
guessed, unlike a password. The issue's first idea was to show the data key itself; a separate
secret that wraps it keeps the data key off paper, lets a new code replace an old one without
re-encrypting anything, and lets the server check a code (through `recoveryAuth`) without learning
it.

The code is the secret in [Crockford base32](https://www.crockford.com/base32.html), 32 characters
in 8 groups of 4, such as `7K3M-0QWE-…`. It uses digits and capital letters without I, L, O and U,
so nothing can be read as something else. Reading it back ignores case, spaces and hyphens, and
takes `O` as zero and `I` or `L` as one. It has no check character: a mistyped code is refused by
the server when it is used.

- **When.** An account gets a code as soon as its email is confirmed, while the keys derived for the
  signup are still in memory: the app unwraps the data key, makes the code, uploads it with
  `PUT /account/recovery` and shows it. A signed-in device can make a new one from *Settings → Sync
  → Recovery code*, which is also how accounts from before recovery codes get one. If making it
  fails at signup, the device is signed in anyway and says to try again from Settings.
- **Only the newest works.** A new code replaces the old one on the server; the app says so before
  making one and on the code's dialog.
- **Shown once.** The code is shown in one dialog, which closes only after the person ticks that
  they saved it, and not by tapping outside. It can be copied. The code and its keys are kept in
  memory only, for as long as that dialog is open: never on disk, in preferences, logs, error
  messages or backups.
- **Password changes keep it.** A password change re-wraps the same data key, so the
  recovery-wrapped copy still matches and the code keeps working.
- **Using it.** On a device that is not signed in, *Settings → Sync → Forgot password? Use recovery
  code* takes the email, the code and a new password (checked against the password rules, as for a
  new account). Then:
  1. The device reads the code (a code it cannot read is refused before anything is sent), derives
     `recoveryAuth` and `recoveryWrap`, and sends `{email, recoveryKey: recoveryAuth}` to
     `POST /accounts/recovery`.
  2. The Worker hashes the key and compares it with `recovery_hash` in constant time, doing the same
     work for an unknown email, an account without a code and an unconfirmed account. It answers
     with the recovery-wrapped data key, or `400 invalid_recovery` for every failure.
  3. The device unwraps the data key with `recoveryWrap`, derives the keys of the new password
     (Argon2id, as at sign-in), wraps the data key with the new `wrapKey`, and sends
     `{email, recoveryKey, authKey, wrappedDataKey, kdf}` to `POST /accounts/recovery/complete`.
  4. The Worker checks the code again and, in one statement that only applies while the code is
     still the one it checked, replaces `auth_hash`, `wrapped_data_key` and `kdf`, and clears the
     recovery columns. Pairing invites are dropped, as after a password change. No record is
     re-encrypted, and `createdAt` is kept, so the account is the same one to other devices.
  5. The device saves the sign-in and, while the new keys are in memory, makes and shows a new
     recovery code, since the old one is used up. If that fails, it says to make one from Settings.
- **Other devices** are refused at their next sync, exactly as after a password change (see below):
  they sign out and sign in with the new password.
- **Guessing.** Every failure is the same answer, and a code has 160 random bits, so it cannot be
  guessed. The Worker does not count failed attempts, for the same reason as sign-ins (it would cost
  D1 writes); a Cloudflare rate limiting rule for `/v1/*`, which each operator sets up (#130, see
  [Staying inside the free plans](server.md#staying-inside-the-free-plans)), covers these routes
  too. A successful recovery writes one row and uses the code up, so it is not counted against
  `MAX_WRITES_PER_DAY`.

## Where credentials are kept

Sign-in details, the account's unlocked data key and the DeepSeek key go in the OS keychain through
`flutter_secure_storage`, not in preferences.

- **Linux**: building needs `libsecret-1-dev` (`libsecret-devel` on Fedora), and running needs a
  Secret Service keyring, such as GNOME Keyring or KWallet, unlocked in the session. A locked or
  missing keyring does not crash the app.
- **macOS**: the app uses the login keychain, so it needs no `keychain-access-groups` entitlement
  and no provisioning profile, and an ad-hoc signed build can store credentials. The sandbox
  entitlements include `com.apple.security.network.client`, without which every outgoing request
  fails.
- **Windows**: nothing to set up. They are not in Credential Manager: they go in
  `flutter_secure_storage.dat` in the app's data folder (`%APPDATA%\cc.polv\lingua.srs`), next to
  the preferences, encrypted with DPAPI for the signed-in Windows user. A copy of that folder
  includes them, but only the same Windows user can decrypt them.
- **Android, iOS**: nothing to set up.

`integration_test/platform_test.dart` stores and reads a secret and makes an HTTPS request on a real
build. The Desktop workflow runs it on macOS and Linux (with GNOME Keyring under `dbus-run-session`)
whenever platform code changes.

## Password rules

These are this app's choices. They are checked only when an account is created or the password is
changed, never at sign-in, so an account made under older rules can always sign in. The app uses the
[`password_rules`](https://pub.dev/packages/password_rules) package's `PasswordRules.nist()` preset,
plus a breach check:

- 15–64 characters, counted as the characters a person sees (grapheme clusters). Spaces and any
  Unicode are allowed, and no particular kinds of characters are required.
- Not one of the package's 1,000 most common passwords, ignoring case.
- Not in Have I Been Pwned's list of breached passwords. Only the first five characters of the
  password's SHA-1 are sent. If that service cannot be reached, the account is not created or the
  password is not changed.
- No scheduled password changes.

The password and confirmation fields each have their own show/hide button. The app can also generate
a passphrase of six random words from a 2,048-word list, checked against the same rules, and fill
both fields with it. Password-manager autofill works.

## Other sign-in methods

Only the email and password sign in and derive the keys. PINs, SMS or email codes and biometrics are
not used for either. An authenticator-app code may be added later as a second factor.

## Creating an account

1. The app checks the password policy, derives the keys from the password (see [Keys](#keys)),
   creates a random data key, wraps it with the password-derived key, and sends
   `{email, authKey, wrappedDataKey, kdf}` to `POST /v1/accounts`.
2. The Worker stores the account as **unconfirmed** and emails an **8 digit code** (valid for 30
   minutes). The answer is always `202`, whether or not the email already has an account, so it
   cannot be used to find out who is registered.
3. The app asks for the code and sends `{email, authKey, code}` to `POST /v1/accounts/confirm`.
   After pasting the code, tap **Confirm email**; a password-manager save prompt does not confirm
   the account. Only then can the account be used. The policy is enforced by the app because the
   password itself never leaves the device; the Worker only receives derived keys.

The code is typed into the app that started the signup, rather than clicked as a link, so confirming
needs both the emailed code and that signup's credentials. A link would confirm whatever credentials
were last submitted for the email, including someone else's. A repeated signup replaces the pending
credentials. Five wrong codes cancel the code. A repeated signup within 10 minutes reuses the code
already sent instead of sending another email. A signup nobody confirms is forgotten after 7 days.

To change a password, a signed-in device checks the new password policy, downloads the wrapped data
key, unwraps it with the current password, wraps the same key with the new password, and sends the
new authentication key and wrapped key to `PUT /v1/account`. No records are re-encrypted. The device
replaces its saved sign-in only after the Worker accepts the change.

To delete an account, choose *Delete account* in Settings and confirm. This permanently deletes the
server account, its encrypted records, inbox, and outstanding pairing invites. Local lessons and
progress on that device are not deleted.

### Other devices after a deletion, a password change or a recovery

A device that was signed in to the account finds out at its next sync, or when *Check sign-in* is
used: the server answers `401`. It gives the same answer for an account that was deleted and for a
password that was changed (or reset with a recovery code) on another device, because it never says
whether an email has an account, so the app cannot tell which happened. It says that the server no
longer accepts this sign-in and that the lessons are still on the device. *Check sign-in* in
Settings asks on demand. The app never signs a device out by itself: the person chooses to sign out
and sign in again with the new password, or to create a new account.

The sync engine handles a rejected sign-in the same way: it stops syncing, keeps the local data, and
says so.

It also notices an account that was **re-created**. Signing in is deterministic (the keys come from
the email and password), so if an account is deleted and a new one is created with the same email
and password, a device that was signed in to the old one would be accepted by the new one. The new
account has a different data key and its own change numbers.

The engine therefore compares an identity of the account every time it connects, and when it
differs, it stops and reports it instead of carrying on with the old data key and pull cursor. That
identity is `createdAt` from `GET /account`: the time the signup started, fixed once the email is
confirmed, kept through password changes, and different for a re-created account.
`SyncClient.getAccount` returns it, as `null` from an older Worker that does not send it.
