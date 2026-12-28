# Audio and text-to-speech

Recordings linked in lessons, and spoken text for the rest.

In a review, the word and then its sentence are played when the answer is shown, if **Autoplay
audio** is on in Settings. They stop when you go on to another card or leave the review.

## Recordings

A lesson can link a recording for a word or a sentence. The first time, it is played from the web
and saved on the device. After that it plays from the device, offline too. In a review, the
recordings of the next cards are downloaded ahead.

Recordings are always fetched over HTTPS, also when the link says `http://` or its server redirects
there. One on a server without HTTPS, such as one on your own network, doesn't play. If a recording can't be loaded, a message says
so when you tap its button. Autoplay stays silent.

## Text-to-speech

Words and sentences without a recording are spoken by a voice, called text-to-speech or TTS.

- **Android** uses the voices of the phone. Install one for your language in Android's
  text-to-speech settings to use it offline. Without one, the app tries an online voice, such as
  Google's.
- **Samsung phones:** only Samsung's apps can use Samsung's own voices, so the app uses
  Google's.
- **Windows** uses an online voice, and saves what it has played.
- **The [web demo](../web-demo.md)** uses the browser's voices.

If the phone has several voices for a language, the app picks a different one at random each time.

### What is spoken

- **Text in round brackets** is skipped, as in `먹다 (to eat)`.
- **TTS text**, in a word's or sentence's editor, is spoken instead of what is written. Use it when
  the voice reads something wrong.

### Choosing another voice

A word or sentence is spoken in the lesson's language. To use another language or region for it,
start its TTS text with the code: `zh-TW:垃圾` is spoken with a Taiwanese voice.

On Android, you can pick it instead: open *Spoken in …*, under the TTS text. It lists the languages
and regions the phone has voices for. *Default* goes back to the lesson's language.

- **Chinese** follows the region: `zh-TW` is Taiwanese, `zh` is Mainland, and `zh-HK` and `yue` are
  Cantonese.
- **If the region has no voice**, another voice of the language is used. After you play the text in
  the editor on Android, a line says which voice spoke, in red if it is from another region.

## Audio in the editors

The editors of words and sentences have an *Audio URL*, for the link to a recording, and
*Text-to-speech* below it. Each has a button to play it before you save.

- **Use this recording:** untick it to hear the TTS voice instead. The link is kept.
- **Use recording**, on each example in a word's editor, does the same for that sentence.
