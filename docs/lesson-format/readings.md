# Readings and character forms

A word can say how it is read and how else it is written. These fields are optional, are shown on
the answer side of the word's cards (never on the front), and can be edited in the vocabulary
editor. A reading can also be asked for, by [reading cards](reading-cards.md), which are off until
turned on.

Mandarin Chinese: `pinyin` (or `reading`), `simplified` and `traditional`; also `jyutping`, its
Cantonese reading, and `zhuyin` (or `bopomofo`, `注音`), its Zhuyin.

```yaml
target: zh-CN
meaning: en
vocabulary:
  nouns:
    - target: "学生"
      pinyin: "xuésheng"
      simplified: "学生"
      traditional: "學生"
      zhuyin: "ㄒㄩㄝˊ ㄕㄥ˙"
      meaning: "student"
```

Cantonese (`target: yue`, or Chinese of Hong Kong or Macau: `zh-HK`, `zh-MO`, `zh-yue`): `jyutping`
(or `粵拼`, or `reading`), `simplified` and `traditional`; also `pinyin`, its Mandarin reading.

```yaml
target: zh-HK
meaning: en
vocabulary:
  nouns:
    - target: "學生"
      jyutping: "hok6 saang1"
      pinyin: "xuésheng"
      meaning: "student"
```

Korean: `hanja`, for a Sino-Korean word. Japanese: `reading` for a word written in kanji, or `kanji`
for a word written in kana. Any language: `variants`, for other ways the word is written.

```yaml
target: ko
meaning: en
vocabulary:
  nouns:
    - target: "학생"
      hanja: "學生"
      meaning: "student"
```

Several alternatives: a reading or form can list more than one, as a YAML list or in one string
split by `/`, `;` or `、`. They are alternatives for the same word and meaning (誰 is read shéi or
shuí; 台灣 is also written 臺灣). A reading that goes with a different meaning, such as 行 háng (row) and
xíng (to walk), belongs in an entry of its own.

```yaml
target: zh-TW
meaning: en
vocabulary:
  pronouns:
    - target: "誰"
      pinyin: ["shéi", "shuí"]
      simplified: "谁"
      meaning: "who"
  nouns:
    - target: "台灣"
      pinyin: "Táiwān"
      traditional: ["臺灣", "台灣"]
      meaning: "Taiwan"
```

The card shows the alternatives with a slash between them (*shéi / shuí*, *Traditional: 臺灣*, leaving
out the form the word is already written in), and the character zoom draws each variant on its own.
Export, and writing words back to a lesson file, write a list when there is more than one.

- **Importing the file again** treats these like the word and its translation: one edited in the app
  stays while the file's entry is as it was, and one changed in the file is taken. Writing the app's
  words back to a folder writes them too, under the key the entry already uses.
- **Tone numbers.** Pinyin written with tone numbers, as Pleco and CC-CEDICT write it
  (`pinyin: xue2sheng5`, `lu:4`), is shown with tone marks on the card (*xuésheng*, *lǜ*). The file
  and the editor keep it as written. Jyutping is shown as written, since it is written with tone
  numbers (`nei5 hou2`).
- **`reading`** is how the word is read, in any language whose writing does not show it, such as
  kana for a Japanese word. `pinyin` is that reading in a Mandarin lesson, and `jyutping` in a
  Cantonese one. When an entry has more than one, the first one is used. Export writes `pinyin` in a
  Mandarin lesson, `jyutping` in a Cantonese one and `reading` in any other.
