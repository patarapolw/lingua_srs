# Lesson text in Markdown

## Markdown frontmatter

A lesson file is Markdown that starts with YAML frontmatter, which has a `vocabulary:` key. The
first heading is the lesson's title:

```markdown
---
target: es
vocabulary:
---

# Lesson 1: Example title

Lesson notes go here.
```

- **`vocabulary:`** can be empty, for a lesson with only text.
- **The text** is optional. Frontmatter alone works like a YAML file.
- **Without frontmatter**, the words come from a `## Vocabulary` section (see
  [Vocabulary sections](vocabulary-sections.md)).

### A Vocabulary section in the text

If the words are in the frontmatter, a `## Vocabulary` section is left out when you import the
lesson, since the app has a word list of its own. It isn't exported either. The section goes on
until the next `## ` heading or the end of the file. Other headings, such as `## Vocabulary list`,
are kept.

To end the section earlier, put a closing comment on a line of its own:

```markdown
## Vocabulary
Preview words here.
<!-- /Vocabulary -->

Footer text here.
```

## Tags and HTML in the reader

| Tag | What it does |
| --- | --- |
| `<AudioButton src="...">` | Plays a recording |
| `<TTS>...</TTS>` | Speaks its text |
| `<YouTube id="...">` | Shows a [video](#youtube-videos); also takes `list`, `src` and `start` |
| `<Spoiler>...</Spoiler>` | Hides its text until you tap it, or point at it on a computer |

- **`<TTS>`** uses the voice of the lesson's language, or of its `lang`:
  `<TTS lang="ja">こんにちは</TTS>`. In the app, a code before the text works too, as in
  `<TTS>ja:こんにちは</TTS>`, but VitePress would read it aloud.
- **`<Spoiler>`** can have Markdown in it. The older `<span class="spoiler">...</span>` still works.

### HTML

Other HTML works as on the web, such as `<u>`, `<mark>`, `<sup>`, `<br>`, `<table>` and `<img>`.
Markdown works inside a block if there is a blank line after the HTML tag.

For safety, `<style>`, `<script>`, `<iframe>` and attributes such as `onclick` are removed, and so
are tags with a capital letter that the app doesn't know, such as `<VocabQuiz />`.

### Folding a part away

`<details>` hides a part of the lesson until you tap its `<summary>`:

```html
<details>
<summary>Examples</summary>

- 저는 **학생**이에요
- 저는 **선생님**이에요

</details>
```

`<details open>` starts open. A block can have headings, and other blocks inside it.

## YouTube videos

A video shows its picture and title. Tap it to play. If it can't play, use **Open on YouTube**.

- **To start partway**, use `start`: `<YouTube id="..." start="1:30" />`. It takes seconds (`90`), a
  time (`1:30` or `1:02:03`), or `1m30s`. A link in `src` with a time in it works too; `start` comes
  first.
- **On a phone**, turn it sideways to see the video on the whole screen.

## Links between lessons and to sections

Write the name of a lesson or a heading in double brackets:

```markdown
See [[Lesson 1]] for the vocabulary.
The past tense is in [[Unit 2::Lesson 1#Past tense]].
Review [[#Greetings]] before you start.
[[Lesson 1#Past tense|the past-tense table]]
```

- **`[[Lesson 1]]`** opens the lesson with that title. If two lessons have it, the nearest one in
  the folders opens. To choose, add the folder: `[[Unit 2::Lesson 1]]`.
- **`#Heading`** goes to a heading, in that lesson or, on its own, in this one.
- **`|label`** sets the text of the link. Without it, the link shows its target, such as
  `Unit 2 › Lesson 1 › Past tense`.

Upper case doesn't matter, and in headings neither does punctuation. Markdown links to a heading in
the same lesson work too: `[greetings](#greetings)`.

If the lesson or heading doesn't exist, the app says so when you tap the link. Brackets in code are
left as they are.

### Links to `.md` files

Links between files work as well, as in VitePress, Obsidian, VS Code and GitHub:

```markdown
[Lesson 1](../unit-2/lesson-1.md#past-tense)
[Lesson 1](../unit-2/lesson-1#past-tense)
[Unit 2](../unit-2/)
[Intro](/intro.md)
```

A link can name the file (`lesson-1.md`), its page (`lesson-1.html` or `lesson-1`), or a folder
(`unit-2/`), which opens its `index.md`. Links to other files and to websites are left alone.

If you [write lessons outside the app](outside-the-app.md) too, use these links. `[[...]]` works in
the app, and in Obsidian for file names, but not in VitePress, VS Code or GitHub.

#### Where a link goes

Every lesson has a path, made of folders and a file name:

- **Imported from a folder or ZIP:** the names on disk, such as `/unit-2/past_tense/lesson-1.md`,
  even though the app shows the folders as *Unit 2 › Past Tense*.
- **Other lessons:** the folders and title in the app, such as `/Unit 2/Lesson 1.md`. Characters
  that a file name can't have become `_`.

A link starts from the folder of its own lesson. `..` goes up a folder, and `/` at the start means
the top: the folder you picked, or the top of the ZIP. Upper case and punctuation don't matter. If
no lesson is there, the nearest one with that file name or title opens.

#### Good to know

- **To see a lesson's path**, open **Edit Markdown** in the reader. The button beside it copies a
  link to the lesson.
- **If you move a lesson** to another folder in the app, its path changes with it.
- **When you export**, each lesson is written at its path, so links still work.
- **Lessons from old versions of the app** use their title until you import their folder or ZIP
  again.

### Heading ids and repeated headings

If a heading's text repeats, the second one gets `-1`, the third `-2`, and so on, as on GitHub: two
`### Polite` headings are `#polite` and `#polite-1`. To name one yourself, end it with an id in
braces:

```markdown
## Past

### Polite {#past-polite}
```

The id isn't shown. Link to it with `[[#past-polite|polite past]]` or `[polite past](#past-polite)`,
and from another lesson with `[[Lesson 1#past-polite]]`. This works in VitePress too.

- **Classes and other attributes** in the braces are ignored.
- **Links copied from another tool** also work, even if it names headings another way, such as
  `#_1-intro` for `1. Intro`.
