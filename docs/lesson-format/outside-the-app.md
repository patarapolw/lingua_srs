# Editing lessons outside the app

Lessons are plain Markdown files, so a folder of them can be written in any editor and then
imported. [VitePress](https://vitepress.dev) is used here as an editing tool: its dev server shows
each lesson as a page while you write it, and updates the page when the file is saved. The app does
not need it, and nothing has to be published; the app reads the same `.md` files, not the pages
VitePress builds.

```bash
npx vitepress dev lessons   # preview the folder `lessons` in a browser
```

- **Write** in the folder VitePress serves, then bring the lessons into the app with **Pick
  Folder**, or a ZIP of the folder on Android (see [Importing](importing.md)). Importing again after
  more edits updates the lessons in place and skips unchanged files.
- **The file is the source for the lesson text; words are edited in the app.** Importing a file
  again replaces the lesson's text with the file's, and leaves alone the words, translations and
  examples you edited in the app. The app can write those edits into the file's frontmatter, so the
  folder stays a full copy; see [Importing a file again](importing.md#importing-a-file-again).
- **Links** written as [links to `.md` files](markdown.md#links-to-md-files) open the same lesson
  and heading in the preview and in the app. A link starting with `/` does too when the folder you
  import is the one VitePress serves.
- **Headings** take `{#id}` in both (see
  [Heading ids and repeated headings](markdown.md#heading-ids-and-repeated-headings)).
- **Frontmatter** (`vocabulary:` and the rest) is read by the app only; VitePress does not show it.
- **A `## Vocabulary` section** is shown by VitePress and left out by the app (see
  [Markdown frontmatter](markdown.md#markdown-frontmatter)), so it can hold a word list for the
  preview alone.
- **App-only syntax:** `[[...]]` links and the `<!-- chunk -->` comments (no longer needed) mean
  nothing to VitePress. `<AudioButton>`, `<TTS>` and `<YouTube>` are rendered by the app's reader;
  VitePress shows them once its theme has components with those names.
  [vitepress.md](../vitepress.md) has a theme that adds them.
- **Edits made to the lesson text in the app** (**Edit Markdown**) stay in the app until you export,
  and are replaced the next time the file is imported with changes. Export writes each lesson back
  to its virtual path, so an exported ZIP unpacks over the original folder.

Obsidian, VS Code's Markdown preview and GitHub work for the same files, without VitePress's `{#id}`
headings.