- **The field's name says how a reading is read; the lesson's language says how it is spoken**
  (#566). A `pinyin:` field is always pinyin: in a Cantonese lesson it is kept as the word's pinyin,
  shown as *Pinyin: xuésheng*, with tone marks. A `jyutping:` field is always Jyutping: in a
  Mandarin lesson it is the word's Jyutping, shown as written (*Jyutping: hok6 saang1*). Each is
  written back under its own name.
  - Text-to-speech follows the lesson's language, whatever the fields: a Cantonese lesson is spoken
    in Cantonese.
  - Each can be asked by [reading cards](reading-cards.md) of its own (`cards: pinyin`, `jyutping`
    or `zhuyin`), checked as its system is: a Cantonese word's pinyin is typed with tone numbers and
    checked as in a Mandarin lesson.
  - A Cantonese lesson that wrote its Jyutping under `pinyin:` (as the app's export did before)
    should rename the key to `jyutping:` (or `reading:`): otherwise, importing it again reads it as
    pinyin, and the word's reading is left empty.
- **`zhuyin`** (also `bopomofo` or `注音`) is a Mandarin word's Zhuyin, also called Bopomofo
  (`ㄒㄩㄝˊ ㄕㄥ˙`), shown as *Zhuyin: ㄒㄩㄝˊ ㄕㄥ˙*. It is not asked by reading cards: those ask for the
  pinyin.
- **`simplified`** and **`traditional`** record both forms of a Chinese word, whichever one the
  lesson is written in. The card shows the form that differs from the word itself: a `学生` card shows
  *Traditional: 學生*.
- **`hanja`** is the Hanja of a Korean word, shown as *Hanja: 學生*. Leave it out for a native Korean
  word. New words whose Hanja are in words already reviewed come first (see
  [New and due cards](../features/review.md#new-and-due-cards)). A word with more than one Hanja
  form for the same meaning lists them all, such as a full and an abbreviated character
  (`target: 국`, `hanja: [國, 国]`).
- **`kanji`** is the kanji of a Japanese word written in kana (`target: すし`, `kanji: 寿司`), shown as
  *Kanji: 寿司*. A word written in kanji takes a `reading` instead.
- **`onyomi`** and **`kunyomi`** are the readings of a kanji studied on its own, in a `kanji`
  section (see [Kanji](#kanji) below).
- **`variants`** (or `variant`) is how else the word is written, in any language: another spelling
  (`color`, `variants: colour`; `짜장면`, `variants: 자장면`) or a variant character (`寿司`,
  `variants: 鮨`). It is shown as *Also written: colour*.
- **`target:`** names the lesson's language, with its region or script (`zh-CN`, `zh-TW`,
  `zh-Hant`); it is kept, and picks the text-to-speech voice (Taiwanese for `zh-TW` and `zh-Hant`,
  Cantonese for `zh-HK` and `zh-MO`, mainland otherwise). Language-code keys are the language alone
  (`zh:`, not `zh-TW:`). A Cantonese or Mandarin lesson can also be keyed by its own code:
  `target: yue` with `yue:` entries, or `target: cmn` with `cmn:`.
  - **Without `target:`.** Without `target:`, the language is taken from a language-code key (`zh:`;
    not `en:`, taken for the meaning). With neither, it is the one the script of the words shows:
    Korean for Hangul, Japanese for kana, and for Han characters alone Chinese, or Japanese when the
    lesson has kana elsewhere; for a lesson without words, the script of its text.
  - **When the script doesn't decide.** In **Add Lessons**, Han characters alone are read as the
    screen's **Language** when that is written in them (Japanese, Mandarin of any region,
    Cantonese). Latin text alone could be many languages, and neither do words in both Hangul and
    kana decide, so then the lesson is in the **Language** picked in Add Lessons.
    - Until one is picked, that is the language the app shows, which is taken only if it could be
      the text's (Spanish, but not Korean, for Latin letters); otherwise the app asks: with a
      **Choose language** button over the preview, and for files, folders and ZIP archives, once for
      all the lessons that need it.
    - A file imported before keeps the language its lesson has. Adding `target:` to the file skips
      the question.
  - **Regions.** A region that says nothing more than the language is dropped: `ko-KR` is `ko`,
    `ja-JP` is `ja`, `th-TH` is `th`, and likewise `vi-VN`, `id-ID`, `tr-TR`, `de-DE`, `it-IT`,
    `ru-RU`, `pl-PL`, `uk-UA`, `cs-CZ`, `hu-HU`, `ro-RO`, `el-GR`, `he-IL`, `hi-IN`, `fi-FI` and
    `da-DK`. A region that tells a variant apart is kept (`pt-BR`, `en-GB`, `de-AT`), and Chinese,
    English, Spanish, Portuguese, French and Arabic always keep theirs.

## Kanji

A Japanese lesson can study kanji on their own: put them in a `kanji` (or `漢字`) section, each with
its meaning and its readings, `onyomi` and `kunyomi` (or `on`/`kun`, `on'yomi`/`kun'yomi`,
`音読み`/`訓読み`). Either can list more than one, as other readings do.

```yaml
target: ja
meaning: en
vocabulary:
  kanji:
    - target: "食"
      onyomi: "ショク"
      kunyomi: ["た.べる", "く.う"]
      meaning: "eat, food"
  verbs:
    - target: "食べる"
      reading: "たべる"
      meaning: "to eat"
```

In a `## Vocabulary` list, the same kanji is an entry under `### Kanji`, its on'yomi in katakana and
its kun'yomi in hiragana:

```md
### Kanji
- 食 (ショク, た.べる, く.う) - eat, food
```

- A kanji gets one card, from the kanji to its meaning. Its on'yomi and kun'yomi can be asked too,
  once turned on, each from the kanji and from its meaning (see [Reading cards](reading-cards.md)).
- The back of the card shows its readings (*On: ショク*, *Kun: た.べる / く.う*) and the words in your
  lessons of the same language that are written with it, with their meanings (*食べる to eat*). A word
  counts when the kanji is in the word, its `kanji` or its `variants`.
- Zooming into a word's characters draws its kanji alone, each apart (食べる as 食; すし with
  `kanji: [寿司, 鮨]` as 寿 司 and 鮨), with the word and its reading above them. It needs no `kanji`
  section: a word's zoom shows nothing from it.
- The vocabulary editor has *On'yomi* and *Kun'yomi* fields for an entry in a `kanji` section. They
  are exported, backed up, synced and written back to the lesson file like other readings.
- Outside a `kanji` section, an entry with `onyomi` or `kunyomi` is a word like any other: they are
  kept and shown, but no card asks for them, and the import preview warns about it. A word's own
  reading is its `reading`.
