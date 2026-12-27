# Documentation website

The files in `docs/` are published at <https://patarapolw.github.io/lingua_srs/> with GitHub Pages (#273). [Jekyll](https://jekyllrb.com/) builds them, with the [Just the Docs](https://just-the-docs.com/) theme for the sidebar and search. The same files are read on GitHub, so they stay plain Markdown without front matter.

## Adding or moving a page

- Give the page a title and a place in the sidebar under `defaults` in `docs/_config.yml`. `test/repo/docs_test.dart` fails for a page without one.
- The *Previous page* and *Next page* links follow the sidebar's order
  (`docs/_plugins/page_links.rb`), so a new page needs nothing for them.
- Link other pages by their file (`installing.md#on-windows`): the site turns the link into the page's address. Link files outside `docs/` by their full GitHub address, since the site doesn't have them.
- **Don't move or rename `privacy-policy.md`.** Its address is in the policy itself and in the app (*Settings → About*), and is the one to give Google Play (#269).
- **The policy describes the released apps.** What only sync does goes in its section *Sync (not released)*, and `docs_test.dart` fails when it is described elsewhere. When sync is released, move that section into the rest of the policy. Other pages' addresses and headings may be linked from outside too: when moving one, leave a page or line in its place that links to the new one. A page left in its place gets `nav_exclude: true` in `docs/_config.yml` (`lesson-examples.md`), and a page split into a folder keeps its old headings' anchors in its list (`lesson-format.md`, `sync.md`).
- Name the language of every code block (`sh`, `yaml`, `text` for none): without one the site shows
  it with no background or colors, and a long line makes the page scroll sideways on a phone. The
  same test checks it.
- Don't write double curly braces, or a curly brace with a percent sign: Jekyll reads them as template code, even in code blocks. The same test refuses them.
- Heading anchors are the ones GitHub makes (`docs/_plugins/heading_ids.rb`), so a link to a heading works in both places.

## Building it

With Ruby 3.3 and Bundler, in `docs/`:

```sh
bundle install
bundle exec jekyll serve    # http://127.0.0.1:4000/lingua_srs/
```

To check every link between pages, headings and images, as CI does:

```sh
bundle exec jekyll build -d ../build/site/lingua_srs
bundle exec htmlproofer ../build/site --disable-external --no-enforce-https --allow-missing-href
```

- **Not Ruby 4.0:** `commonmarker`, which renders the pages, needs an older one. CI uses 3.3.
- **On Windows**, install Ruby with its DevKit, which compiles some of the gems:
  `winget install --id RubyInstallerTeam.RubyWithDevKit.3.3`. Leave the link check to CI:
  `htmlproofer` stops there without a `libcurl.dll`, which Ruby doesn't come with.
- `jekyll serve` rebuilds a page when it changes, but reads `_config.yml`, and so the sidebar, only
  when it starts.

## Publishing it

`.github/workflows/docs.yml` builds the site and checks its links on every pull request that changes `docs/`, and publishes it from `main`. It is apart from `ci.yml`, so a change to the docs doesn't wait for the app's tests.

Set up once: in the repository's *Settings → Pages*, choose **GitHub Actions** as the source. Until then the workflow's `deploy` job fails. Then run it with *Actions → Docs website → Run workflow*.
