# Previewing lessons with VitePress

[VitePress](https://vitepress.dev) can show a lesson as a page while you write it on a computer. The
app doesn't need it, and nothing has to be published. [Editing lessons outside the
app](lesson-format/outside-the-app.md) says how the two fit together.

VitePress doesn't know the tags of the app's reader. The theme in
[`vitepress-theme/`](https://github.com/patarapolw/lingua_srs/tree/main/docs/vitepress-theme) adds
them, so that the preview shows what the app shows:

| In a lesson | What it shows |
| --- | --- |
| `<AudioButton src="..." />` | A button that plays the file |
| `<TTS>안녕하세요</TTS>` | The text, and a button that speaks it, in another language with `lang="ja"` |
| `<YouTube id="..." />` | A video; also takes `list`, `src` and `start` |
| `<details>` with a `<summary>` | A block that opens when its summary is tapped, also without the theme |
| `<Spoiler>...</Spoiler>` | Text that is hidden until you tap it or point at it |
| `<VocabQuiz />`, `<Nothing />` | Nothing; the app leaves out all tags it doesn't know |

[Tags and HTML in the reader](lesson-format/markdown.md#tags-and-html-in-the-reader) says more about
them.

## Setting up

In the folder that holds your lessons (here `lessons/`):

```bash
npm add -D vitepress
mkdir -p lessons/.vitepress
cp -r path/to/lingua_srs/docs/vitepress-theme lessons/.vitepress/theme
npx vitepress dev lessons
```

VitePress loads `.vitepress/theme/index.js` by itself. If you already have a theme, copy the
`components/` folder and `lesson.css` next to it. Then add the `app.component(...)` lines and the
CSS import from
[`index.js`](https://github.com/patarapolw/lingua_srs/blob/main/docs/vitepress-theme/index.js) to
your own.

You can [import the folder](lesson-format/importing.md) as it is. The app skips `.vitepress/`,
`node_modules/` and `.git/`, and pages that [aren't
lessons](lesson-format/vocabulary-sections.md#where-a-files-words-come-from), such as an `index.md`.

The app can also [write your words
back](lesson-format/importing.md#writing-the-apps-words-back-to-the-files) to the files. The preview
doesn't change then, since VitePress doesn't show the frontmatter.

## Differences from the app

- **The `## Vocabulary` section** is shown in the preview, but the app leaves it out of the text. If
  the file has frontmatter, tags used only in the section never reach the app.
- **Close every tag:** write `<AudioButton src="..." />`. VitePress stops with an error at a tag
  left open, which the app accepts.
- **Audio paths:** a full URL plays in both. In the preview, a path that starts with `/` is a file
  in the `public/` folder.
- **Speech** uses the browser's voices. Without `lang`, the browser picks the voice by the page's
  language, and the app by the lesson's.
- **YouTube** videos show their title and picture first in the app, with **Open on YouTube**.
- **`<details>`** needs a blank line after `</summary>` and before `</details>` for its Markdown to
  work in VitePress.
- **Order:** VitePress shows lessons in the order of your sidebar, and the app by file name, with
  `lesson-10` after `lesson-9`.
- **`[[...]]` links** work only in the app. Use
  [links to `.md` files](lesson-format/markdown.md#links-to-md-files) for both.
