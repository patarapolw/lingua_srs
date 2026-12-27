# Lesson text in Markdown

## Markdown frontmatter

Markdown imports must have YAML frontmatter containing a `vocabulary:` key, or no frontmatter and a
`## Vocabulary` section (see [Vocabulary sections](vocabulary-sections.md)). The key can be empty,
and the Markdown body is optional. The first heading supplies the lesson title unless a name is
supplied separately:

```markdown
---
target: es
vocabulary:
---

# Lesson 1: Example title

Lesson notes go here.
```

Frontmatter-only Markdown imports the same as equivalent plain YAML. The body is kept for reading
from the lesson list and can be edited and saved at any time.

A `## Vocabulary` section in the body is left out when the lesson is imported, from that heading to
the next `## ` heading, a `<!-- /Vocabulary -->` line, or the end of the file: the words are in the
frontmatter, and the app lists them under **View Vocabulary**. The section and closing comment are
not stored, so the reader does not show them and an export does not write them back. If it is the
only section after the title, the lesson has no Markdown content. Other headings, such as
`## Vocabulary list` or `### Vocabulary`, are not filtered.

To keep a footer without adding a heading to the page or table of contents, put the closing comment
on its own line:

```markdown
## Vocabulary
Preview words here.
<!-- /Vocabulary -->

Footer text here.
```

## Tags and HTML in the reader

The reader renders `<AudioButton src="...">` and `<TTS>...</TTS>` controls, and `<YouTube id="...">`
embeds (also `list`, `src` or `start` attributes). `<TTS>` text is spoken in the lesson's language,
region included (`zh-TW`), or in the tag's `lang` (`<TTS lang="ja">こんにちは</TTS>`), which VitePress
reads too. A locale prefix in the text (`<TTS>ja:こんにちは</TTS>`) speaks it in that locale instead,
before either; VitePress would read the prefix aloud, so `lang` suits a lesson written for both.
`<Spoiler>...</Spoiler>` is blurred until hovered on desktop or tapped on touch devices. Markdown
inside a spoiler is rendered: `<Spoiler>my **brother**</Spoiler>`. Lessons written with the older
`<span class="spoiler">...</span>` still work the same. Scripts and event attributes
(`onclick="..."`), and capitalised tags the reader does not know (`<VocabQuiz />`), are left out.

The reader shows the lesson as a web page, so HTML in the Markdown is rendered by the browser engine
of the device, not by the app: `<ins>`, `<u>`, `<mark>`, `<sup>`, `<sub>`, `<del>`, `<s>`, `<em>`,
`<strong>`, `<br>` (also inside a table cell), `<div>`, `<ul>`, `<table>`, `<img>` and the rest work
as they do on the web. Markdown works inside a block once a blank line separates it from the HTML
tag, as on GitHub. Styles are the reader's own, and `<style>`, `<script>` and `<iframe>` are
removed.

A `<details>` block folds part of a lesson away until its `<summary>` is tapped. Markdown works
inside it, headings included; `<details open>` starts unfolded, and a block can sit inside another:

```html
<details>
<summary>Examples</summary>

- 저는 **학생**이에요
- 저는 **선생님**이에요

</details>
```

The reader shows the whole lesson as one page, so long lessons scroll smoothly, and the text can be
selected across sections. The comments `<!-- chunk -->`, `<!-- chunk:start -->` and
`<!-- chunk:end -->`, which earlier versions used to cut a lesson into pieces, are no longer needed;
they render as nothing, like any HTML comment.

## YouTube videos

A YouTube video shows its thumbnail and title; tap it to start the embedded player.

To start a video partway through, give `start` a time: `<YouTube id="..." start="1:30" />`. It takes
seconds (`90`), minutes and seconds (`1:30`, `1:02:03` with hours) or YouTube's own `1m30s`. A `src`
link that already has a time (`https://youtu.be/...?t=90`) starts there too; `start` wins when both
are given. The thumbnail shows the time (*From 1:30*), and **Open on YouTube at 1:30** opens the
video there.

If the video cannot play, use **Open on YouTube** to open the video or playlist outside the player.
On Android and iOS, rotating an active player to landscape opens it fullscreen; rotating back to
portrait returns it to the lesson.

## Links between lessons and to sections

Link to another lesson, or to a section, by its name in double brackets. The link reads as what it
names, so the source stays readable as plain text:

```markdown
See [[Lesson 1]] for the vocabulary.
The past tense is in [[Unit 2::Lesson 1#Past tense]].
Review [[#Greetings]] before you start.
[[Lesson 1#Past tense|the past-tense table]]
```

