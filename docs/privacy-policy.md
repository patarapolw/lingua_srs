# LinguaSRS privacy policy

Effective date: 31 December 2026

This policy explains what LinguaSRS does with your data. It covers the app on Android and Windows, released on GitHub Releases, the [web demo](#web-demo) and the [documentation website](#documentation-website). Where the app behaves differently on other platforms, this policy says so, for builds made from the source code.

**The released apps and the web demo have no accounts and no sync between devices.** Sync exists only in builds someone makes from the source code with a sync server's address. What it does with data is in a section of its own, [Sync (not released)](#sync-not-released), and nothing there applies to the released apps.

In short: your lessons and progress stay on your device, and we receive no data from the released apps. Nothing leaves your device unless you use a feature that needs the internet, such as AI chats, online voices, dictionary downloads or lessons that load media from the web. The app also asks GitHub once a day whether a new version is out, which you can turn off. The app has no ads, no analytics and no crash reporting. The [web demo](#web-demo) has no ads either, but Cloudflare counts its visits.

## Who is responsible

LinguaSRS is run by patarapolw, who can be reached at [polv@polv.cc](mailto:polv@polv.cc).

Contact this address with questions about this policy or your data.

## Data that stays on your device

The app keeps these on your device only:

- **Lessons and study data**: lessons and their Markdown, words, sentences, notes, study progress and review history, merge history, the questions you typed in AI chats, how often you tapped each suggested question, which example sentences your review cards have shown, and your settings.
- **AI chats**: the conversations you have with the AI, saved so you can come back to them.
- **The JMdict, Korean Basic Dictionary and Wiktionary dictionaries**, if you download them. They hold nothing about you.
- **Audio and image caches**: copies of audio and images downloaded for your lessons, so they play and show offline.
- **Your DeepSeek API key**, if you enter one: kept in the device's secure storage (the system keychain or its equivalent). The web demo has no keychain: see [Web demo](#web-demo).

They stay until you delete them in the app, clear the app's data, or uninstall it. On Windows and Linux, uninstalling or deleting the app may leave its data folder behind; delete that folder to remove everything.

### Backups you make

*Settings → Backup and restore* saves a backup file wherever you choose. If you choose a folder for automatic backups (Android, Windows and Linux), the app also saves one there by itself, at most once a day, and keeps the newest 5. If that folder is one another app or service uploads, such as a cloud drive, the backups go there too.

A backup contains your lessons, progress, AI chats and settings. It does not contain the DeepSeek API key, the downloaded dictionaries or the caches. The file is not encrypted, so keep it somewhere safe.

### Android device backup

If backup is turned on in your Android settings, Android copies your lessons, progress, AI chats and settings to your Google account backup, and to a new phone when you transfer your data to it. That backup is handled by Google under your Google account, not by us. Your DeepSeek key is never included: it stays on the device. The audio and image caches and the downloaded dictionaries are not included either.

To move to a new phone without Android's backup, or if it did not bring your lessons (Google limits each app's backup to 25 MB, so a large collection may be left out), save a backup file on the old phone and restore it on the new one. However your data arrives, enter the DeepSeek key again on the new phone.

## What we collect

**From the released apps: nothing.** They have no account to create, and they send us nothing about you or your lessons.

- **Dictionary downloads** come from the web demo's site, which we run on Cloudflare. We don't log these requests ([Dictionaries](#dictionaries-optional)).
- **The web demo**: we see its [visit statistics](#web-demo), as totals that name nobody.
- **If you write to us**, by email or on GitHub, we receive what you send.

## Third parties

Some features send data directly from your device to another company. Each one has its own privacy policy.

On Windows, the system may also download a security certificate it lacks from Microsoft when the app connects to a website. Windows does this for any app, and it says nothing about you or your lessons.

### DeepSeek (AI features, optional)

The AI features only work after you enter your own DeepSeek API key, and they can be switched off in Settings. When you use them, your device sends the request straight to DeepSeek with your key. We never see it. Most requests say which language you study and which language the meanings are in. Depending on the feature, a request also contains:

- **AI chat about a word**: the word, its reading, meaning and other forms (such as Hanja or kanji), the example sentence on the card, up to 20 of the word's saved example sentences, any senses you split off it, your questions, the earlier messages in that chat, and your custom AI instructions (the general ones and those of the word's language).
- **AI chat about a lesson**: the lesson's title, text and vocabulary, your questions, the earlier messages, and your custom AI instructions (the general ones and those of the lesson's language).
- **Suggested next questions**, after each answer in a chat: what the chat is about, the example sentence, your last question and its answer, the questions already asked, and the other questions offered, which can include ones you typed in earlier chats.
- **Splitting a sense off a word**, and the changes suggested afterwards: the words with their readings, meanings, other forms, parts of speech, text-to-speech text and hints, any senses you split off before, and up to 20 of their example sentences.
- **Hints that tell similar words apart**: the word with its meaning and notes, and the words it could be confused with (for some hints, every word of the same part of speech, up to 1,200) with their meanings, and for some their parts of speech and notes.
- **Merge suggestions**: words written alike, with their meanings, parts of speech and the start of their notes. *Suggest with AI* in *Find duplicates* sends every such word of the language shown.
- **Making a word list**, with *Generate vocabulary list with AI* or *Move with AI* in Add Lessons: the text of the lesson, or its *Vocabulary* section.

You use DeepSeek with your own account and key, so what it does with this data is between you and DeepSeek, under its [Open Platform terms](https://cdn.deepseek.com/policies/en-US/deepseek-open-platform-terms-of-service.html) and its [privacy policy](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html). Its privacy policy says that it collects, processes and stores personal data in the People's Republic of China.

### GitHub (update check, Android and Windows)

Once a day, the Android and Windows apps ask GitHub for the latest release of LinguaSRS, to tell you in Settings when a newer version is available. The request carries nothing about you or your lessons: GitHub receives only your IP address and the usual request details, such as the app's user agent. Turn it off with *Check for new versions* under *About* in Settings. [GitHub privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement)

### Dictionaries (optional)

When you open the JMdict page (*Import from* in Add Lessons, for Japanese), the Korean Basic Dictionary page (for Korean) or the Wiktionary page (for Mandarin, Cantonese, Spanish, French, German, Italian, Portuguese, Russian and Vietnamese) without having that dictionary, or update it there, or when you accept its download while adding a lesson that lists words without a meaning, the app downloads it from the web demo's site, `lingua-srs.polv.cc`, which runs on Cloudflare. The request carries nothing about you, your lessons, the words looked up or the tags you pick: Cloudflare receives only your IP address and the usual request details. The dictionary is then kept on your device and used there.

### Text-to-speech

- **Android**: words and sentences are spoken by a text-to-speech engine on your phone, often Google's. Samsung phones use Google's engine too, as Samsung's is only open to Samsung's own apps.
  - **Offline voices** speak on the device.
  - **Online voices** send the text being spoken (the word or sentence, with brackets and formatting removed) to the engine's provider, such as Google. During a review, this can happen for each card that is read aloud.
  - **Which one is used**: an installed offline voice comes before an online one. For a lesson or text with a region, such as Mandarin of Taiwan, a voice of that region comes first, even an online one when only another region's voice is installed.
  - **To keep the text on the device**, install the offline voice of the language and region in Android's text-to-speech settings.
  - What the engine does with the text is under its provider's policy. [Google privacy policy](https://policies.google.com/privacy)
- **Windows, Linux and other platforms**, except the web demo: the app gets speech from Google Translate's online text-to-speech service. It sends the text being spoken (the word or sentence, with brackets and formatting removed) and its language. During a review it also fetches the speech for the next few cards in advance. The audio is then cached on your device. [Google privacy policy](https://policies.google.com/privacy)
- **Web demo**: your browser's voices; see [Web demo](#web-demo).

### Media in lessons

Lessons can contain links to audio, images and YouTube videos. When the app plays or shows them, your device downloads them from the website they are on, which receives your IP address and the request, as with any web page. For YouTube videos, the app uses the privacy-enhanced player (youtube-nocookie.com), loads thumbnails from YouTube, and asks YouTube for the video title. Links you tap in a lesson open in your browser. [YouTube is covered by Google's privacy policy](https://policies.google.com/privacy)

Which websites are contacted depends on the lessons you import or write.

## Web demo

The web demo at <https://lingua-srs.polv.cc/> is the app in a browser. It has no account and no server of its own, and sends your lessons and progress nowhere, except what you send to DeepSeek when you use AI features.

- **Your data stays in the browser.** Lessons, progress and settings are kept in the browser's storage for the demo's site, on your device. Clearing the site's data in the browser deletes them. *Back up* saves a file where the browser saves downloads.
- **Hosting.** Cloudflare serves the demo's files. Like any web host, Cloudflare receives your IP address and request details when your browser loads them. Request logs are not turned on for the demo. [Cloudflare privacy policy](https://www.cloudflare.com/privacypolicy/)
- **Visit statistics.** The demo uses [Cloudflare Web Analytics](https://www.cloudflare.com/web-analytics/), to see how many people visit it and how fast it loads. Cloudflare adds a small script to the page, loaded from static.cloudflareinsights.com.
  - **What it reports:** the address of the page, the site you came from, your country, browser, operating system and type of device, how fast the page loads and responds, and how much memory it uses. The page's address never holds text from your lessons.
  - **What it doesn't:** your lessons, words, progress, AI chats or DeepSeek key. Cloudflare says that the script stores nothing in your browser and reads nothing stored there, cookies included, that it does not fingerprint visitors, and that your IP address is discarded and not stored with the statistics ([what the script collects](https://developers.cloudflare.com/speed/observatory/rum-beacon/)).
  - **Who is left out:** visitors in the European Economic Area, the United Kingdom and Switzerland, going by the location Cloudflare estimates from the IP address.
  - **To opt out** elsewhere, block static.cloudflareinsights.com, for example with a content blocker. The demo works the same without it.
- **AI features** work as in the app, with your own DeepSeek API key: your browser sends each request straight to DeepSeek, with the content listed under [DeepSeek](#deepseek-ai-features-optional). We never see it. Backups leave the key out.
  - **Where the key is kept:** only in the open tab, until you close or reload it, unless you tick *Remember the key in this browser*. It is then kept in the browser's storage for the demo's site, encrypted, but together with the key that decrypts it, so anyone who can use that browser can use your key. A key saved before this choice was added stays saved until you remove it.
  - **To delete a remembered key**, untick the box and save, use *Remove API key* (the bin beside the key in *Settings → AI features*), or clear the site's data.
  - **DeepSeek's terms** say not to expose an API key in a browser. Whether to use yours in the web demo is your choice; the app keeps it in the device's secure storage.
- **Text-to-speech** uses your browser's voices (the Web Speech API), not Google Translate. Some browsers offer online voices that send the text to their provider, such as Google's voices in Chrome. That is handled by your browser.
- **Fonts.** To show code, and characters such as Korean, Chinese or Japanese, the demo downloads fonts from Google Fonts (fonts.googleapis.com and fonts.gstatic.com), which receives your IP address and the usual request details. For those characters, it asks only for the font files that have them, so the requests can hint at which languages and characters your lessons use. The text itself is not sent. [Google privacy policy](https://policies.google.com/privacy)
- **Media in lessons** is loaded as described under [Media in lessons](#media-in-lessons).

## Documentation website

The documentation website at <https://patarapolw.github.io/lingua_srs/>, which this policy is published on, is a set of plain pages. It has no account, forms, ads or analytics, sets no cookies and stores nothing in your browser. Its search runs in your browser: what you type is not sent anywhere.

GitHub hosts it with GitHub Pages. Like any web host, GitHub receives your IP address and the usual request details when your browser loads a page, and it logs visitors' IP addresses for security ([GitHub Pages data collection](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages#data-collection)). We don't get these logs. [GitHub privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement)

## No ads or tracking

The app contains no advertising, no analytics and no crash reporting. The web demo has no advertising or crash reporting either; its only analytics are the [visit statistics](#web-demo) above. The documentation website has none of these. None of them tracks you across apps or websites, or sells or shares your data for advertising.

## How long data is kept

- **On your device**: until you delete it, clear the app's data or uninstall the app.
- **The web demo's visit statistics**: kept by Cloudflare, which shows them for up to six months.
- **Copies kept by others**: the companies under [Third parties](#third-parties) keep their own logs under their policies.

## Delete your data

We hold no data from the released apps, so there is nothing for us to delete. On your device:

- Delete single AI chats in the app. Turning off AI features hides the chats but keeps them.
- Remove the DeepSeek key next to the key field in Settings.
- To remove everything, clear the app's data or uninstall the app (on Windows and Linux, also delete the app's data folder).
- Delete the backup files you saved: the app doesn't delete them, except its own older automatic ones.
- In the web demo, clear the site's data in your browser.

What DeepSeek received is kept or deleted under its own terms.

If you have a sync account, see [Delete your account and data](#delete-your-account-and-data).

## Security

- On the device, the DeepSeek key is kept in the system's secure storage. The web demo keeps it in the open tab, or in the browser if you choose: see [Web demo](#web-demo).
- Requests to DeepSeek, GitHub, Google and the dictionaries' site use HTTPS. So do requests for audio and images in lessons, also when the link in the lesson says `http://` or the website redirects there.
- Lessons, chats and backup files on your device are not encrypted by the app, so anyone who can open them can read them.

No system is perfectly secure.

## Children

LinguaSRS is not directed at children, and we do not knowingly collect data from children. If you believe a child has sent us personal data, contact us and we will delete it.

## Sync (not released)

This section applies only if you use a build of the app made with a sync server's address: *Settings* then has a **Sync** section, and you choose whether to create an account there. The released apps and the web demo have none of this.

It describes the sync server run by patarapolw. If your build uses someone else's server, that person is responsible for the data on it.

In short: the server stores your email address, and your lessons and progress in a form only your devices can decrypt.

### Sync account

When you create a sync account, the server stores:

- **Your email address.** It identifies your account and is used to send you a confirmation code. We do not use it for marketing or send you other email.
- **Values derived from your password, not the password itself.** Your password never leaves your device. The server stores a hash of a key derived from it, so nobody, the operator included, can read or reset your password.
- **Your encrypted data key**, locked with your password (and, if you made one, a second copy locked with your recovery code). Only your devices can unlock it.
- **The account's dates**: when it was created and confirmed, and when the current recovery code was made.

### Your synced data

While you are signed in, the app syncs your lessons, words, sentences, progress, study activity, AI chats, typed questions, which example sentences your review cards have shown, lesson order and some settings. Everything is encrypted on your device before it is sent (end-to-end encryption), with a key that never leaves your devices. The server stores it, but cannot read it.

What the server can see:

- how many items your account has, and how large each one is;
- the type of each item (for example "lesson" or "card"), but not what is in it;
- when each item was last changed, by your device's clock, and whether it was deleted;
- the order in which changes arrived.

From these, the server can tell roughly when and how much you use the app. It cannot see the words you study, your lessons, your answers or your chats. Item names are scrambled with your key, so they do not reveal content either.

When you delete something that has synced, the server keeps a small marker that it was deleted (its type, scrambled name and date), so your other devices delete it too. Its encrypted content is removed at once, except for items that were sent, or are deleted, in one large batch, such as a first sync or a large lesson: their encrypted content can stay on the server until you delete the account.

### Other sync data

- **Usage counters**: the server counts how many items each account writes per day, to keep the free service within its limits. A day's count is replaced when a later day's begins. It also counts confirmation emails sent per day across all accounts, with no personal data.
- **Confirmation codes**: stored as a hash and valid for 30 minutes. A code is deleted when it is used, after five wrong tries, or with an account that was never confirmed.
- **Pairing links**: when you pair another device, the server keeps the encrypted pairing data until it is used. After 10 minutes it no longer works, and it is deleted the next time anyone makes a pairing link.
- **Recovery code**: the server keeps a hash of a key derived from your recovery code and a copy of your data key locked by it. It never sees the code itself.
- **Unconfirmed signups**: if you start creating an account and never enter the confirmation code, the signup is deleted once it is 7 days old and someone next signs up.

### IP addresses and server logs

The sync server runs on Cloudflare. Like any web host, Cloudflare receives your IP address and basic request details whenever your device contacts the server, and uses them to deliver the service and protect it from abuse, for example by limiting how many requests one address can make. The sync server itself does not store IP addresses. Cloudflare may keep logs under its own practices and the operator's account settings.

### On your device

The sync sign-in and the sync encryption keys are kept in the device's secure storage. They are never in a backup file or in Android's backup, so sign in again on a new phone. **Sign out** in **Settings → Sync** removes them from the device.

### Companies involved

#### Cloudflare (sync hosting)

Hosts the sync server and its database. Receives your IP address and stores the sync data described above. The database service keeps a short history for restoring it after a mistake, so deleted data can stay in that history for a limited time before it expires. [Cloudflare privacy policy](https://www.cloudflare.com/privacypolicy/)

#### Resend (confirmation emails)

Sends the email with your confirmation code. Resend receives your email address and the email's content (the code). [Resend privacy policy](https://resend.com/legal/privacy-policy)

#### Have I Been Pwned (password check)

When you create a sync account or choose a new password, the app checks it against a list of passwords exposed in data breaches. Only the first 5 characters of a hash of the password are sent, which is not enough to identify the password. Your email is not sent. [Have I Been Pwned privacy policy](https://haveibeenpwned.com/Privacy)

### How long synced data is kept

- **Account and synced data**: until you delete the account, or the operator deletes it at your request. Accounts are not deleted for inactivity.
- **Signups, codes, pairing links and counters**: as said under [Other sync data](#other-sync-data).
- **Copies kept by others**: Cloudflare's database history and any database backup the operator makes expire or are deleted on their own schedule. Resend and Cloudflare keep their own logs under their policies.

### Delete your account and data

In the app:

1. Open **Settings → Sync**.
2. Choose **Delete account** and confirm.

This permanently deletes, from the server, your account, your email address, all your synced data, your recovery code and any pending pairing links. It cannot be undone. Your lessons and progress on each device are not touched; delete them there if you want ([Delete your data](#delete-your-data)).

If you started a signup but did not confirm it, choose **Delete unconfirmed account** on the confirmation screen, or leave it: it is deleted once it is 7 days old and someone next signs up.

If you no longer have the app or cannot sign in, email [polv@polv.cc](mailto:polv@polv.cc) from the email address of the account and ask for it to be deleted. The operator deletes the same data as **Delete account** does. The operator cannot read your synced data, so a deleted account's data cannot be recovered or sent to you.

### Security of synced data

- Synced data is end-to-end encrypted with AES-256-GCM. The keys are made on your devices, and the key that unlocks your data never leaves them unencrypted. The server stores only encrypted data.
- Your password is never sent. Your devices derive keys from it, and the server keeps only a hash of one of them.
- Connections to the sync server use HTTPS.
- If you forget your password and have no recovery code, nobody can decrypt your synced data, the operator included.

Keep your password and recovery code private, and only use pairing links with your own devices.

## Changes to this policy

If this policy changes, the new version is published at the same address, <https://patarapolw.github.io/lingua_srs/privacy-policy.html>, with a new effective date at the top. Earlier versions are in the [page's history](https://github.com/patarapolw/lingua_srs/commits/main/docs/privacy-policy.md).

## Contact

Email [polv@polv.cc](mailto:polv@polv.cc).
