# Audio and text-to-speech

Recordings linked in lessons, and spoken text for the rest.

## Recordings

- **Stream-on-First-Play**: Audio starts streaming immediately on the very first play with zero wait time.
- **Background Caching**: Simultaneously downloads and stores the `.mp3` bytes in the app's sandbox cache directory (`audio_cache/`).
- On Windows, the cache parent directory uses the app's company and product metadata (`%LOCALAPPDATA%\cc.polv\lingua.srs\audio_cache`).
- **Instant Offline Playback**: Subsequent plays of that vocabulary or sentence play directly from the local disk file with **zero network latency** and 100% offline availability.
- **Pre-buffering**: Automatically pre-buffers upcoming cards in the background so cards play instantaneously without delays.
- **Autoplay stops with the card**: In review, the autoplayed word and sentence (audio files and TTS alike, including the sentence still waiting to play) stop when you move to another card or leave the review. Rotating the device does not cut audio off.

## Text-to-speech

- **Android** uses a system TTS voice: an installed offline voice when there is one, otherwise a network voice of the engine (such as Google's), which needs a connection. Install the desired language voice in Android text-to-speech settings; generated TTS is not prefetched. Samsung's TTS engine, and the language packs installed for it, are only open to Samsung apps, so on a Samsung phone the app uses Google's engine and its voices.
- **Windows and other platforms** use online streamed TTS with local caching. Windows does not fall back to SAPI.
- **The [web demo](../web-demo.md)** uses the browser's voices (Web Speech), picked like Android's: a voice of the requested region first, then the language's others. The *Spoken in* sheet lists the browser's languages.
- **Brackets are not spoken**: text in round brackets, such as `먹다 (to eat)`, is skipped, or the voice would stumble over the note. Cloze blanks and Markdown marks are skipped too. The pronunciation line still shows bracketed text.
- **Voices vary**: when an Android language has several installed offline voices, each utterance picks one at random.
- **Alternate TTS text** (`tts`) is used for review autoplay and replay as well as for the audio buttons.
- **Another voice per word**: a locale prefix on the TTS text (`zh-TW:垃圾`) speaks it with that locale's voice instead of the lesson's language (see [lesson-format.md](../lesson-format.md)). Chinese keeps its region: `zh-TW` (or `zh-Hant`) gets a Taiwanese voice, plain `zh` a mainland one, and `zh-HK`, `zh-MO`, `zh-yue` and `yue` a Cantonese one (`yue-HK` or `zh-HK` on the phone), never a Mandarin one. On Android, voices of the requested region are tried first (offline before network), then the language's other voices; engines that report three-letter codes (`cmn-TW`, `zho-TWN`) are matched too. Only the voices of the phone's current TTS engine are used.
- **Language of the TTS text (Android)**: under the TTS text in the editors, *Spoken in Japanese (default)*, the lesson's language (or *Chinese (Taiwan)*, from the prefix) opens a sheet of the languages and regions the phone can speak (with an installed offline voice or a network voice), by name with their code, searchable by either. The text's language and the default one come first. Picking one sets or replaces the prefix; *Default* removes it. Picking also writes the engine and that language's voices (offline or network, installed or not) to the log (`flutter logs` or `adb logcat`). The voice list is read once and kept until the app is resumed, so the sheet opens at once.
- **Which voice spoke (Android)**: after a preview, a line under the TTS text names the voice that spoke (`Spoken by zh-TW (…)`), in red when it is not of the requested locale (`No zh-TW voice found; spoken by zh-CN (…)`).

## Audio in the editors

- **Recording or TTS**: every word and sentence with an audio URL has a *Use this recording* checkbox in its editor. Unticking it speaks with TTS instead, and keeps the URL.
- **Preview in the editors**: the vocabulary editor, the *Add Example* dialog and the Sentence Pool editor all have a button on the Audio URL (plays the URL as typed) and one in the header of the collapsible *Text-to-speech* section (speaks the TTS text, or the word or sentence while that is blank), so TTS can be previewed without opening the section. The Sentence Pool list itself has no audio buttons.
- **Order**: in every editor the Audio URL comes first, with its *Use this recording* checkbox directly under it, followed by the collapsible *Text-to-speech* section that is used when there is no recording or it is switched off.
- **Per example**: in the vocabulary editor each example that has a recording has a small *Use recording* chip (ticked plays the recording, unticked speaks with TTS). Choices on existing examples are applied when the word is saved.