- **`[[Lesson 1]]`** opens the lesson titled *Lesson 1*. When two lessons share a title, add folders
  in front with `::` (`[[Unit 2::Lesson 1]]`), the same way lesson names are written; otherwise the
  one nearest in the folder tree to the lesson with the link opens. Case does not matter.
- **`#Heading`** after a lesson name opens that lesson at the heading. On its own (`[[#Greetings]]`)
  it scrolls to the heading in the same lesson. Write the heading's text as it reads; case and
  punctuation do not matter, so `[[#Hello, World!]]` and `[[#hello-world]]` find the same heading.
- **`|label`** sets the text shown. Without it, the link shows its target, with `›` between parts:
  `Unit 2 › Lesson 1 › Past tense`.
- Plain Markdown links to a heading in the same lesson work too: `[greetings](#greetings)` or
  `[greetings](<#Greetings>)`.

A link to a lesson or heading that does not exist says so when tapped. Brackets inside code
(`` `[[...]]` ``) are left as they are.

### Links to `.md` files

A lesson folder can also be written and previewed outside the app (see
[Editing lessons outside the app](outside-the-app.md)), and the same links work in both. Links
between lesson files, the way VitePress, Obsidian, VS Code and GitHub write them, open the lesson
they point to:

```markdown
[Lesson 1](../unit-2/lesson-1.md#past-tense)
[Lesson 1](../unit-2/lesson-1#past-tense)
[Unit 2](../unit-2/)
[Intro](/intro.md)
```

- **Forms:** a link may name the file (`lesson-1.md`), the page VitePress makes of it
  (`lesson-1.html`, or `lesson-1` with no extension), or a folder (`unit-2/`), which opens its
  `index.md`. Links to other files, such as `worksheet.pdf`, and links with a scheme (`https:`) are
  left alone.
- **Virtual path:** every lesson has one, made of folders and a file name.
  - A lesson imported from a folder or ZIP keeps the names of its file and folders as they were on
    disk (`/unit-2/past_tense/lesson-1.md`), while the app shows the folders renamed (*Unit 2 › Past
    Tense*).
  - Any other lesson uses its app folders and its title (`/Unit 2/Lesson 1.md`), with characters a
    file name cannot hold (`/`, `:`, `?`, …) made `_`.
  - When you move a lesson to another folder, its virtual folder follows the app folders.
- **Seeing it:** the lesson's Markdown editor (**Edit Markdown** in the reader) shows its virtual
  path, and its link button copies a Markdown link to the lesson to paste into another one.
- **Following a link:** it starts from the folder of the lesson it is in. `..` goes up a folder, and
  a leading `/` starts at the top: the folder that was picked, or the ZIP's top level, which is the
  same place as in the VitePress preview when you pick the folder VitePress serves. Folder and file
  names compare ignoring case and punctuation, so `unit-2/lesson-1` also finds a lesson in the
  folder *Unit 2*. If no lesson is at that path, for example when only part of a course was
  imported, the nearest lesson with that file name or title opens.
- **Korean names** are kept as whole syllables. macOS can store a name such as `한국어` as separate
  jamo, which looks the same but would not match, so the app composes it when the lesson is
  imported, loaded or synced.
- **Export** writes each lesson to its virtual path, so links still work after exporting and
  importing again.
- **Older lessons:** a lesson imported before file and folder names were kept takes them the next
  time you import its folder or ZIP, even if its file has not changed and is skipped. It takes them
  when the file is the only lesson in that app folder it matches by name; until then it uses its
  title and app folders. Virtual paths follow the real files: there is nothing to rename by hand.
- **Editor vs app:** `[[...]]` links are understood by the app, and by Obsidian for file names, but
  not by VitePress, VS Code or GitHub. In files you also preview there, use links like the ones
  above. Heading ids in braces (`{#past-polite}`, below) work in the app and in VitePress.

### Heading ids and repeated headings

When a heading's text repeats, its anchor gets `-1`, `-2`, … in order, as on GitHub: under
`## Present` and `## Past`, two `### Polite` headings are `#polite` and `#polite-1`. To give a
heading an anchor of its own, end it with an id in braces, as in markdown-it-attrs:

```markdown
## Past

### Polite {#past-polite}
```

`{#past-polite}` is not shown, and `[[#past-polite|polite past]]` or `[polite past](#past-polite)`
links to that heading (from another lesson, `[[Lesson 1#past-polite]]`). Classes and other
attributes (`{#id .note lang=ko}`) are allowed and ignored. A link looks for a heading with that id
or anchor first, then for one with that text, then for one with the same letters and digits, so an
anchor copied from another tool (VitePress writes `1. Intro` as `#_1-intro`) finds its heading too.
