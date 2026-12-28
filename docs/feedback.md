# Feedback and testing

LinguaSRS is a personal project, made for and used in its maintainer's own language study. Feedback from people who use it for their own study is the most helpful kind.

## What helps

- **Use it for real study** for a while, such as two weeks, with your own lessons. Scheduling only shows how it behaves after days of reviews.
- **Then send feedback** with the [feedback form](https://github.com/patarapolw/lingua_srs/issues/new?template=feedback.yml). These are the most useful:
  - **Scheduling:** cards that come back too early or too late, and how the daily limits feel.
  - **Lessons:** how easy it is to split a deck or a textbook into lessons and units.
  - **A word's details:** readings, character forms, notes and example sentences, and what's missing.
  - **The language you learn:** its readings, pronunciation and word forms ([what would help to know](your-language.md#what-would-help-to-know)).
  - **AI chats:** answers and suggested questions that help, or don't.
- **Report bugs** with the [bug report form](https://github.com/patarapolw/lingua_srs/issues/new?template=bug_report.yml). A small lesson file that shows the problem helps most.

The app is made and tested on Android; see the [README](https://github.com/patarapolw/lingua_srs/blob/main/README.md) for other platforms.

## What the app records

- **Nothing is sent to the maintainer.** The app has no analytics, no crash reporting and no usage tracking. Only the web demo counts visits, with Cloudflare Web Analytics. What does go over the internet, such as AI chats with your own DeepSeek key, is listed in the [privacy policy](privacy-policy.md).
- **On your device**, the app keeps what it needs to work: your lessons, progress and settings, your AI chats, and daily review counts for *Study activity*. It also counts taps on the suggested questions in AI chats, to offer the ones you use most first. All of this is in your backups.
- **The review log**, a record of every rating used to tune the scheduler, is kept only in debug builds and in the maintainer's own builds made with `--dart-define=REVIEW_LOG=true`. The released app doesn't record it, so scheduling data comes from the maintainer's own use.
- **The question log**, a record of the questions each AI chat offered and which one was asked, is kept the same way: only in debug builds and in builds made with `--dart-define=QUESTION_LOG=true`.

## Sharing data

Only what you choose to share, by hand: text in a form, screenshots, or a sample lesson.

- **Never share your DeepSeek API key.** It isn't in backups or exports, but check screenshots.
- **Think before attaching a backup file.** It holds every lesson, note and AI chat. A ZIP export of one lesson (*Export as ZIP* in its menu) is usually enough to show a problem.
- Leave personal details out of sample lessons and screenshots.

## What happens to feedback

Every report is read and considered. Some lead to changes, some are kept for later, and some don't fit the app; an issue may be closed as postponed rather than done. There's no schedule.
