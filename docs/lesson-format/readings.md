# Readings and character forms

A word can say how it is read, and how else it is written. These fields are optional. They are shown
on the back of the word's cards, never on the front, and can be edited in the app. To be asked for a
reading, turn on [reading cards](reading-cards.md).

| Language | Fields |
| --- | --- |
| Mandarin | `pinyin`, `simplified`, `traditional`, `zhuyin`, `jyutping` |
| Cantonese | `jyutping`, `simplified`, `traditional`, `pinyin` |
| Japanese | `reading` for a word in kanji, `kanji` for a word in kana |
| Korean | `hanja` |
| Any language | `reading`, `variants` |

## Examples

Mandarin:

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

Cantonese, with `target:` as `yue`, `zh-HK`, `zh-MO` or `zh-yue`:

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

Korean:

```yaml
target: ko
meaning: en
vocabulary:
  nouns:
    - target: "학생"
      hanja: "學生"
      meaning: "student"
```

### Several readings or forms

A field can have more than one value: a list, or one text split by `/`, `;` or `、`.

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

The card shows them with a slash between them, as in *shéi / shuí*, and leaves out the form the word
is already written in. They must be for the same meaning: 行 *háng* (row) and 行 *xíng* (to walk) are
two entries.

## The fields

- **`reading`** is how the word is read, when its writing doesn't show it, such as kana for a word
  in kanji. In a Mandarin lesson `pinyin` is the word's reading, and in a Cantonese one `jyutping`.
- **`simplified`** and **`traditional`** are the two forms of a Chinese word. The card shows the one
  that differs from the word: 学生 shows *Traditional: 學生*.
- **`hanja`** is the Hanja of a Korean word. Leave it out for a native Korean word. If the same
  meaning has two forms, list both: `hanja: [國, 国]`. New words whose Hanja you know
  [come first](../features/review.md#which-new-cards-come-first).
- **`kanji`** is the kanji of a Japanese word written in kana: `target: すし`, `kanji: 寿司`. A word
  written in kanji has a `reading` instead.
- **`variants`** is another spelling, or a variant character, in any language: `target: color`,
  `variants: colour`. The card shows *Also written: colour*.
- **`onyomi`** and **`kunyomi`** are the readings of a [kanji studied on its own](#kanji).

`reading` can be written instead of `pinyin` or `jyutping` for the lesson's own reading. `粵拼` is
read as `jyutping`, `bopomofo` and `注音` as `zhuyin`, and `variant` as `variants`.

### Pinyin, Jyutping and Zhuyin

- **Pinyin with tone numbers**, such as `xue2sheng5` or `lu:4`, is shown with tone marks:
  *xuésheng*, *lǜ*. The file and the editor keep it as you wrote it. Jyutping is shown with its
  numbers.
- **The field's name counts**, not the lesson's language: in a Cantonese lesson, `pinyin` is the
  word's Mandarin reading, and is shown as *Pinyin: xuésheng*.
- **The voice** follows the lesson's language, whatever the fields.
- **Old Cantonese lessons** that have their Jyutping under `pinyin:` need it renamed to `jyutping:`.
  Otherwise it is read as pinyin the next time you import them, and the reading is left empty.

### When you import the file again

A reading or form that you edited in the app stays, unless it was changed in the file. The app can
also [write its words back](importing.md#writing-the-apps-words-back-to-the-files) to the files.

## The lesson's language

`target:` names the language, with a region or script if it matters. It also picks the voice:

- `zh-TW` and `zh-Hant` are spoken by a Taiwanese voice;
- `yue`, `zh-HK` and `zh-MO` by a Cantonese voice;
- other Chinese by a Mainland voice.

Inside a word, a language code has no region: `zh:`, not `zh-TW:`. A lesson with `target: yue` or
`target: cmn` can use `yue:` or `cmn:`.

### Without `target:`

The app then goes by the first of these that says something:

1. A language code used in the words, such as `zh:`. `en:` doesn't count, as it is taken for the
   meaning.
2. The writing of the words, or of the text if there are no words. Hangul is Korean and kana is
   Japanese. Chinese characters alone are Chinese, or Japanese if there is kana elsewhere in the
   lesson.
3. In Add Lessons, the **Language** you picked. This also decides whether Chinese characters alone
   are Japanese, Mandarin or Cantonese.

If nothing decides, as for a lesson in Latin letters, the app asks: with **Choose language** in Add
Lessons, or once for all the files that need it. Until you pick a **Language**, the language the app
shows is used only if the text could be in it.

A file you imported before keeps its lesson's language. Add `target:` to a file, and the app doesn't
have to ask.

### Regions

- **Dropped** when it adds nothing to the language: `ko-KR` is `ko`, `ja-JP` is `ja`, and `de-DE` is
  `de`.
- **Kept** when it names a variant, as in `de-AT`. Chinese, English, Spanish, Portuguese, French and
  Arabic always keep theirs.

How the app groups regions is in [Languages](../features/languages.md#regions).

## Kanji

A Japanese lesson can study kanji on their own. Put them in the `character` section, with their
meaning and their readings, `onyomi` and `kunyomi`:

```yaml
target: ja
meaning: en
vocabulary:
  character:
    - target: "食"
      onyomi: "ショク"
      kunyomi: ["た.べる", "く.う"]
      meaning: "eat, food"
  verbs:
    - target: "食べる"
      reading: "たべる"
      meaning: "to eat"
```

In a `## Vocabulary` list, the same kanji goes under `### Kanji`, with its on'yomi in katakana and
its kun'yomi in hiragana:

```md
### Kanji
- 食 (ショク, た.べる, く.う) - eat, food
```

- **Other names:** `on` and `kun`, `on'yomi` and `kun'yomi`, and `音読み` and `訓読み` are read too.
- **Cards:** a kanji has a card from the kanji to its meaning. Its readings can be asked too, with
  [reading cards](reading-cards.md).
- **The back of the card** shows its readings, and the words in your lessons that are written with
  it. A word counts if it has the kanji in it, or in another of its forms, such as `kanji` or
  `variants`.
- **From a word:** the word's editor can [add a card for one of its
  characters](../features/languages.md#cards-of-a-words-characters).
- **Chinese characters and Hanja** go in the `character` section too. They have a `reading` like any
  word, and the back of the card lists the words written with them too.
- **Shown by its name:** the section is shown as *Kanji*, *Hanzi* or *Hanja*, as the lesson's
  language calls its characters.
- **Only in Japanese, Chinese and Korean:** in a lesson of any other language, `character` is a
  section name like any other, and its entries are words.
- **Older files** have a `kanji` (or `漢字`) section in Japanese, `hanzi` (`汉字`, `漢字`) in Chinese,
  or `hanja` (`한자`, `漢字`) in Korean. Each is still read as the `character` section of its own
  language only: a `kanji` section of a Chinese lesson holds words. Characters saved from them are
  moved to `character`, with their progress.
- **Never the same word as a word:** a kanji, Chinese character or Hanja is never taken for the word
  written the same way, such as 学 the character and 学 the word. Each has cards of its own, and
  they aren't paired when importing or when [finding duplicates](../features/merging.md#finding-duplicates).
- **Outside the `character` section**, an entry is a word like any other. `onyomi` and `kunyomi` are
  then shown but never asked, and the app warns you before importing. Use `reading` for a word.
