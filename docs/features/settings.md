# Settings and layout

What Settings holds, and how the app fits wide and narrow screens.

## Settings

- Open **Settings** (gear icon) on the lessons screen.
- **Theme** switches between light and dark. **Autoplay audio** turns the automatic playback of a card's word and sentence audio on or off.
- **Max reviews per 24 hours** and **Max new cards per 24 hours** set the limits described under [Limits and cramming](review.md#limits-and-cramming). Each has a *No limit* switch, which disables its field; 0 is a limit like any other (a new-card limit of 0 starts no new cards). Once lessons of two or more languages are saved, they are the limits of the language shown, named above them (*Limits for Korean*); pick another language in the app bar to set its own.
- **DeepSeek API key** enables the AI features. Get one at <https://platform.deepseek.com/>, which *AI features* in Settings and the AI settings a chat opens link to. It is stored in the device's secure storage and can be removed beside the key field in Settings.
- **Custom AI instructions** (below the API key) are added to the system prompt of every AI chat,
  for example "explain for an ESL learner".
  - **For one language.** Below them, each language has **AI instructions** of its own (*Korean AI
    instructions*), added after them only to that language's chats, for advice that fits one
    language: "give Hanja readings and Korean words that sound alike" for Korean.
    - In Settings the field is with the other AI settings, where AI features are turned off, and the
      language's settings at the top (its 24-hour limits) end with a note that it is there. It is
      the field of the language picked in the language switch, or of the only language when there is
      no switch, and there is none before there are lessons; the AI settings a chat opens show the
      chat's language.
    - Mandarin's regions (Mainland, Taiwan, …) share one text, *Mandarin Chinese AI instructions*;
      Cantonese has its own, and so does each region the switch keeps apart (`en-gb`, `en-us`; see
      #12) (#308).
  - **Kept and synced.** Both sync with your other devices (encrypted like the rest) and are kept in
    backups, unlike the API key. Leave a field empty for none.
  - Instructions saved before there were per-language ones stay the general ones: move the part that
    fits one language to its field.
- **AI features** can be switched off. This hides the Recent Discussions tab, *Ask AI* in the study screen's More menu and in the word editor's ⋮ menu, *Ask AI about lesson* in the lesson reader, the AI hint and merge buttons, and the DeepSeek key field. Saved discussions and the key are kept, and come back when the switch is turned on again. The switch syncs with your other devices.
- **Sync** (not in the released apps) lets you create an account with an email-confirmation code,
  sign in with an email and password, or use a one-time encrypted pairing link copied from another
  device.
  - New and changed passwords must meet the policy in
    [Password rules](../sync/accounts.md#password-rules); existing passwords remain valid for
    sign-in.
  - Signed-in users can change their password without re-encrypting the wrapped data key, display a
    QR code or copy a short-lived pairing link for another device, check that the server still
    accepts their sign-in, delete their account from the server, or sign out after confirmation.
  - **Pairing links.** Pairing links grant account access, expire after 10 minutes, and should only
    be shared with a device you control; a device asks to confirm the account and server before it
    signs in from one.
  - A device whose account was deleted or whose password was changed elsewhere keeps its lessons and
    progress, is not signed out by itself, and is told so by *Check sign-in*. The sign-in is stored
    on the device and is not part of a backup.
  - The section only appears in a build made with a sync server address (see
    [Server address](../sync/server.md#server-address)). [Using sync](../sync-guide.md) says how it
    works.
- **About** shows the installed version, and has the switch for the check for new versions, a link to the [privacy policy](../privacy-policy.md) and the credits of the dictionaries.
- **Back up** and **Restore**: see [Backup, restore and export](backup.md).

## Desktop and mobile layout

- **Desktop**: Navigation Rail sidebar, wide-screen flashcard canvas, complete hotkey bar, undo & navigation controls. The window can't be made smaller than 360 × 480 pixels, the size of a small phone, so every screen keeps a layout it was designed for.
- **Mobile**: Responsive bottom navigation (swipe left or right to change tab), touch-friendly card taps, swipeable sheet editors.
