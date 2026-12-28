# Documentation website

The files in `docs/` are published at <https://patarapolw.github.io/lingua_srs/> with GitHub Pages
(#273). [Jekyll](https://jekyllrb.com/) builds them, with the
[Just the Docs](https://just-the-docs.com/) theme. They are also read on GitHub, so they stay plain
Markdown without front matter.

## Adding or moving a page

`test/repo/docs_test.dart` checks the rules marked with ✓.

- **Sidebar ✓:** give a new page a title and a place under `defaults` in `docs/_config.yml`. The
  *Previous page* and *Next page* links follow that order by themselves.
- **Links to other pages** name the file (`installing.md#on-windows`). Links to files outside
  `docs/` need their full GitHub address ✓, since the site doesn't have them.
- **Code blocks ✓** name their language: `sh`, `yaml`, or `text` for none. Without one, the block
  has no colors, and a long line makes the page scroll sideways on a phone.
- **Curly braces ✓:** don't write two in a row, or one with a percent sign, even in code. Jekyll
  reads them as template code.
- **Tone colors ✓:** `<span class="tone-red">mā</span>` shows a reading in the app's color for its
  tone, from `docs/_sass/custom/custom.scss`. GitHub shows it as plain text, so name the color too.
- **Tables** on a phone show three columns; a fourth has to be scrolled to.
- **Headings** have the same anchors as on GitHub, so links to them work in both places.

### Screenshots

The pictures in `docs/images/` are of the web demo's sample lessons, taken by
`web_test/checks/demo/docs_images.mjs` at the size of a phone and of the Windows app's window. When a
screen changes, [build the demo](web-demo.md#building-and-running-it), then run in `web_test/`:

```sh
npm ci
(cd .. && tool/jmdict/fetch.sh build/web/dictionaries)
node run.mjs phone-docs-pages phone-docs-review phone-docs-reading-card phone-docs-onyomi-card \
  phone-docs-add-lessons phone-docs-kanji phone-docs-dictionary phone-docs-activity windows-dark-docs
```

`fetch.sh` downloads JMdict for the picture of its tags; it needs `dart`. The pictures are saved in
`build/web_checks/docs/`. Look at them, then make them smaller and copy them
with `pngquant --ext .png --force *.png`.

- **Not the app itself:** the check closes the demo's link to the app, draws the Windows title bar,
  and makes up the reviews in Study activity. The fonts are the demo's, not Segoe UI, and what
  Android draws, such as the status bar, isn't there.
- **What the demo lacks or words differently** can't be shown this way: *Folder* in Add Lessons on
  Windows, and *Backup and restore* and the AI settings in Settings.
- **Few pictures:** add one only where it explains more than the text. Android comes first; a Windows
  picture is for what only a wide window has.
- **On a page**, give each picture alt text ✓ and a width: `31%` for a phone, `100%` for a window.

### Moving a page

Pages and headings may be linked from outside, so leave a link to the new place:

- **A page that moved** stays as a short page with a link, with `nav_exclude: true` in
  `docs/_config.yml`, as `lesson-examples.md` does.
- **A page split into a folder** becomes a list of the new pages, with the old headings' anchors, as
  `lesson-format.md` and `sync.md` do.

Don't move the pages that the app links to (`lib/services/docs_site.dart`).

### The privacy policy

**Never move or rename `privacy-policy.md`.** Its address is in the policy and in the app, and is
the one to give Google Play (#269).

It describes the released apps. What only sync does goes in its section *Sync (not released)* ✓.
When sync is released, move that section into the rest of the policy.

## Building it

With Ruby 3.3 and Bundler, in `docs/`:

```sh
bundle install
bundle exec jekyll serve    # http://127.0.0.1:4000/lingua_srs/
```

It rebuilds a page when it changes. To see a change to `_config.yml`, such as the sidebar, start it
again.

To check every link between pages, headings and images, as CI does:

```sh
bundle exec jekyll build -d ../build/site/lingua_srs
bundle exec htmlproofer ../build/site --disable-external --no-enforce-https --allow-missing-href
```

- **Not Ruby 4.0:** `commonmarker`, which renders the pages, needs an older one.
- **On Windows**, install Ruby with its DevKit, which some of the gems need:
  `winget install --id RubyInstallerTeam.RubyWithDevKit.3.3`. Leave the link check to CI, since
  `htmlproofer` needs a `libcurl.dll` that Ruby doesn't come with.

## Publishing it

`.github/workflows/docs.yml` builds the site and checks its links on every pull request that changes
`docs/`, and publishes it from `main`. It doesn't wait for the app's tests in `ci.yml`.

To set it up once, choose **GitHub Actions** as the source in the repository's *Settings → Pages*.
Then run *Actions → Docs website → Run workflow*.
