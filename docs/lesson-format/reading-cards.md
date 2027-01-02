# Reading cards

A reading card asks how a word is read. Any word with a `reading` that differs from how it is
written can have one, in any language. They are off until you turn them on.

<p>
  <img src="../images/phone-reading-card.png" alt="The back of a reading card for a Japanese word, with the typed reading marked right" width="31%">
  <img src="../images/phone-onyomi-card.png" alt="The back of an on’yomi card for the kanji 日, with ジツ typed and marked right, and words written with the kanji" width="31%">
</p>

## Which cards there are

Every word has a card from the word to its meaning, and one from the meaning to the word. A word
with a reading can also have these:

- **From the word:** 食べる asks for *たべる*, and 学生 for *xuésheng*.
  - In Japanese, a word in kana with its `kanji` is asked from the kanji: 寿司 asks for *すし*.
  - In Korean, a word with `hanja` is asked from its Hanja: 學生 asks for *학생*.
- **From the meaning:** *to eat* asks for *たべる*. A word that is its own reading, such as a Korean
  word in Hangul or a Japanese word in kana, doesn't have this one: its meaning card already asks
  for it.
- **A kanji's readings:** an entry in the `character` section of a Japanese lesson has two cards for its on'yomi and two for
  its kun'yomi, from the kanji and from its meaning.

## Turning them on

- **In the word's editor**, with the switches under *Cards › Reading cards*.
- **In a lesson's word list**, with *Reading cards* next to the word's other cards.
- **In a lesson file**, with `cards:`. At the top of the file it is for every word. On a word, it is
  for that word instead.

```yaml
target: ja
meaning: en
cards: reading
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
      cards: [reading, meaning-reading]
  nouns:
    - target: "すし"
      kanji: "寿司"
      meaning: "sushi"
      cards: []
```

Write one name, or a list. `cards: []` on a word turns none on.

| Asks for | From the word | From the meaning |
| --- | --- | --- |
| The word's reading, or a kanji's on'yomi and kun'yomi | `reading` | `meaning-reading` |
| A kanji's on'yomi | `onyomi` or `on` | `meaning-onyomi` |
| A kanji's kun'yomi | `kunyomi` or `kun` | `meaning-kunyomi` |
| A Cantonese word's pinyin | `pinyin` | `meaning-pinyin` |
| A Mandarin word's Jyutping | `jyutping` | `meaning-jyutping` |
| A Mandarin word's Zhuyin | `zhuyin` or `bopomofo` | `meaning-zhuyin` |

- **A reading the word doesn't have** makes no card.
- **`reading`** doesn't turn on the last three. They need their own names.
- **The word's two other cards** can't be named here. They have
  [rules of their own](../features/cards.md#directions).

### When you import or export

- **Importing the file again** turns on cards that the file names and the word doesn't have yet. A
  card you turned off in the app stays off. Taking a name out of the file turns nothing off.
- **Exporting, or writing words back to the file,** writes `cards:` on a word when its cards differ
  from what the file turns on.

If you clear a word's reading, its reading cards are left out of reviews, and keep their progress
until it has a reading again.

## Answering

The front gives nothing away. It has no reading and no audio, and the word is blanked out in the
sentence. A kanji's reading cards have no sentence.

Type the reading in *Your answer*, and press Enter or **Show Answer**. The back says *Right* or
*Wrong*, and underlines the wrong parts in red. After a wrong answer, Enter presses *Again*, and
after a right one *Good*. You can still choose any rating.

### In any language

- **Upper case, spaces and punctuation** don't count.
- **If there are several readings**, any one is right: 誰 is `shéi` or `shuí`. You can also type more
  than one, split by `/`, `;`, `,` or `、`. All of them must then be right.

### Japanese

- **Hiragana and katakana** are both right: `しょく` for ショク.
- **A kun'yomi with a dot**, such as た.べる, can be typed as `たべる`, `た.べる` or `た`.
- **Romaji turns into kana** as you type, so you don't need a Japanese keyboard: `taberu` becomes
  `たべる`, `kitte` `きって` and `ra-men` `らーめん`.
- **Katakana** comes from capitals (`SHOKU`), and from any romaji on an on'yomi card.
- **ん** is `nn` or `n'`, or `n` before a consonant or at the end: `konnnichiha` becomes `こんにちは`.
- **The あ button** in the answer box (**ア** on an on'yomi card) turns this off and on for the
  device.

### Mandarin

Type pinyin with tone numbers, such as `xue2sheng5`. It is shown with tone marks as you type. Tone
marks are read too.

- **The neutral tone** is 5, 0 or no number. Any other syllable needs its number.
- **一 and 不** can have the tone they change to: 一个 is `yi1ge4` or `yi2ge4`.
- **ü** is typed as `v` or `u:`, as in `nv3`.

### Cantonese, and other systems

- **Jyutping** is typed with its tone numbers: `hok6 saang1`.
- **Zhuyin** is typed with its tone marks: `ㄒㄩㄝˊ ㄕㄥ˙`.
- **Pinyin in a Cantonese lesson** is checked as in a Mandarin one, and Jyutping in a Mandarin
  lesson as in a Cantonese one.
