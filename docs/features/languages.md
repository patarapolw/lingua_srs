# Languages

How lessons say which language they teach, and what the app does for each one.

## Languages of a lesson

A lesson names the language it teaches with `target:`, and optionally the language of its meanings
with `meaning:`. Any pair of languages works (see
[Vocabulary YAML](../lesson-format/vocabulary.md)).

- **Officially supported:** Korean, Japanese, and Mandarin of the Mainland (`zh-CN`) and of Taiwan
  (`zh-TW`).
- **Korean, Japanese, Mandarin and French** have
  [AI follow-up questions](ai-chats.md#suggested-questions) of their own.
- **Any other language** can be read and studied, with general rules and AI questions. If you learn
  one, [your feedback is welcome](../your-language.md).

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

### Gender of nouns

The back of a card and a lesson's word list show a noun's gender after the word: *m*, *f* or *n*, such
as *maison f*. *pl* is for a noun that is only used in the plural, and *m or f* for one that can be
either.

The gender comes from the word's notes. Words from
[Wiktionary](dictionaries.md#wiktionary-for-other-languages) have it there, in the [dictionary's
block](dictionaries.md#the-dictionarys-block-in-notes), in French, Spanish, Italian, Portuguese,
German and Russian. For a word you add yourself, write a line in its notes with the word and its
gender:

```text
maison f
```

A word whose notes don't say its gender shows none.

### How a word sounds

The back of a card can show how a word sounds, in the International Phonetic Alphabet (IPA), such as
/mɛ.zɔ̃/ for *maison*. It helps most where the spelling hides the sound: *temps* is /tɑ̃/, and
*femme* is /fam/.

It is off at first. To show it, turn on **IPA** under *Pronunciation cue* in the ⋮ menu of a review,
once the answer is shown. The menu has it for the words whose notes say how they sound. Each
language in the language switch keeps its own choice, and backups include them. While it is off, a
review also leaves it out of the [dictionary's block](dictionaries.md#the-dictionarys-block-in-notes)
in the word's notes. A line outside the block, such as one you wrote, is always shown there.

Like the gender, it comes from the word's notes:

- **Words from [Wiktionary](dictionaries.md#wiktionary-for-other-languages)** have it in French,
  German, Italian and Russian, when Wiktionary gives it. It is the standard sound: that of France
  for French, not of Quebec.
- **Spanish, Portuguese and Vietnamese** don't have it from Wiktionary, since their words sound
  different by region.
- **Words made before this was added** don't have it.
- **For any word**, write such a line in its notes:

```text
IPA: /mɛ.zɔ̃/
```

Korean has [its own line](#pronunciation-cues-for-korean), worked out from the spelling.

### Forms of French words

A French word is also found where a sentence has it in another form:

| Forms | Examples |
| --- | --- |
| Present tense, regular or irregular | *parler* in *nous parlons*, *manger* in *nous mangeons*, *acheter* in *j'achète*, *être* in *je suis* |
| Other simple tenses | *parler* in *je parlais*, *je parlerai* and *je parlerais*, *faire* in *que je fasse*, *être* in *il fut* |
| Participles | *parler* in *il a parlé* and *en parlant* |
| Plural and feminine | *cheval* in *deux chevaux*, *beau* in *une belle maison* |

- **On a card**, the form is marked in the word's own examples, and blanked where the word is asked
  for.
- **In sentences you have seen**, a new word is [found by its forms](review.md#seen-sentences). Here
  the app is stricter, since many forms are also other words: *suis* counts for *être*, not for
  *suivre*, and *porter* is found in *elle porte*, not in *la porte*.
- **In search**, any form finds the word in Vocab Pool, and in the examples you can link to a word in
  its editor: *vais* finds *aller*, and *suis* finds both *être* and *suivre*.
- **Find duplicates** pairs a word with its forms as [similar words](merging.md#labels-on-a-pair).

A verb in two parts depends on how you list it:

- **With its pronoun**, such as *se lever* or *s'appeler*, both parts are hidden, with what is between
  them: *me lève* in *je me lève*, and *me suis pas levé* in *je ne me suis pas levé*. In sentences
  you have seen, the pronoun has to be the subject's own: *il m'appelle* is *appeler*, not
  *s'appeler*.
- **With *avoir* or *être***, only the participle is: *mangé* in *j'ai mangé*, so what is left shows
  the tense.

The imperfect subjunctive (*qu'il parlât*), which is rare outside literature, is not found. Mark it
with `**`.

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

The `character` section of a Japanese lesson, shown as *Kanji*, studies kanji on their own. The card goes from the kanji to
its meaning. Its back lists the kanji's on'yomi and kun'yomi, and your words written with it (see
[Kanji](../lesson-format/readings.md#kanji)).

<p>
  <img src="../images/phone-kanji-card.png" alt="The back of the card of the kanji 食 on a phone, with its on’yomi, kun’yomi and meaning, and a word written with it" width="31%">
</p>

### Cards of a word's characters

To study one of the characters of a word, open the word's editor and choose **Add kanji card…** in
its ⋮ menu. It is **Add Hanzi card…** in a Mandarin lesson, **Add character card…** in a Cantonese
one and **Add Hanja card…** in a Korean one. Pick a character, fill in what is missing and save. It works offline and without AI.

The new card is filled in with what your words say of the character:

| Lesson | Filled in | Example |
| --- | --- | --- |
| Japanese | The kun'yomi, from a verb or い-adjective of one kanji | た.べる for 食, from 食べる |
| Chinese | The Pinyin or Jyutping, and the Simplified or Traditional form | *xué* and 學 for 学, from 学校 |
| Korean | The Hangul | 학 for 學, from 학생 |

- **Other readings** of the character in your lessons of the same language are added after this
  word's: 行 from 银行 gets *háng / xíng* if you also have 行人. On a [reading
  card](../lesson-format/reading-cards.md), any one of them is right. Delete those you don't want.
- **What no word says** is left empty. The 生 in *xuésheng* has a neutral tone, so its reading comes
  from another word, such as 生活. An on'yomi is always left empty, as しょくどう doesn't show where
  the reading of 食 ends. So is the kun'yomi from verbs like 訳す and 感じる, which often have an
  on'yomi.
- **Check a Hanja's Hangul:** it is as your words have it, so 女 from 여자 is 여, not 녀. The ㅅ that
  joins two words is left out: 水 from 호숫가 is 수.
- **Check a Jyutping's tone:** many Cantonese words change it, as 話 (*waa6*) is *waa2* in 電話.
- **The meaning** is yours to write. For Chinese, it is filled in from
  [Wiktionary](dictionaries.md#wiktionary-for-mandarin) if you have downloaded it, with the source in
  the card's notes. It is the meaning for this word's reading, also when others are filled in.
- **With AI features on**, [*Ask AI*](ai-chats.md#if-the-word-needs-a-fix) on the saved card can
  suggest what is still empty, such as a kanji's on'yomi, for you to check.
- **Where it goes:** the same lesson, in its `character` section, shown as *Kanji*, *Hanzi* or
  *Hanja*.
- **The back of its card** lists your words written with it, as a kanji's does.
- **Characters you already have** are marked in the list and can't be added twice. In Chinese, a word
  of one character counts as its card.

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

- **Tones:** Pinyin has tone marks or tone numbers. Jyutping has no tone marks, so its numbers are
  plain or raised.
- **Colors:** each syllable in the color of its tone. They are off until you turn them on.

The word for *student*, 学生 or 學生, is shown as:

| Tones | Without colors | With colors |
| --- | --- | --- |
| Pinyin marks | xuésheng | <span class="tone-green">xué</span><span class="tone-gray">sheng</span> |
| Pinyin numbers | xue2sheng5 | <span class="tone-green">xue2</span><span class="tone-gray">sheng5</span> |
| Jyutping, plain | hok6 saang1 | <span class="tone-teal">hok6</span> <span class="tone-red">saang1</span> |
| Jyutping, raised | hok<sup>6</sup> saang<sup>1</sup> | <span class="tone-teal">hok<sup>6</sup></span> <span class="tone-red">saang<sup>1</sup></span> |

These are the colors of each tone:

| Tone | Pinyin | Jyutping |
| --- | --- | --- |
| 1 | <span class="tone-red">mā</span> (妈), red | <span class="tone-red">si1</span> (詩), red |
| 2 | <span class="tone-green">má</span> (麻), green | <span class="tone-green">si2</span> (史), green |
| 3 | <span class="tone-blue">mǎ</span> (马), blue | <span class="tone-blue">si3</span> (試), blue |
| 4 | <span class="tone-purple">mà</span> (骂), purple | <span class="tone-purple">si4</span> (時), purple |
| 5 | <span class="tone-gray">ma</span> (吗), gray, neutral tone | <span class="tone-gold">si5</span> (市), gold |
| 6 | | <span class="tone-teal">si6</span> (事), teal |

Tones 1 to 4 have [the colors of the Pleco
dictionary](https://www.plecoforums.com/threads/color-schemes-ui-tones.2101), in shades that read
well on the app's light and dark cards. The other colors are this app's own choice. There is no
standard set, so the same color can mean another tone in another app or book.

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
For example:

| Korean | RR and IPA | What changes |
| --- | --- | --- |
| 학생 | haksaeng [hak̚.s͈ɛŋ] | ㅅ is tense after ㄱ. RR doesn't show it. |
| 한국어 | hangugeo [han.ɡu.ɡʌ] | The final ㄱ moves to the next syllable. |
| 국물 | gungmul [kuŋ.mul] | ㄱ before ㅁ sounds like ㅇ. |
| 같이 | gachi [ka.t͡ɕʰi] | ㅌ before 이 sounds like ㅊ. |
| 좋아요 | joayo [t͡ɕo.a.jo] | ㅎ before a vowel is silent. |
| 신라 | silla [ɕil.la] | ㄴ next to ㄹ sounds like ㄹ. |
| 저는 학생이에요. | jeoneun haksaengieyo. [t͡ɕʌ.nɯn hak̚.s͈ɛŋ.i.e.jo.] | A sentence, when its switch is on. |
