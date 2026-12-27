# Editing lessons outside the app

Lessons are plain Markdown files, so you can write a folder of them in any editor, and then import
it. [VitePress](https://vitepress.dev) can show each lesson as a page while you write it:

```bash
npx vitepress dev lessons   # preview the folder `lessons` in a browser
```

The app doesn't need VitePress, and nothing has to be published. [Previewing with
VitePress](../vitepress.md) says how to set it up. Obsidian, VS Code's Markdown preview and GitHub
show the same files too.

## Where to edit what

- **The lesson's text:** in the file. Import the folder with **Folder**, or a ZIP of it on Android.
  Import it again after more edits: lessons are updated, and unchanged files are skipped.
- **The words:** in the app. Importing again keeps your edits to them, and the app can
  [write them back](importing.md#writing-the-apps-words-back-to-the-files) to the files. See
  [Importing a file again](importing.md#importing-a-file-again).

If you edit the text in the app instead, with **Edit Markdown**, the edit is replaced the next time
you import a changed file. To keep it, export the lessons first: the ZIP has the same folders and
file names, so you can unpack it over your folder.

## What works in both

- **[Links to `.md` files](markdown.md#links-to-md-files)** open the same lesson and heading. For
  links that start with `/`, import the folder that VitePress serves.
- **[Heading ids](markdown.md#heading-ids-and-repeated-headings)** (`{#id}`) work in the app and
  VitePress, but not in the other editors.
- **`<AudioButton>`, `<TTS>` and `<YouTube>`** work in VitePress with the [theme for
  lessons](../vitepress.md).

## What works in only one

- **Frontmatter** is read by the app. VitePress doesn't show it.
- **A `## Vocabulary` section** next to frontmatter is shown by VitePress, and left out by the app.
  It can hold a word list for the preview.
- **`[[...]]` links** work in the app, but not in VitePress.
