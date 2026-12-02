# Architecture

Overview of the source layout. Lesson file syntax lives in [lesson-format.md](lesson-format.md).

```
lingua_srs/
├── worker/                            # Cloudflare Worker (D1) for sync; see sync.md
├── assets/demo/                       # Sample lessons the web demo starts with; see web-demo.md
├── web/                               # Web build (the demo): index.html, manifest and icons
├── tool/install_dart_sdk.sh           # Dart SDK alone, for `dart format` without Flutter (AGENTS.md)
├── lib/
│   ├── main.dart                      # App entry point, MultiProvider, adaptive theming
│   ├── languages/
│   │   ├── language_support.dart      # What each language does differently (script, forms, reading key), looked up by code; neutral defaults
│   │   ├── chinese/
│   │   │   └── chinese_support.dart   # Chinese: pinyin readings, Simplified and Traditional forms
│   │   ├── english/
│   │   │   └── english_text_search.dart # English full-text search over vocabulary meanings
│   │   ├── japanese/
│   │   │   └── japanese_support.dart  # Japanese: kana readings, kanji of words written in kana
│   │   └── korean/
│   │       ├── korean_support.dart    # Korean: Hanja forms, `-다` stems, the pronunciation line
│   │       ├── hangul_text.dart       # Composes Korean jamo (macOS NFD names) into syllables
│   │       ├── korean_text_search.dart # Korean stemming for search: particles, endings, irregular verbs
│   │       ├── korean_pronunciation_service.dart # Revised Romanization and IPA from how Korean sounds
│   │       └── pronunciation_line.dart # Optional romanization and IPA lines under Korean text
│   ├── models/
│   │   ├── lesson.dart                # Lesson model with language pair and stats
│   │   ├── vocab_item.dart            # Vocab model with POS, notes, toggles
│   │   ├── sentence.dart              # Sentence model with cloze deletion generator
│   │   ├── srs_card.dart              # SRS state (SM-2 intervals, reps, due date)
│   │   ├── shared_vocab.dart          # Details and SRS cards shared by every word with the same id
│   │   ├── saved_time.dart            # Saves times in UTC, reads them back as local times
│   │   ├── vocab_merge_record.dart    # Vocab groups, merge records and undo snapshots
│   │   ├── ai_discussion_message.dart # Saved AI discussion messages
│   │   └── typed_question.dart        # A question typed in an AI chat, to offer again
│   ├── providers/
│   │   ├── app_provider.dart          # AppProvider: state management; startup, saving, and the area mixins below
│   │   ├── app_provider_state.dart    # The state the areas share, and members one area calls on another
│   │   ├── app_provider_languages.dart # The languages of the lessons, and the one shown
│   │   ├── app_provider_activity.dart # Reviews and new cards per day and language; the 24-hour limits
│   │   ├── app_provider_settings.dart # Autoplay, AI, pronunciation lines and the DeepSeek key
│   │   ├── app_provider_study.dart    # Study queues, recording and undoing reviews, a left review
│   │   ├── app_provider_sentences.dart # The Sentence Pool: lookup, upsert, links to words, upkeep
│   │   ├── app_provider_import.dart   # Importing lessons, file updates, same-named lessons
│   │   ├── app_provider_import_merge.dart # Merging an imported lesson into the saved one; reusing progress
│   │   ├── app_provider_vocab.dart    # Editing, deleting and resetting words and cards
│   │   ├── app_provider_merge.dart    # Words grouped across lessons, merging and undoing merges
│   │   ├── app_provider_lessons.dart  # Deleting, moving and renaming lessons and folders
│   │   ├── app_provider_sync.dart     # Sync: the account, running a sync, applying pulled records
│   │   ├── app_provider_ai_discussions.dart # Saved AI chats and the questions typed in them
│   │   └── app_provider_ai.dart       # AI helpers: vocabulary sections, merge and hint suggestions
│   ├── services/
│   │   ├── ai/
│   │   │   ├── deepseek_service.dart  # DeepSeek chat client for quiz discussions
│   │   │   ├── lesson_ai_prompt.dart  # Prompt, ids and suggestions for lesson AI chats
│   │   │   ├── word_ai_prompt.dart    # Prompt for word AI chats, with the current example sentence
│   │   │   ├── ai_question_suggestions.dart # Fixed and AI-suggested questions offered in AI chats, per language
│   │   │   ├── ai_discussion_search.dart # Ids, search and related-word suggestions for saved AI chats
│   │   │   ├── vocab_ai_service.dart  # AI merge suggestions and similar-meaning hints
│   │   │   ├── typed_questions.dart   # Questions typed in AI chats, kept and offered again
│   │   │   └── suggested_vocabulary_hints.dart # AI-suggested words to consider editing out: other Korean forms of a known word
│   │   ├── audio/
│   │   │   ├── audio_service.dart     # Audio playback, TTS and offline caching
│   │   │   ├── tts_text.dart          # Splits a `zh-TW:`-style locale prefix off TTS text
│   │   │   └── tts_voice.dart         # Device TTS voices: locale/region matching (3-letter codes too), the voice last used
│   │   ├── search/
│   │   │   ├── vocab_picker_search.dart # Ranks vocabulary for the merge picker; scores a typed query; finds likely duplicate pairs
│   │   │   ├── vocab_pool_search.dart # Browse, search and POS filter for the Vocab Pool
│   │   │   └── text_search.dart       # Search in any language: words by script, CJK character pairs, each language's word forms
│   │   ├── sync/
│   │   │   ├── sync_pairing.dart      # Sync account (email and password) and its `linguasrs://sync` sign-in link
│   │   │   ├── sync_client.dart       # Cloudflare Worker sync and dictionary inbox client
│   │   │   ├── sync_error_text.dart   # Plain messages for failed sync requests
│   │   │   ├── sync_account_crypto.dart # Password-derived sync keys and wrapped data key
│   │   │   ├── sync_account_service.dart # Sync account creation, confirmation, password changes and recovery codes
│   │   │   ├── sync_recovery_code.dart # Recovery code secret and its Crockford base32 form
│   │   │   ├── sync_password_policy.dart # New-account and password-change validation
│   │   │   ├── sync_records.dart      # The records that sync, built from the app's state
│   │   │   ├── sync_change_tracker.dart # Notices changed records; pending pushes and pull cursor
│   │   │   ├── sync_record_cipher.dart # Encrypts, splits, packs and decrypts records; the unlocked data key
│   │   │   ├── sync_engine.dart       # Pulls, resolves conflicts and pushes records
│   │   │   └── sync_apply.dart        # Applies pulled records to lessons, cards and the rest
│   │   ├── srs_service.dart           # SM-2 algorithm implementation
│   │   ├── new_card_quota.dart        # Daily new-card limit: refills 16 h after a batch, averages to the limit per day
│   │   ├── language_activity.dart     # Reviews by language: each language's share of a day's counts and of the 24-hour limit
│   │   ├── study_stats.dart           # Streak, right/wrong split, due forecast by hour and day, and new cards per day for Study activity
│   │   ├── card_preview.dart          # Picks the new cards a preview shows; study_view shuffles and shows them
│   │   ├── study_queue_order.dart     # Study queue order: part-of-speech interleaving, new cards mixed into reviews
│   │   ├── yaml_parser_service.dart   # Markdown/YAML lesson & sentence parser
│   │   ├── lesson_links.dart          # `[[Lesson#Heading]]` links in lesson Markdown and the lessons they name
│   │   ├── locale_names.dart          # English names of locale tags (`zh-TW` → Chinese (Taiwan))
│   │   ├── image_cache_service.dart   # Disk cache for online images in Markdown
│   │   ├── backup_service.dart        # Versioned local data backup and restore
│   │   ├── coalescing_preferences_store.dart # Windows/Linux preferences file: one background write per burst of saves
│   │   ├── indexed_db_preferences_store.dart # Web preferences in IndexedDB, past localStorage's 5 MB limit
│   │   ├── web_preferences_store.dart # Picks the IndexedDB store on the web, the stub elsewhere
│   │   ├── web_preferences_store_stub.dart # Off the web: keeps the platform's preferences store
│   │   ├── secret_storage.dart        # OS-backed secure storage for credentials
│   │   ├── clipboard_markdown.dart    # Reads the clipboard as Markdown, converting copied HTML
│   │   ├── html_to_markdown.dart      # Converts copied HTML to Markdown
│   │   ├── lesson_export_service.dart # Exports lessons and units as a ZIP of Markdown files
│   │   ├── lesson_word_match.dart     # Pairs the entries of a lesson file with the words of the lesson saved from it
│   │   ├── lesson_file_update.dart    # Writes the app's words into a lesson file's frontmatter, leaving the rest of the file
│   │   ├── vocabulary_section_move.dart # Moves a lesson's `## Vocabulary` words into its frontmatter, read by rule or by AI
│   │   ├── markdown_archive_service.dart # Reads Markdown files out of an imported ZIP
│   │   ├── lesson_markdown_store.dart # Lessons' Markdown: a file each, or a preference each on the web
│   │   ├── web_demo.dart              # The web demo: no AI or sync, sample lessons on a first visit
│   │   └── storage_service.dart       # Local persistence and debug seed data
│   ├── views/
│   │   ├── study_view.dart            # Flashcard study view with cloze & shortcuts
│   │   ├── lesson_list_view.dart      # Lessons dashboard & due queue counter
│   │   ├── lesson_reader_view.dart    # Lesson Markdown reader & editor
│   │   ├── lesson_detail_view.dart    # Vocab list, POS filters, direction toggles
│   │   ├── sentence_pool_view.dart    # Global & lesson sentence pool browser
│   │   ├── vocab_pool_view.dart       # Vocab Pool tab: all distinct words, search, POS filter
│   │   ├── yaml_import_view.dart      # File/folder import, editor, validator & preview
│   │   ├── vocab_edit_dialog.dart     # On-the-go editor for any field
│   │   ├── ai_discussion_dialog.dart  # AI-assisted quiz discussion chat
│   │   ├── ai_settings_dialog.dart    # AI key and instructions alone, opened from an AI chat's More menu
│   │   ├── recent_ai_discussions_view.dart # Recent Discussions tab, with search
│   │   ├── related_ai_discussions_sheet.dart # Related discussions panel of an AI chat
│   │   ├── activity_heatmap_view.dart # Study activity: heatmap, cards by stage, leeches
│   │   ├── similar_meanings_dialog.dart # Review AI-suggested hints for similar words
│   │   ├── similar_search_dialog.dart # Search similar English meanings to write a front hint
│   │   ├── vocab_merge_dialogs.dart   # Manual and AI merge flows, merge history and undo
│   │   ├── pairing_confirmation.dart  # Asks before a pairing link signs this device in
│   │   ├── recovery_code_dialog.dart  # Shows a new recovery code once; asks before replacing one
│   │   └── settings_dialog.dart       # Theme, autoplay, review limits, backup, AI key and sync
│   └── widgets/
│       ├── adaptive_scaffold.dart     # Responsive layout (Rail vs BottomNav)
│       ├── ai_discussion_suggestion_tile.dart # One suggested AI discussion and why
│       ├── ai_settings_fields.dart    # DeepSeek API key and custom instructions fields, for Settings and AI settings
│       ├── ai_question_chip.dart              # A suggested question to tap; a long one wraps onto more lines; a typed one can be removed
│       ├── audio_button.dart          # Audio play/stop indicator
│       ├── answer_workspace.dart      # Per-card handwriting or typed answer area
│       ├── audio_edit_fields.dart     # Audio URL (preview, use-recording checkbox) and collapsible TTS text fields for edit dialogs
│       ├── tts_language_sheet.dart    # Bottom sheet to pick the language of a `tts` prefix
│       ├── emphasis_text.dart         # Sentence text with **bold** segments, no Markdown
│       ├── emphasis_field.dart        # Sentence field: Emphasize button and Ctrl+B toggle `**` on the selection; can lock the text
│       ├── folder_picker_dialog.dart  # Pick an existing or new folder to move a lesson/folder into
│       ├── lesson_hierarchy_view.dart # Lesson folder tree with reordering
│       ├── language_selector.dart     # App bar dropdown for the language shown
│       ├── lesson_clash_dialog.dart   # Asks which of two same-named lessons in a folder is primary
│       ├── lesson_language_dialog.dart # Asks the language of imported lessons that don't say or show it
│       ├── lesson_content_view.dart   # Lesson reader: the lesson as one page in a WebView, headings and scroll memory
│       ├── lesson_html.dart           # Lesson Markdown to the HTML page, CSS and script the reader's WebView shows
│       ├── cached_markdown_image.dart # Online Markdown image shown from the disk cache
│       ├── dialog_messenger.dart      # A dialog's own snackbar messenger, so snackbars show above its barrier
│       ├── dialog_save_shortcuts.dart # Ctrl/Cmd+Enter and Ctrl/Cmd+S save an edit dialog
│       ├── markdown_content.dart      # Markdown renderer for notes and chat
│       ├── markdown_details.dart      # `<details>` blocks in Markdown: a summary that shows and hides text
│       ├── markdown_heading.dart      # Markdown headings: bold or code keeps the heading size
│       ├── markdown_inline_html.dart  # Inline HTML in Markdown: `<br>`, `<ins>`, `<mark>`, `<sup>`
│       ├── markdown_notes_field.dart  # Notes form field: Add button, rendered notes, Edit/Preview
│       ├── icon_switch.dart           # Switch flanked by icons, e.g. light and dark
│       ├── markdown_text_field.dart   # Markdown text field that converts pasted HTML
│       ├── markdown_editor.dart       # Markdown editor in a WebView textarea, with Edit/Preview and HTML paste as Markdown
│       ├── pronunciation_toggle.dart  # RR and IPA toggles in the review menu
│       ├── review_notes_editor.dart   # Review note editable from a card's back; text-focus check for shortcuts
│       ├── swipe_actions.dart         # Swipe-to-reveal action panel for list tiles
│       ├── sync_scheduler.dart        # Runs syncs at start, on resume and after edits
│       ├── vocab_forms.dart           # A word's reading and other forms (Traditional, Hanja) under it; the character zoom dialog
│       └── youtube_embed.dart         # YouTube embed for lesson Markdown
├── linux/runner/my_application.cc    # Linux entry point; a second start brings the open window forward instead of opening another copy on the same data
├── windows/runner/main.cpp           # Windows entry point; a second start brings the open window forward instead of opening another copy on the same data
├── integration_test/                  # Keychain and network checks on a real desktop build
└── test/                              # Tests in folders matching lib/; shared helpers in support/, checks on repo files in repo/
```
