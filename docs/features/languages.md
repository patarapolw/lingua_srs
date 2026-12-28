# Languages

How lessons say which language they teach, and what the app does for each one.

## Languages of a lesson

A lesson names the language it teaches with `target:`, and optionally the language of its meanings
with `meaning:`. Any pair of languages works (see
[Vocabulary YAML](../lesson-format/vocabulary.md)).

- **Officially supported:** Korean, Japanese, and Mandarin of the Mainland (`zh-CN`) and of Taiwan
  (`zh-TW`).
- **Korean, Japanese and Mandarin** also have
  [AI follow-up questions](ai-chats.md#suggested-questions) of their own.
- **Any other language** can be read and studied, with general rules and AI questions.

### Readings and character forms

A word's reading and its other written forms are shown under it, on the back of its cards and in the
lesson's word list. Each form that differs from the word has a tag, such as *Traditional: 學生* or
*Hanja: 學生*. Pinyin with tone numbers is shown with tone marks: `xue2sheng5` as *xuésheng*, unless
you [choose numbers](#tones-in-pinyin-and-jyutping).

These are the fields the vocabulary editor has for them. The ones still empty, other than the
reading, are under *Other forms*.

| Language | Reading | Other forms |
| --- | --- | --- |
| Mandarin | Pinyin | Simplified, Traditional, Jyutping, Zhuyin |
| Cantonese | Jyutping | Simplified, Traditional, Pinyin |
| Japanese | Reading | Kanji |
| Korean | none | Hanja |
| Other languages | Reading | none |

Every language also has *Also written*, for other spellings. How to write these in a lesson file is
in [Readings and character forms](../lesson-format/readings.md).

### Zooming in on characters

Tap a word or one of its tags to see its Chinese characters large. Pinch or scroll to zoom further.

<p>
  <img src="../images/phone-kanji-zoom.png" alt="The Japanese word すし zoomed in on a phone, with its two kanji forms, 寿司 and 鮨, drawn large" width="31%">
</p>

- **Korean** words show their Hanja.
- **Japanese** words show only their kanji, each apart: 落ち着く as 落 and 着.
- **No zoom:** words without Chinese characters, and the front of a card, where the zoom would show
  the other forms.

### Kanji cards

The `kanji` section of a Japanese lesson studies kanji on their own. The card goes from the kanji to
its meaning. Its back lists the kanji's on'yomi and kun'yomi, and your words written with it (see
[Kanji](../lesson-format/readings.md#kanji)).

<p>
  <img src="../images/phone-kanji-card.png" alt="The back of the card of the kanji 食 on a phone, with its on’yomi, kun’yomi and meaning, and a word written with it" width="31%">
</p>

### One language at a time

With lessons in two or more languages, a menu at the top of every tab picks the language shown.
Lessons, words, sentences, chats, reviews and Study activity are then all of that language.

- **Importing** a lesson in another language switches to that language.
- **Folders:** deleting, resetting, moving or exporting a folder leaves its lessons in other
  languages alone.
- **Study** on a lesson, and links to a lesson, work whatever language is shown.
- **The choice** is kept on the device, and not synced.

### Regions

The regions and scripts of a language usually count as one language: `de-AT` is German, like `de`.
These are kept apart:

- **Mandarin**, by region: Mainland, Taiwan, Singapore and so on. Without a region, `zh-Hant` is
  Taiwan's, and `zh`, `zh-Hans` and `cmn` are the Mainland's.
- **Cantonese** is a language of its own: `yue`, and also `zh-HK` and `zh-MO`.
- **English, Spanish, Portuguese, French and Arabic**, by region, such as `en-GB` and `en-US`.

### Sentences

The regions of a language share one Sentence Pool: Mainland and Taiwan lessons have the same
sentences, while their lessons and words stay apart.

- **Which language a sentence is in** goes by the lessons that use it, or else by the lesson it came
  with. One added by hand is in the language shown at the time.
- **The same sentence in two languages** is two sentences, each with its own notes and recording.
  你好嗎？ (*How are you?*) keeps its Pinyin in Mandarin and its Jyutping in Cantonese.

### Study activity and limits

Everything in Study activity is of the language shown, such as the calendar, the streak and the
forecasts. There are no totals across languages.

Each language has its own 24-hour limits for reviews and new cards, so studying one doesn't use up
another's. To change them, pick the language at the top of Settings. **Save** saves the changes made
for every language.

A language whose limits were never set starts with the ones set while you studied only one language,
or with the defaults.

## Tones in Pinyin and Jyutping

You can choose how tones are shown in a word's reading, on the back of a card, in a lesson's word
list and in the character zoom:

- **Tones:** Pinyin has tone marks (*xuésheng*) or tone numbers (*xue2sheng5*). Jyutping has no tone
  marks, so its numbers are plain (*hok6 saang1*) or raised (*hok⁶ saang¹*).
- **Colors:** each syllable in the color of its tone. They are off until you turn them on.

| Tone | Pinyin | Jyutping |
| --- | --- | --- |
| 1 | Red | Red |
| 2 | Green | Green |
| 3 | Blue | Blue |
| 4 | Purple | Purple |
| 5 | Gray (neutral tone) | Gold |
| 6 | | Teal |

Tones 1 to 4 have the colors of the Pleco dictionary, in shades that read well on the app's light
and dark cards. There is no standard set. The other well-known one is from Nathan Dummitt's book
*Chinese Through Tone and Color*, so the same color can mean another tone in another app or book:

| Tone | Pleco, and this app | Dummitt |
| --- | --- | --- |
| 1 | Red | Red |
| 2 | Green | Orange |
| 3 | Blue | Green |
| 4 | Purple | Blue |

Gray for the neutral tone, and gold and teal for Jyutping's tones 5 and 6, are this app's own
choice.

Sources: Pleco's colors [as its developer gives
them](https://www.plecoforums.com/threads/color-schemes-ui-tones.2101), and both sets [compared by
Gábor Ugray](https://aka-gabor.xyz/texts/color-temperature-of-mandarin-tones/). Pleco's can be
changed in [its settings](https://android.pleco.com/manual/310/settings.html), so yours may differ.

*Tones* and *Colors* are under *Pinyin* or *Jyutping* in the ⋮ menu of a review, once the answer is
shown. Each language in the language switch keeps its own choice, so Taiwan and Mainland Mandarin
can differ. Backups include them.

Only the word's own reading changes, not the readings listed among its other forms. Your lessons
keep readings as you wrote them, and you type answers the same way. A reading without tones
(*xuesheng*) is shown as it is.

## Pronunciation cues for Korean

Under the Korean text on the back of a card, the app can show how it sounds:

- **RR**, the Revised Romanization.
- **IPA**, in brackets, with a dot between syllables.

Turn them on under *Pronunciation cue* in the ⋮ menu of a review, once the answer is shown. The
**Vocabulary** and the **Sentence** each have their own switches. The app remembers them, and
backups include them.

They follow the sound, not the spelling, so sound changes between syllables are included.
