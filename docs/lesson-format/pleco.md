# Importing Pleco flashcards

Pleco's flashcards become Mandarin or Cantonese lessons. Pleco can export them in two formats:

| | Text (`.txt`) | XML (`.xml`) |
| --- | --- | --- |
| Words, pinyin, definitions with their examples, categories | yes | yes |
| Review progress | no | yes, with **Statistics** on |
| Documented by Pleco | [yes](https://android.pleco.com/manual/310/flash.html) | no: its manual says the format will probably change |

Use the XML to bring your progress too. You can also import both, in either order: the words are the
same, and keep their progress.

## Exporting from Pleco

In Pleco, use *Export Cards*. Under *Include Data*, turn on:

- **Card definitions**, for cards with a definition of your own;
- **Dictionary definitions**, with **(remap if unexportable)**;
- **Categories**, which become your lessons;
- **Statistics**, for your progress (XML only);
- **Cantonese**, for Cantonese readings in the text format. The XML always has them.

For the text format, also set **File format** to *Text File*, **Text encoding** to *UTF-8*, and
**Character set** to *Both*.

A card has the definition and examples of one dictionary, the one it is linked to. Pleco's backup
file (`.pqb`) can't be imported, since most of its cards have no definition.

## Importing the file

In **Add Lessons**, pick the file with **Files** or **Import from**. **Language** decides what the
cards become:

| Language | Words are | Folder |
| --- | --- | --- |
| Mandarin Chinese (Mainland) | simplified, with pinyin | *Pleco* |
| Mandarin Chinese (Taiwan) | traditional, with pinyin | *Pleco (Taiwan)* |
| Cantonese | traditional, with Jyutping | *Pleco (Cantonese)* |

The three are apart, with their own progress. Importing for one doesn't change the others.

### Lessons

Each category in Pleco becomes a lesson, in the same folders as in Pleco. Cards without a category
are in *Uncategorized*. A card in two categories is in both lessons, and shares its progress.

A category of more than 100 cards becomes a folder of lessons with 100 cards each, such as *Level
7-9 (1–100)*. To sort them by how ready the words are to learn, use [Regroup
words](../features/adding-lessons.md#regroup-words).

The common words come first, since Pleco's own order is mostly alphabetical:

- A word goes earlier the more other words in the export have it in their example sentences. A word
  of one character counts only where the pinyin has it on its own, so 经 doesn't count in 经济.
- Of words used as much, those with more examples of their own come first, then Pleco's order.
- It uses no list of common words, and is a guess: a rare word can still come early. An export
  without definitions stays in Pleco's order.

### Words

- **Meaning:** the senses of the first part of speech in Pleco's definition, up to about 80
  characters.
- **Notes:** the whole definition, laid out with its parts of speech, senses and examples. If you
  edit the notes, you see it as text in a block that starts with ` ```pleco `. Write your own notes
  above or below the block.
- **Other form:** the traditional or simplified form is on the card too, if it differs.
- **Example sentences:** those in the definition that have the word in them. Their characters are as
  Pleco has them. The word is in bold, and so is its meaning in the translation, if the translation
  has it, also in another form: "The price has **soared**" for "soar".
- **No definition:** the word is imported without a meaning, for you to fill in. The app names these
  words before you import.

### Cards

A new word has one card turned on:

- **Chinese ➔ English** if you have reviewed the word in Pleco, or if it has no meaning or no
  example sentence.
- **Otherwise** the usual one: English ➔ Chinese for verbs and adjectives, and Chinese ➔ English for
  the rest.

You can change this in the word's editor (see [Directions](../features/cards.md#directions)).

### Progress

With the XML, a card you reviewed in Pleco keeps its last review, when it is due, how hard it is,
and how often you got it wrong. This goes to the word's Chinese ➔ English card.

If you review a card in the app, it keeps the app's progress from then on. Reviews made in Pleco
later are taken only for cards that you haven't reviewed in the app since.

## Importing again

Import a later export the same way. Lessons without changes are skipped, and the others are updated.

- **Words stay in the lessons they are in**, also in folders imported before common words came first.
  Cards new to a category go in its last lesson, then in new ones. To get the new order, delete the
  folder and import again: your progress in the app goes with it, and only Pleco's comes back.
- **A word you deleted** from a lesson can come back in the last lesson of its category.
- **Your cards** stay as you turned them on or off. One exception: a new English ➔ Chinese card that
  has no meaning or sentence to show is turned off, if the word has another card on.
- **Regrouped folders:** words are updated where they are now, and new ones go in the lesson
  *Added*.
- **After an update of the app**, lessons can be offered again, if the app now reads them better.

## Cantonese

<a id="pleco-cantonese"></a>A Pleco card can have a Cantonese reading beside its pinyin. Pleco
exports it as Jyutping, even if it shows Yale.

- **If Language is Cantonese**, only cards with a Cantonese reading are imported, and the app says
  how many are left out. The words have their pinyin too.
- **If Language is Mandarin**, the reading is the word's Jyutping. To be asked for it, turn on a
  [reading card](reading-cards.md).

Some things to know:

- **Cards without the reading:** *Enable Cantonese*, in Pleco's *Language* settings, adds it only to
  cards you make afterwards.
- **Progress** counts reviews in Mandarin too, since Pleco doesn't say which language a card was
  reviewed in.
- **Examples** are often in standard Chinese, not Cantonese.
- **If Pleco changes its XML**, the app may not find the readings. A Mandarin import still works
  then, but a Cantonese one leaves the cards out.

## The text format

The text file has one card on each line: the word, a tab, its pinyin, a tab, and its definition. A
line that starts with `//` is the category of the cards below it.

```text
// HSK 3.0 (2026)/Level 1
学生[學生]	xue2sheng5	noun student
看见[看見]	kan4//jian5	verb see
```

- **The traditional form** is in brackets after the word.
- **Pinyin** can have tone numbers or tone marks. A Cantonese reading follows it in braces:
  `xue2sheng5{hok6 saang1}`.
- **Optional:** the traditional form, the pinyin and the definition.
- **Skipped:** English to Chinese cards, which have only a word and a definition.
