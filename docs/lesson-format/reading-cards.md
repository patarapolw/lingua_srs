# Reading cards

A card is named by what its front shows and what it asks for; its back always shows the whole word.
Every word has a card with the word on the front, asking for its meaning, and one with the meaning
on the front (and a sentence with the word blanked out), asking for the word. A word with a reading
can also be asked for the reading, from either front (#470):

- **From the word:** 食べる to *たべる*, 学生 to *xuésheng*. In Japanese, a word written in kana with its
  `kanji` is asked from the kanji (寿司 to *すし*). In Korean, a word with `hanja` is asked from its
  Hanja, for the word itself (學生 to *학생*).
- **From the meaning:** *to eat* to *たべる*, *student* to *xuésheng*: the front is the meaning card's,
  and the card asks how the word is read rather than how it is written. Not offered when the reading
  is the word itself, as for a Korean word's Hangul or a Japanese word written in kana: its meaning
  card already asks for it.
- **A kanji's readings:** an entry in a `kanji` section has two cards for its on'yomi, from the
  kanji and from its meaning, and two for its kun'yomi; each asks for a reading of its kind, and any
  one of them is right.

Any language's word with a `reading` that differs from how it is written can have them, not only
Chinese, Japanese and Korean. They are off for every word until turned on, with `cards:` in the
lesson file, with the word's switches under *Cards › Reading cards* in the vocabulary editor
(collapsed unless one is on), or in a lesson's word list, where a word with a reading has *Reading
cards* next to its two card chips, which opens a chip for each. `cards:` at the top of a file is for
every word in it, and on a word, for that word alone instead:

```yaml
target: ja
meaning: en
cards: reading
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
      cards: [reading, meaning-reading]
  nouns:
    - target: "すし"
      kanji: "寿司"
      meaning: "sushi"
      cards: []
```

- **Names.** `reading` is every card asking for a reading from the word (a kanji's on'yomi and
  kun'yomi too), `meaning-reading` every one asking for it from the meaning, `onyomi` and `kunyomi`
  (or `on` and `kun`) one of a kanji's from the kanji, and `meaning-onyomi` and `meaning-kunyomi`
  one from its meaning. A reading in another system than the lesson's own (#566) has cards of its
  own, which `reading` doesn't turn on: `pinyin` (a Cantonese word's), `jyutping` (a Mandarin
  word's) and `zhuyin` (or `bopomofo`), from the word, and `meaning-pinyin`, `meaning-jyutping` and
  `meaning-zhuyin` from the meaning. Write one name or a list; `cards: []` on a word turns none on.
  A card the word has no reading for is not made. The two cards every word has are not listed: their
  own rules decide them.
- **Importing again** turns on a card the file names that the word does not have yet, and leaves the
  others as they are: a card turned off in the app stays off, with its progress. Taking a name out
  of the file turns nothing off.
- **Export and writing back** write a word's `cards:` with the reading cards it has on, when they
  differ from what the file turns on for it.
- **The front** gives nothing away: no reading, no audio before the answer, and its example sentence
  only with the word blanked out, as on the meaning card: in any language, the sentence could
  otherwise have the word in it as it is read (a Korean word's Hangul, asked from its Hanja). A
  kanji's reading cards show no sentence: they ask for the character's readings, not one word's. The
  *Hints* of the card with the same front are shown on it.
- **Typing the answer.** A reading card's front opens *Your answer* to type in (with the keyboard's
  focus on a computer and in the web version); Enter or **Show Answer** shows the answer (a tap on
  the card doesn't while *Your answer* is open), and the back, the same as every card's, checks what
  was typed. The answer box moves up, right under the word and its meaning, and is outlined in green
  or red; under its field it says *Right* or *Wrong* and shows what was typed, the wrong parts in
  red and underlined. The whole box is scrolled into view, and stays in view above the keyboard
  while its field is focused.
  - **In any language:** case, spaces and punctuation don't count (`Hok6 saang1` is `hok6saang1`).
    The keyboard doesn't autocorrect what is typed, so romaji, pinyin and Jyutping aren't turned
    into English words; its suggestions stay on, since on Android turning them off leaves Gboard
    with Latin letters only (#570).
  - **Several answers:** a reading with alternatives (誰 `shéi / shuí`) takes any one of them. More
    than one typed, split by `/`, `;`, `,` or `、`, is right when each of them is. On a kanji's
    on'yomi and kun'yomi cards, any one reading of the kind is enough.
  - **Japanese:** hiragana and katakana alike (`しょく` for ショク). A kun'yomi with a dot before its
    okurigana is right whole, with or without the dot, or as its stem: た.べる as `たべる`, `た.べる` or `た`.
    - **Romaji turns into kana as it is typed**, as an input method does, so a keyboard without
      Japanese (or one that offers kanji) isn't needed: `taberu` is `たべる`, `kitte` `きって`, `ra-men`
      `らーめん`. An on'yomi card turns it into katakana (`shoku` is `ショク`), and so do capitals anywhere
      (`SHOKU`), though not one capital alone, as a keyboard may make after a space (`Oyogu` is
      `およぐ`). A letter that doesn't finish a kana yet (`k`, `ky`) waits for the next, and so does an
      `n` at the end: the next letter makes it `な` or `ん` (`kani` is `かに`, `kanji` `かんじ`). `nn` is
      `ん` at once, as are `n'` and an `n` before a consonant, so `konnnichiha` is `こんにちは` and
      `onnna` `おんな`. Showing the answer turns a final `n` into `ん` (`hon` is `ほん`). Punctuation and
      spaces stay as typed, and kana typed with a Japanese keyboard is left as it is.
    - The **あ** button in the answer box's title row (**ア** on an on'yomi card) turns this off and
      on. It is kept on the device, on until turned off. Turned on again, it turns what was already
      typed.
  - **Mandarin:** type the pinyin with tone numbers (`xue2sheng5`); it shows with tone marks under
    the box as you type (*xuésheng*), and the back shows it so, with the wrong syllables marked. The
    neutral tone is 5, 0 or no number (`xue2sheng`); a tone 1 to 4 on a neutral syllable is wrong,
    and so is a missing number on a syllable with a tone. 一 and 不 also take the tones they change
    to: 一个 is right as `yi1ge4` or `yi2ge4`, 不是 as `bu4shi4` or `bu2shi4`. Apostrophes don't count,
    `v` or `u:` is `ü` (`nv3`), and tone marks typed are read too.
  - **Cantonese:** Jyutping with its tone numbers, as written (`hok6 saang1`).
  - **Pinyin, Jyutping and Zhuyin cards** check their reading as its system is, whatever the
    lesson's language: pinyin as in Mandarin, Jyutping as in Cantonese, and Zhuyin as written, with
    its tone marks (`ㄒㄩㄝˊ ㄕㄥ˙`; spaces don't count).
  - **Grading:** after a wrong answer, Again is the wide button and Enter presses it; after a right
    one, Good is, as on every card. Any button can still be pressed.
- A reading card turned on whose reading is later cleared keeps its progress, and is left out of
  reviews until the word has a reading again.
