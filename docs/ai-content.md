# AI-made content

Where LinguaSRS shows language content written by AI, and how to tell. It covers words, translations and grammar you might learn from. The app's code and docs are also mostly written with an AI coding agent (Claude Code), and aren't listed.

## The rule

The app has no AI-written list of what words mean, how they are read or how common they are. Those come from your own lessons, from a [dictionary](features/dictionaries.md), or from an AI suggestion you asked for.

**No feature depends on AI.** Each one works without AI features and without a key, and AI may only
add to it: a suggestion to take or leave, or a faster way to do what can be done by hand. Those that
are AI by nature, such as the chats, are extras.

**The web demo's sample lessons are an exception**: they are there to try the app, not to learn from.

## Built into the app

These were written with AI and come with the app. None of them changes your lessons' words or meanings.

| Content | Where you see it | If it is wrong |
| --- | --- | --- |
| Sample lessons (`assets/demo/`): words, readings, meanings and example sentences in Korean, Chinese and Japanese | Only the [web demo](web-demo.md) starts with them. Each says so under its title | A sample teaches something wrong |
| English names of the Korean Basic Dictionary's tags (`krdict_names.dart`), such as *psychology* for 심리. The dictionary names its tags only in Korean | The dictionary's page, which says so, and the folder names and notes of lessons made there | A tag's name misleads. The Korean name is beside it on the page, and the words, meanings and definitions are the dictionary's own |
| Korean irregular verbs and adjectives, as short lists of syllables (`korean_sentence_forms.dart`) | Not shown: they find a word in its example sentence, such as 듣다 in 들어요 | A word isn't found in a sentence, or is found where it isn't. Mark it with `**` in the lesson |
| Korean and Japanese endings and particles, for finding conjugated words | Not shown: they are used in search and to find words in sentences | As above |
| French irregular verbs, nouns and adjectives, and short lists of words that look like a form of another (`french_word_forms.dart`, `french_verb_tenses.dart`, `french_sentence_forms.dart`). The forms were checked against Wiktionary's | Not shown: they find a word in sentences and in search, such as *aller* in *je vais* | As above |
| 14 short or joined Korean forms and the word each counts for, such as 게 for 것 (것이) and not *crab*, and 4 names that are also words, such as 부산 (`krdict_order.dart`) | Not shown: they correct the counts that put the [Korean Basic Dictionary](features/dictionaries.md#korean-basic-dictionary)'s common words first. The counts themselves are of its own example sentences | A word comes too early or too late in its level. Its level, meaning and sentences are the dictionary's own |
| Four endings a Korean word adds to its Hanja, 하다, 되다, 시키다 and 히 (`korean_support.dart`), and which endings of a Japanese verb or い-adjective show its kanji's kun'yomi (`japanese_support.dart`). Checked against KANJIDIC2, which isn't in the app | The reading filled in for a [new Hanja or kanji card](features/languages.md#cards-of-a-words-characters), such as 공 for 工 and た.べる for 食 | The reading is left empty, or has to be corrected before you save the card |
| Common English irregular verbs, as a short list of their past forms (`english_sense_forms.dart`) | Not shown: they find a word's meaning in the translation of an example, such as *to go* in "I went home" | A meaning isn't marked in the translation, or the wrong word is. Change the bold in the word's editor |
| The example lesson in the empty Markdown editor of Add Lessons | As a placeholder, never imported | An example is unnatural |

The lists of irregular words, endings and particles are grammar rules, used in place of a morphological analyzer with a dictionary, such as MeCab with mecab-ko-dic for Korean, which would make the app much larger. They are short because the irregular forms are few, and what they miss can be marked by hand.

## In the screenshots

The pictures in the README and on this website show no one's real lessons or progress:

- **The lessons** in them, with their words and sentences, were written with AI. Most are the web
  demo's sample lessons; those being typed in Add Lessons were written for the docs. They may have
  mistakes, so don't learn from them.
- **The dictionary page is not AI's:** its tags and numbers of words are from the real
  [JMdict](features/dictionaries.md#jmdict), whose example sentences are from the Tatoeba Project.
- **Study activity** shows made-up reviews.
- **The app's screens** are real, taken from the web demo by a script, not drawn by AI. The title bar
  of the Windows window is drawn on ([how they are taken](website.md#screenshots)).

## Made when you ask

These need **AI features** switched on in Settings and your own DeepSeek API key. Without a key, nothing here runs.

| Feature | Marked as AI's |
| --- | --- |
| *Generate vocabulary list with AI*, for a lesson with no words | A note on each word: *Suggested by AI: check this word…* |
| Words, senses and example sentences added from an AI chat, and *Split off another sense…* | A note on each new word and each new sentence |
| *Move with AI*, which reads a `## Vocabulary` section you wrote | Not marked: the words are meant to be yours. Check the preview |
| Hints that tell similar words apart, merge suggestions, *Suggest changes* after a split, and changes to a word's meaning, reading or forms from its AI chat | Not marked once you accept them |
| AI chats | The whole chat is AI's |

Your own words and sentences don't get a note when AI suggests them again. You can edit or delete a note like any other.

## Not AI

- **Dictionaries:** the words, readings, meanings and example sentences in them:
  - [JMdict](https://www.edrdg.org/jmdict/j_jmdict.html), with sentences from the
    [Tatoeba Project](https://tatoeba.org/).
  - The [Korean Basic Dictionary](https://krdict.korean.go.kr/), with its own sentences.
  - [Wiktionary](https://en.wiktionary.org/), with its own sentences, read from the copy at
    [kaikki.org](https://kaikki.org/).
- **Files you import:** the app adds nothing written by AI to them unless you ask.
- **[Cards of a word's characters](features/languages.md#cards-of-a-words-characters):** what is filled
  in comes from your own words, and for Chinese also from Wiktionary, if it is downloaded.
- **Filling in** [words without a meaning](lesson-format/vocabulary-sections.md#words-without-a-meaning): the meaning is looked up in a dictionary. Which of its meanings comes first is chosen by rules, not by AI.
