# Sync

> Sync isn't in the released app: it needs a build you make yourself
> ([Using sync](sync-guide.md#before-you-start)).

How to use sync, how it works, and how to run its server. The design also covers how a separately
developed dictionary app sends content to LinguaSRS.

Every account lives on one hosted Cloudflare Worker backed by D1, and data is end-to-end encrypted:
the server only stores ciphertext. See issue #2. This also covers the content-import half of #45.

## Pages

- [Using sync](sync-guide.md): creating an account, adding a device, and what to do when something
  goes wrong.
- [Accounts and keys](sync/accounts.md): signing in, and how the password protects the data.
  - <a id="accounts"></a>[Accounts](sync/accounts.md#accounts), and pairing another device
  - <a id="keys"></a>[Keys](sync/accounts.md#keys)
  - <a id="recovery-code"></a>[Recovery code](sync/accounts.md#recovery-code)
  - <a id="where-credentials-are-kept"></a>[Where credentials are kept](sync/accounts.md#where-credentials-are-kept)
  - <a id="password-rules"></a>[Password rules](sync/accounts.md#password-rules)
  - <a id="other-sign-in-methods"></a>[Other sign-in methods](sync/accounts.md#other-sign-in-methods)
  - <a id="creating-an-account"></a>[Creating an account](sync/accounts.md#creating-an-account)
  - <a id="other-devices-after-a-deletion-a-password-change-or-a-recovery"></a>[Other devices after a deletion, a password change or a recovery](sync/accounts.md#other-devices-after-a-deletion-a-password-change-or-a-recovery)
- <a id="records"></a>[Records](sync/records.md): what the app stores on the server.
  - <a id="what-syncs"></a>[What syncs](sync/records.md#what-syncs)
  - <a id="kinds"></a>[Kinds](sync/records.md#kinds)
  - <a id="record-ids"></a>[Record ids](sync/records.md#record-ids)
  - <a id="encrypted-envelope"></a>[Encrypted envelope](sync/records.md#encrypted-envelope)
  - <a id="the-data-key-on-the-device"></a>[The data key on the device](sync/records.md#the-data-key-on-the-device)
  - <a id="large-records"></a>[Large records](sync/records.md#large-records)
  - <a id="packs"></a>[Packs](sync/records.md#packs)
  - <a id="deleting"></a>[Deleting](sync/records.md#deleting)
- [How a sync runs](sync/engine.md): what the app does on the device.
  - <a id="change-tracking"></a>[Change tracking](sync/engine.md#change-tracking)
  - <a id="sync-engine"></a>[Sync engine](sync/engine.md#sync-engine)
  - <a id="applying-pulled-records"></a>[Applying pulled records](sync/engine.md#applying-pulled-records)
  - <a id="when-the-app-syncs"></a>[When the app syncs](sync/engine.md#when-the-app-syncs)
  - <a id="joining-an-account-with-data"></a>[Joining an account with data](sync/engine.md#joining-an-account-with-data)
  - <a id="write-budget"></a>[Write budget](sync/engine.md#write-budget)
- <a id="worker-api"></a>[Worker API](sync/worker-api.md): the server's routes and database.
  - <a id="conflicts"></a>[Conflicts](sync/worker-api.md#conflicts)
  - <a id="dictionary-inbox"></a>[Dictionary inbox](sync/worker-api.md#dictionary-inbox)
  - <a id="d1-schema"></a>[D1 schema](sync/worker-api.md#d1-schema)
- [The sync server](sync/server.md): building the app for a server, and setting one up.
  - <a id="server-address"></a>[Server address](sync/server.md#server-address)
  - <a id="running-your-own"></a>[Running your own](sync/server.md#running-your-own)
  - <a id="staying-inside-the-free-plans"></a>[Staying inside the free plans](sync/server.md#staying-inside-the-free-plans)
- [Sync server administration](admin.md): looking after a server, its accounts and its database.

## Implemented so far

- The Worker (`worker/`), account creation and email confirmation, sign-in, password changes,
  one-time device pairing, account deletion and password-derived account keys.
- Recovery codes: creating one and recovering an account with it (#127).
- Building, encrypting, pulling, pushing and applying records (`SyncEngine`, `SyncApplier`).
- The app syncs on its own while signed in. A device that already has data merges it with the
  account's on its first sync.

## Not covered yet

- Resetting a forgotten password (confirmed by email, which starts a fresh account because the data
  cannot be decrypted without the old password), and an authenticator-app second factor.
- Limiting failed sign-ins per address in the Worker itself. A Cloudflare rate limiting rule does it
  instead, set up by each operator (see
  [Staying inside the free plans](sync/server.md#staying-inside-the-free-plans)).
