# Importing Pleco flashcards

Pleco's flashcards come in as Mandarin or Cantonese lessons, from either of its export formats:

| | Text (`.txt`) | XML (`.xml`) |
| --- | --- | --- |
| Words, pinyin, definitions with their examples, categories | yes | yes |
| Review progress | no | yes, with **Statistics** on |
| Which dictionary entry a card is from | no | yes |
| Documented by Pleco | [yes](https://android.pleco.com/manual/310/flash.html) | no: its manual says the format will probably change |

Both make the same lessons, in either order, and are the same words: importing one after the other
updates them and keeps their progress. So import the XML when you want your progress from Pleco, and
the text otherwise.

A card's reading is read as pinyin, and the lessons are Simplified Chinese (`target: zh-CN`), or
Traditional (`target: zh-TW`) when **Language** in Add Lessons is Mandarin Chinese (Taiwan). When it
is Cantonese, the lessons are [Cantonese](#pleco-cantonese) (`target: yue`).

The file button's tooltip names Pleco whatever language you study, and while **Language** is
Mandarin or Cantonese, **Import from** beside it lists Pleco. In Pleco, export the cards as an XML
file (*Export Cards*), then pick the `.xml` file with **Pick File**. For the text, set **File
format** to *Text File*, **Text encoding** to *UTF-8* and **Character set** to *Both*, which writes
the simplified and the traditional form, and pick the `.txt` file.

Under *Include Data*, turn on **Card definitions** (your own cards' definitions, such as those from
a user dictionary), **Dictionary definitions** with **(remap if unexportable)**, **Categories** and
**Statistics** (the cards' scores, which bring their progress). Each card exports the definition of
the one dictionary entry it is linked to, and its examples are those in that definition: the other
dictionaries Pleco shows for the word are not exported.

Pleco's backup file (`.pqb`) cannot be read: most of its cards have no definition of their own.

- **Lessons.** Each Pleco category is a lesson in the folder *Pleco*, under the category's own
  folders: *HSK 3.0 (2026)/Level 1* is the lesson *Level 1* in *Pleco › HSK 3.0 (2026)*. Cards in no
  category are the lesson *Uncategorized*.
  - A category of more than 100 cards is split into lessons of 100 in a folder of its own (*Level
    7-9 (1–100)*, *Level 7-9 (101–200)*, …), in the order of the export. That is the order Pleco
    lists the category in, often by pinyin, so a part is a run of words that only share their first
    letters, and a card added to the category later can move the cards of every part after it.
    Within a part, new words whose characters you already know come first (see
    [New and due cards](../features/review.md#new-and-due-cards)).
  - A Pleco lesson has a title and words, and no text of its own, like a lesson *Regroup words*
    makes: *View Vocabulary* lists its words. A card in two categories is in both lessons, and
    shares its progress.
- **The text format.** A card a line: the word with its traditional form in brackets, a tab, its
  pinyin with tone numbers, a tab, and its definition. A line starting with `//` is the category of
  the cards under it, with `/` between levels. The traditional form, the pinyin and the definition
  can be left out, and the pinyin can have tone marks. A Cantonese reading, which Pleco writes in
  braces after the pinyin (`xue2sheng5{hok6 saang1}`), is the word's Jyutping. English to Chinese
  cards (a word, a tab and a definition) are skipped. Pleco writes the lines of a definition as one,
  and the import splits it again where a part of speech starts.

  ```text
  // HSK 3.0 (2026)/Level 1
  学生[學生]	xue2sheng5	noun student
  看见[看見]	kan4//jian5	verb see
  ```
- **The same word from both formats.** A word is the one saved from the other format when it is
  written the same, simplified and traditional, and read the same. Its meaning can differ, as when
  Pleco's dictionary has changed since.
- **Taiwan.** Imported for Taiwan, the lessons go in the folder *Pleco (Taiwan)* and their words are
  apart from those of the Mainland lessons, progress included: importing for one never changes the
  other.
- <a id="pleco-cantonese"></a>**Cantonese** (#12). A card can have a Cantonese reading beside its
  pinyin. Pleco exports it in Jyutping, even when it is set to show Yale: in the text when
  **Cantonese** is on under *Include Data*, and in the XML always. What it becomes depends on
  **Language**:
  - **Mandarin:** the word is the same as without it, with the reading in its `jyutping` field. No
    card asks for it unless you turn one on.
  - **Cantonese:** the word is the traditional headword, with the Jyutping as its reading and the
    pinyin beside it, in the folder *Pleco (Cantonese)*. It is apart from the Mandarin word,
    progress included. Cards without a Cantonese reading are left out, and the import screen says
    how many. Pleco's progress comes in too, but it doesn't say which language a card was reviewed
    in, so reviews made in Mandarin count. Examples are as Pleco has them, often standard Chinese.
  - **Getting the readings.** Turning on **Enable Cantonese** in Pleco's *Language* settings adds no
    reading to the cards you already have, only to those added afterwards.
  - **If Pleco's XML changes.** It is undocumented, and Pleco says it will probably change. A
    Cantonese reading the app doesn't recognize counts as none: Mandarin imports go on as before,
    and a Cantonese one leaves the card out.
- **Words.** The word is the simplified headword, with its pinyin in tone marks and its traditional
  form when that differs; for Taiwan it is the traditional headword, with its simplified form.
  Example sentences stay in the characters the export has them in.
  - **Meaning.** Its meaning is the senses of the first part of speech of Pleco's definition, as
    many as fit in about 80 characters, and the word goes in that part of speech's section (`nouns`,
    `verbs`, `idioms`, …; `words` for a dictionary without parts of speech).
  - **Notes.** The whole definition is in its notes, kept as text in a block that starts
    ` ```pleco ` and the word, laid out to read in the editor (each part of speech, sense and
    example on its own line, with empty lines between them), and shown formatted: each part of
    speech in bold with its labels in italics, its senses numbered, and each example under its
    sense, the word in bold and the pinyin in italics before the English. Since the notes are
    formatted when they are shown, a later version of the app that shows them better changes them
    without importing the words again. Editing the notes shows the block as it is stored; text
    outside it is shown as usual.
  - **Examples.** The example sentences in the definition become its examples, with the word in `**`
    and their English; an example without the word in it stays in the notes only.
  - Each entry has an `id` made from the Pleco dictionary entry, so it stays the same word when
    imported again.
- **Progress** (XML only). A card Pleco has reviewed brings its progress to the word's Chinese →
  English card: when it was last reviewed and when it is due (Pleco's score is the interval, in
  hundredths of a day), its ease (Pleco's difficulty), the right answers in a row since the last
  mistake, and how many times it was answered wrong.
  - The last grade decides whether the card was last answered right; Pleco writes the grades newest
    first.
  - Importing a later export takes reviews made in Pleco since, for cards not reviewed in the app
    since; a card reviewed in the app keeps its progress.
  - A card not reviewed in the app since the last import is set up again from the same export when
    it is picked again, so a version that reads the export better corrects it: versions before #426
    read the grades oldest first, took a right last answer for a wrong one when the first grade was
    wrong, and put the card back to learning with no right answers in a row and in Recent Mistakes.
- **Cards.** (The rule for a word with no meaning or no sentence is
  [every import's](../features/cards.md#directions), for new words.) A new word comes in studied in
  exactly one direction. It has the card its part of speech gives it (Chinese → English, or the
  English → Chinese cloze card for verbs and adjectives), with two changes for what the export has:
  - A word Pleco has reviewed has its Chinese → English card on, where its progress is, whatever its
    part of speech, and its English → Chinese card off.
  - A word with no meaning or no sentence to show (no example, and no sentence in the Sentence Pool
    with the word in it) has its English → Chinese card off, since its front would be Pleco's
    definition alone, and its Chinese → English card on. Once it has one, turn the cloze card on in
    the word's editor.

  Importing an export again keeps the cards you turned on and off: it turns no card on, and turns an
  English → Chinese card off only while it is new and the word keeps another card on. A word without
  any card on stays in its lesson, to read.
- **Missing meanings.** A card the export has no definition for (a user dictionary's card when *Card
  definitions* was off, say) is imported with its pinyin and an empty meaning, to fill in later. The
  import screen counts these words and names them, and each lesson's line says how many it has.
- **Regrouping.** A category's parts can be replaced by lessons sorted by the sentences you have
  seen on review cards and the characters you know, with *Regroup words…* in the folder's menu (see
  [Regroup words](../features/adding-lessons.md#units-and-folders)). A later export then updates
  each word where it is, and its new cards go into the folder's lesson *Added*, whatever the parts'
  boundaries have become.
- **Importing again.** The lessons are matched by their path, as for a ZIP. A lesson whose words and
  progress have not changed since the last import is skipped, unless a newer version of the app
  imports it differently: the lessons of an export imported before the cards were set up as above
  are offered once again. So are lessons imported while Pleco lessons had text (a note and, for a
  part, a table of its words): importing them keeps that text.
