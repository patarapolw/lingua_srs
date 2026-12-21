<!--
Thanks for contributing! The comments in this template are hidden on GitHub; you can leave or delete them.
The full rules for PRs are in AGENTS.md (Rules); the short version is below.
The description becomes the squash-merge commit message: put open questions, follow-ups and checks done after the merge in a PR comment.
A docs-only or wording-only PR keeps only ## Changes. A change to tests or web_test/ is code and keeps ## Tests.
-->

Fixes #

<!-- Or "Part of #…". One or two sentences: what was wrong or missing, and what this PR does about it. -->

## Changes

<!--
What changes for someone using the app, then notable code changes.
Mention any docs updated (docs/lesson-format.md when the lesson syntax changes).
-->

## Tests

<!--
The tests added or changed in test/ (every behaviour change or bug fix needs one), and what fails without the change.
Say whether `dart format lib test`, `flutter analyze` and `flutter test` were run here; if not, say so, and CI will run them.
Widget tests in test/ cover behaviour and layout at each size. Add a web check in web_test/ (docs/web-demo.md) only for what needs a browser (fonts, browser storage, links, timing), and name the web checks you ran.
-->

## Manual checks

<!--
Automate first (AGENTS.md, Rules): behaviour, such as what a tap does or what is saved, goes in a test in test/ (or, for what only a browser shows, a check in web_test/), named under ## Tests, not here.
A box only for what neither can show, such as how something looks on a phone, ticked before merging. With none, write "None" and which test covers what a person would have checked.
- Unticked boxes, for Android and the web version only. The person reviewing ticks them.
- Say what state to set up, what to do and what it should show, so the reviewer can use their own data or another way to get there.
- Sample lessons go in a PR comment, not here (this becomes the merge commit): each in a collapsed <details> block, title starting with the PR number.
- If the change could also affect Windows, say so in one line, without a checkbox. Leave out iOS, macOS and Linux: they aren't release targets.
- A sync check gets no checkbox here either: say in one line that it is in #330, and add it there as an unticked box linking this PR.
- A web check goes in web_test/; a box here only for what it can't check, saying it's for the web.
-->

- [ ] 
