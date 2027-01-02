import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../languages/language_support.dart';
import '../../models/ai_discussion_message.dart';
import '../../models/lesson.dart';
import '../../models/question_offer_entry.dart';
import '../../widgets/language_selector.dart';
import '../../models/suggested_question_tap.dart';
import '../../models/typed_question.dart';
import '../../models/vocab_item.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/ai_discussion_search.dart';
import '../../services/ai/ai_question_suggestions.dart';
import '../../services/ai/deepseek_service.dart';
import '../../services/ai/entry_change_suggestions.dart';
import '../../services/ai/lesson_ai_prompt.dart';
import '../../services/ai/new_word_suggestions.dart';
import '../../services/ai/question_log.dart';
import '../../services/ai/suggested_question_taps.dart';
import '../../services/ai/suggested_vocabulary_hints.dart';
import '../../services/ai/typed_questions.dart';
import '../../services/ai/word_ai_prompt.dart';
import '../../services/day_label.dart';
import '../../services/yaml_parser_service.dart';
import '../../widgets/ai/ai_discussion_suggestion_tile.dart';
import '../../widgets/ai/ai_question_chip.dart';
import '../../widgets/emphasis_text.dart';
import '../../widgets/markdown/markdown_content.dart';
import '../../widgets/markdown/streaming_markdown.dart';
import '../../widgets/touch_scroll_over_text.dart';
import '../../widgets/unsaved_changes_scope.dart';
import 'ai_error_notice.dart';
import 'ai_settings_dialog.dart';
import 'all_questions_sheet.dart';
import 'related_ai_discussions_sheet.dart';
import '../lesson/lesson_detail_view.dart';
import '../vocab/split_update_dialog.dart';
import '../vocab/vocab_edit_dialog.dart';
import '../yaml_import_view.dart';

/// Vocabulary an AI answer offers to add: its YAML without the known words,
/// and hints for the words left in it.
typedef _VocabularyOffer = ({
  VocabularyYamlFilter filter,
  List<SuggestedVocabularyHint> hints,
});

/// What the dialog header's More menu offers.
enum _DialogMenuAction { openSource, aiSettings, delete }

class AiDiscussionDialog extends StatefulWidget {
  final String discussionId;
  final String targetWord;
  final String translation;
  final String targetLanguage;
  final String meaningLanguage;
  final String? sentenceTarget;
  final String? sentenceTranslation;

  /// What the data says about the word's kind (its part of speech and its
  /// sections), which with the word decides whether to ask about its forms,
  /// and whether the language has other questions for its kind of entry.
  final List<String> categories;
  final Lesson? lesson;

  /// The word a word chat is about, which example sentences in an answer can
  /// be added to. Null for a lesson chat, or when the word is not known.
  final VocabItem? vocab;

  /// The word or lesson this chat was about no longer exists. The chat opens
  /// read-only, and can be continued without it.
  final bool orphaned;

  /// Whether the header offers to open the word this chat is about in the
  /// word editor, or the lesson a lesson chat is about (#528). True for a
  /// chat opened from a list of saved chats (Recent Discussions, Related
  /// discussions); false where the chat was opened from its own word's
  /// editor, its own lesson or a study session, which opening would leave
  /// or open again on top of itself.
  final bool canOpenSource;

  const AiDiscussionDialog({
    super.key,
    required this.discussionId,
    required this.targetWord,
    required this.translation,
    required this.targetLanguage,
    required this.meaningLanguage,
    this.sentenceTarget,
    this.sentenceTranslation,
    this.categories = const [],
    this.lesson,
    this.vocab,
    this.orphaned = false,
    this.canOpenSource = false,
  });

  /// The label of the chip after the suggested questions that opens the list
  /// of every question (#482).
  static const moreQuestionsLabel = 'More…';

  @override
  State<AiDiscussionDialog> createState() => _AiDiscussionDialogState();
}

class _AiDiscussionDialogState extends State<AiDiscussionDialog> {
  final TextEditingController _questionController = TextEditingController();
  final FocusNode _questionFocusNode = FocusNode();
  final ScrollController _messagesController = ScrollController();
  final ExpansibleController _followUpsController = ExpansibleController();
  bool _sending = false;
  String? _error;

  /// Whether [_error] is that DeepSeek rejected the key: it is shown, with a
  /// button to enter a new one, until one is saved.
  bool _keyRejected = false;
  String _streamingAnswer = '';
  bool _wasAtBottom = true;

  /// Questions the AI suggested after the last answer. They are not saved: a
  /// reopened chat shows only the fixed ones until the next answer.
  List<String> _aiQuestions = const [];

  /// Counts the questions sent, so that suggestions for an old answer that
  /// arrive late are dropped.
  int _suggestionRound = 0;

  /// The offered question last tapped, which fills the question field, and
  /// where it came from: null for one the learner typed before. A question
  /// sent as it was tapped is not a typed one, unless it was offered as one;
  /// it is counted as a tap on its suggestion instead.
  String? _pickedQuestion;
  SuggestedQuestionSource? _pickedSource;

  /// Whether [_pickedQuestion] is one asked before in this chat, put in the
  /// field to ask again. Sent as it was, it counts neither as typed nor as a
  /// tap on a suggestion: it was counted when it was first asked.
  bool _pickedAgain = false;

  /// The chats an answer is on its way to, by id. A chat closed meanwhile
  /// still gets its answer, so one opened again waits for it instead of
  /// asking for a second.
  static final ValueNotifier<Set<String>> _answering = ValueNotifier(const {});

  /// Whether an answer is on its way to this chat, asked for here or before
  /// the chat was closed and opened again.
  bool get _awaitingAnswer =>
      _sending || _answering.value.contains(widget.discussionId);

  void _onAnsweringChanged() {
    if (mounted) setState(() {});
  }

  /// The turn of the question-offer log under way (#340): what the chips
  /// offer since the last question was sent, and what was done with them.
  /// Recorded when a question is sent or the chat closes, while
  /// [QuestionLog.enabled].
  ///
  /// The questions on the chips now, in their order, and which of them were
  /// typed before; empty while a question is being sent, and when none show.
  List<String> _offered = const [];
  Set<String> _offeredTyped = const {};

  /// [_offered] as it was when a question was last picked.
  List<String>? _offeredAtPick;

  /// How many questions the chat had when the chips were offered.
  int _offerTurn = 0;
  bool _moreOffered = false;
  int _moreOpened = 0;

  /// Where the question last picked came from: its chip's position in
  /// [_offeredAtPick], or its position in the list More… opens.
  int? _pickedChip;
  int? _pickedFromMore;

  /// Whether the follow-up panel was open at any time during the turn.
  bool _panelOpened = false;

  /// The provider, kept to record a chat closed with nothing sent, which
  /// happens in [dispose], when the context can no longer be read.
  late final AppProvider _provider;

  /// An orphaned chat is only read until the learner chooses to continue.
  late bool _readOnly = widget.orphaned;

  bool get _isLessonChat =>
      LessonAiPrompt.isLessonDiscussion(widget.discussionId);

  /// Earlier discussions about this word or related ones. Only looked up for a
  /// discussion that has no messages yet, and once, when it opens.
  List<AiDiscussionSuggestion> _earlier = const [];

  @override
  void initState() {
    super.initState();
    final provider = _provider = context.read<AppProvider>();
    if (provider.getAiDiscussion(widget.discussionId).isEmpty) {
      _earlier = provider.relatedAiDiscussions(widget.discussionId);
    }
    _answering.addListener(_onAnsweringChanged);
    _messagesController.addListener(() {
      final position = _messagesController.position;
      _wasAtBottom = position.maxScrollExtent - position.pixels < 80;
    });
    if (provider.getAiDiscussion(widget.discussionId).isNotEmpty) {
      _scrollToBottomOnOpen();
    }
  }

  /// Shows the latest message of a chat that is reopened. Messages are built
  /// lazily, so the scroll extent is only an estimate at first: jump again
  /// over a few frames until the end holds.
  void _scrollToBottomOnOpen([int attempts = 3]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_messagesController.hasClients) return;
      final position = _messagesController.position;
      if (position.pixels < position.maxScrollExtent) {
        _messagesController.jumpTo(position.maxScrollExtent);
        _wasAtBottom = true;
      }
      if (attempts > 1) _scrollToBottomOnOpen(attempts - 1);
    });
  }

  @override
  void dispose() {
    // A chat closed with chips showing and nothing sent.
    final entry = _offerEntry(QuestionOfferOutcome.closed);
    if (entry != null) unawaited(_recordOffer(_provider, entry));
    _answering.removeListener(_onAnsweringChanged);
    _questionController.dispose();
    _questionFocusNode.dispose();
    _messagesController.dispose();
    _followUpsController.dispose();
    super.dispose();
  }

  void _openEarlier(AiDiscussionSuggestion suggestion) {
    // It takes this chat's place, so it opens its word or lesson only
    // where this chat could.
    final dialog = aiDiscussionDialogFor(
      suggestion.discussion,
      canOpenSource: widget.canOpenSource,
    );
    Navigator.of(context).pushReplacement(
      DialogRoute<void>(context: context, builder: (_) => dialog),
    );
  }

  /// Opens a related discussion on top of this one, so closing it comes back
  /// to this chat.
  Future<void> _openRelated() async {
    final chosen = await showRelatedAiDiscussions(
      context,
      discussionId: widget.discussionId,
      suggestedQuery: widget.targetWord,
    );
    if (chosen == null || !mounted) return;
    await showAiDiscussion(context, chosen);
  }

  /// The More menu's item that opens the word or lesson this chat is
  /// about, on top of the chat (#528): its icon, its label and what it
  /// does. Null when [AiDiscussionDialog.canOpenSource] is false or the
  /// word or lesson is gone. Both are looked up by id in [lessons], every
  /// language's, as they are saved now: the word may have been edited,
  /// moved or deleted since the chat opened.
  ({IconData icon, String text, VoidCallback open})? _openSource(
    List<Lesson> lessons,
  ) {
    if (!widget.canOpenSource || widget.orphaned) return null;
    if (_isLessonChat) {
      final lessonId = widget.lesson?.id;
      if (lessonId == null || !lessons.any((l) => l.id == lessonId)) {
        return null;
      }
      return (
        icon: Icons.menu_book_outlined,
        text: 'Edit lesson',
        open: () => _openLesson(lessonId),
      );
    }
    final vocabId = widget.vocab?.id;
    if (vocabId == null) return null;
    for (final lesson in lessons) {
      for (final vocab in lesson.vocabularies) {
        if (vocab.id != vocabId) continue;
        return (
          icon: Icons.translate_outlined,
          text: 'Edit vocab',
          open: () => VocabEditDialog.show(context, vocab, lessonId: lesson.id),
        );
      }
    }
    return null;
  }

  /// Opens the lesson [lessonId] on top of this chat; Back returns to it.
  void _openLesson(String lessonId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LessonDetailView(lessonId: lessonId),
      ),
    );
  }

  /// What the confirmation says is about to be deleted.
  String get _deleteMessage {
    final what = _isLessonChat
        ? (widget.orphaned
              ? 'a lesson that no longer exists'
              : 'the lesson "${widget.targetWord}"')
        : (widget.orphaned
              ? 'a word that no longer exists'
              : '"${widget.targetWord}"');
    return 'The saved AI conversation about $what will be permanently deleted.';
  }

  Future<void> _deleteDiscussion() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this discussion?'),
        content: Text(_deleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await context.read<AppProvider>().deleteAiDiscussion(widget.discussionId);
      if (!mounted) return;
      // Nothing is left to read or continue about a word or lesson that is gone.
      if (widget.orphaned) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _error = null;
          _keyRejected = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Could not delete discussion: $error';
          _keyRejected = false;
        });
      }
    }
  }

  /// The vocabulary each answer offers to add to the lesson, by the answer's
  /// text: its YAML without the words already in a lesson, and the hints for
  /// the words left in it, or null for an answer without vocabulary YAML.
  /// Worked out again whenever the lessons' words change ([_knownWords]),
  /// whether they are added, edited or deleted, here or anywhere else.
  final Map<String, _VocabularyOffer?> _vocabularyOffers = {};
  int? _knownWords;

  /// Forgets [_vocabularyOffers] if the words in [lessons], or their
  /// languages, have changed since they were worked out. Called on every
  /// build of a lesson chat, which follows the provider.
  void _forgetStaleVocabularyOffers(List<Lesson> lessons) {
    var hash = lessons.length;
    for (final lesson in lessons) {
      hash = Object.hash(hash, lesson.targetLanguage);
      for (final vocab in lesson.vocabularies) {
        hash = Object.hash(hash, vocab.targetWord, vocab.translation);
      }
    }
    if (hash == _knownWords) return;
    _vocabularyOffers.clear();
    _knownWords = hash;
  }

  _VocabularyOffer? _vocabularyOffer(Lesson lesson, String content) {
    final lessons = context.read<AppProvider>().lessons;
    return _vocabularyOffers.putIfAbsent(content, () {
      final yaml = LessonAiPrompt.vocabularyYaml(content);
      if (yaml == null) return null;
      // Only words of the lesson's language: the same characters can be
      // another word in another language.
      final language = AiQuestionSuggestions.languageCode(
        lesson.targetLanguage,
      );
      final vocabularies = [
        for (final other in lessons)
          if (AiQuestionSuggestions.languageCode(other.targetLanguage) ==
              language)
            ...other.vocabularies,
      ];
      final filter = YamlParserService.withoutKnownVocabulary(
        yaml,
        [
          for (final vocab in vocabularies)
            (
              word: vocab.targetWord,
              meaning: vocab.translation,
              hanja: vocab.hanja,
              reading: vocab.reading,
            ),
        ],
        language: lesson.targetLanguage,
        meaningLanguage: lesson.aiMeaningLanguage,
      );
      return (
        filter: filter,
        hints: SuggestedVocabularyHints.forEntries(
          language: lesson.targetLanguage,
          entries: filter.keptEntries,
          known: [for (final vocab in vocabularies) vocab.targetWord],
        ),
      );
    });
  }

  /// An AI answer. In a lesson chat, an answer with vocabulary YAML in it
  /// gets a button that opens the YAML in the import screen, under the
  /// lesson's name, to edit and add to the lesson. Under the button are named
  /// the words left out because they are in a lesson or listed twice; the
  /// words kept though written like another with another meaning, which may
  /// be other words or the same one ([YamlParserService.withoutKnownVocabulary]);
  /// and the words that are another form of one the learner has or that is
  /// listed earlier ([SuggestedVocabularyHints]).
  Widget _answer(String content) {
    final markdown = MarkdownContent(content: content);
    if (widget.orphaned) return markdown;
    if (widget.vocab case final vocab?) {
      return _withNewWord(
        _withExamples(
          _withEntryChanges(markdown, vocab, content),
          vocab,
          content,
        ),
        vocab,
        content,
      );
    }
    final lesson = widget.lesson;
    if (lesson == null) return markdown;
    final found = _vocabularyOffer(lesson, content);
    if (found == null) return markdown;
    final (filter: offer, :hints) = found;
    final nothingNew = offer.kept.isEmpty && offer.removed.isNotEmpty;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        markdown,
        const SizedBox(height: 6),
        OutlinedButton.icon(
          icon: const Icon(Icons.playlist_add),
          label: Text(
            nothingNew
                ? 'Already in your lessons'
                : offer.removed.isEmpty
                ? 'Edit and add to lesson'
                : 'Edit and add ${offer.kept.length} new '
                      '${offer.kept.length == 1 ? 'word' : 'words'}',
          ),
          onPressed: nothingNew
              ? null
              : () => _addVocabulary(lesson, offer.yaml),
        ),
        if (offer.removed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Left out (already in your lessons or listed twice): '
              '${offer.removed.toSet().join(', ')}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (offer.possibleDuplicates.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Possible duplicates (same word, another meaning): '
              '${offer.possibleDuplicates.map(_describeDuplicate).join(', ')}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (hints.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Consider editing out: '
              '${SuggestedVocabularyHints.summary(hints)}',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// The word's meaning as it is saved now: a change suggested in this chat
  /// may have corrected it since the chat was opened.
  String get _translation => widget.vocab?.translation ?? widget.translation;

  /// The changes to the word suggested in each answer of a word chat, by the
  /// answer's text ([EntryChangeSuggestions.fromAnswer]).
  final Map<String, Map<String, String>> _entryChanges = {};

  /// The answers whose changes were saved, by their text.
  final Set<String> _savedEntryChanges = {};

  /// An answer in a word chat, with [child] showing it. One that suggests
  /// changes to [vocab] gets a button that opens them in [SplitUpdateDialog]. It
  /// stays once they are saved, since a word can be updated again.
  Widget _withEntryChanges(Widget child, VocabItem vocab, String content) {
    final lesson = _lessonOf(vocab);
    if (lesson == null) return child;
    final changes = EntryChangeSuggestions.usable(
      _entryChanges.putIfAbsent(
        content,
        () => EntryChangeSuggestions.fromAnswer(
          content,
          language: lesson.targetLanguage,
        ),
      ),
      vocab,
      language: lesson.targetLanguage,
    );
    if (changes.isEmpty) return child;
    final saved = _savedEntryChanges.contains(content);
    // Once saved here, what the learner made of them is not undone.
    final pending = !saved && !EntryChangeSuggestions.areSaved(changes, vocab);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        child,
        const SizedBox(height: 6),
        OutlinedButton.icon(
          icon: const Icon(Icons.edit_note),
          label: Text('Update "${vocab.targetWord}"'),
          onPressed: () =>
              _updateEntry(vocab, lesson, changes, content, fillIn: pending),
        ),
        if (saved)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Updated "${vocab.targetWord}".',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// Opens the dialog that updates [vocab], as after a split, with [changes] filled in when
  /// [fillIn] says so, and saves what the learner made of them. Nothing is
  /// changed if the learner cancels.
  Future<void> _updateEntry(
    VocabItem vocab,
    Lesson lesson,
    Map<String, String> changes,
    String content, {
    required bool fillIn,
  }) async {
    final change = await showDialog<SplitOriginalChange>(
      context: context,
      builder: (_) => SplitUpdateDialog(
        original: vocab,
        readingLabel: LanguageSupport.of(lesson.targetLanguage).readingLabel,
        language: lesson.targetLanguage,
        toNativeLabel: Lesson.directionLabelOf(lesson, toNative: true),
        toTargetLabel: Lesson.directionLabelOf(lesson, toNative: false),
        suggestion: EntryChangeSuggestions.asUpdate(changes),
        fillIn: fillIn,
      ),
    );
    if (change == null || !mounted) return;
    await context.read<AppProvider>().updateWord(
      vocab,
      meaning: change.meaning,
      reading: change.reading,
      forms: change.forms,
      details: change.details,
      ttsText: change.ttsText,
    );
    if (mounted) setState(() => _savedEntryChanges.add(content));
  }

  /// The example sentences in each answer of a word chat, by the answer's
  /// text ([WordAiPrompt.examplesYaml]).
  final Map<String, List<ExampleSentence>> _examples = {};

  /// How many sentences were added from each answer, by its text, to say so
  /// under its button.
  final Map<String, int> _addedExamples = {};

  /// An answer in a word chat. One with example sentences in YAML gets a
  /// button to choose which of them to add to [vocab]; sentences the word
  /// has already are not offered, and are named under the button.
  Widget _withExamples(Widget markdown, VocabItem vocab, String content) {
    final examples = _examples.putIfAbsent(
      content,
      () => WordAiPrompt.examplesYaml(content),
    );
    if (examples.isEmpty) return markdown;
    final provider = context.read<AppProvider>();
    final fresh = [
      for (final example in examples)
        if (!provider.hasSameExample(vocab, example.sentence)) example,
    ];
    final added = _addedExamples[content];
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        markdown,
        const SizedBox(height: 6),
        OutlinedButton.icon(
          icon: const Icon(Icons.playlist_add),
          label: Text(
            fresh.isEmpty
                ? 'Already examples of this $_entryKind'
                : 'Add ${fresh.length == 1 ? 'example' : 'examples'} '
                      'to "${vocab.targetWord}"',
          ),
          onPressed: fresh.isEmpty
              ? null
              : () => _addExamples(vocab, fresh, content),
        ),
        if (added != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Added $added ${added == 1 ? 'sentence' : 'sentences'} to '
              '"${vocab.targetWord}".',
              style: theme.textTheme.bodySmall,
            ),
          )
        else if (fresh.isNotEmpty && fresh.length < examples.length)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Left out (already an example of this $_entryKind): '
              '${examples.length - fresh.length}',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// The new word suggested in each answer of a word chat, by the answer's
  /// text ([NewWordSuggestions.fromAnswer]); null for an answer without one.
  final Map<String, NewWordSuggestion?> _newWords = {};

  /// The answers whose new word was added, by their text.
  final Set<String> _addedNewWords = {};

  /// The lesson [vocab] is in, which a new word made from it joins; null if
  /// it is in none.
  Lesson? _lessonOf(VocabItem vocab) {
    for (final lesson in context.read<AppProvider>().lessons) {
      if (lesson.vocabularies.any((other) => identical(other, vocab))) {
        return lesson;
      }
    }
    return null;
  }

  /// The ids of [vocab]'s saved examples listed to the AI, in their order,
  /// for it to pick those of a new word by number
  /// ([NewWordSuggestions.savedExamplesList]).
  List<String> _savedExampleIds(VocabItem vocab) =>
      NewWordSuggestions.savedExampleIds(
        vocab,
        context.read<AppProvider>().getSentenceById,
      );

  /// [vocab]'s saved examples as the AI reads them, with the word's marking;
  /// null when a new word could not be added from this chat, so the AI is
  /// not asked to suggest one.
  List<String>? _savedExamplesForPrompt() {
    final vocab = widget.vocab;
    if (vocab == null || _lessonOf(vocab) == null) return null;
    final provider = context.read<AppProvider>();
    return [
      for (final id in _savedExampleIds(vocab))
        vocab.targetTextFor(provider.getSentenceById(id)!),
    ];
  }

  /// An answer in a word chat, with [child] showing it. One that suggests
  /// another sense of [vocab] as a new word gets a button that opens it in
  /// the word editor, as a copy of [vocab] to edit and save in its lesson.
  Widget _withNewWord(Widget child, VocabItem vocab, String content) {
    final lesson = _lessonOf(vocab);
    if (lesson == null) return child;
    final suggestion = _newWords.containsKey(content)
        ? _newWords[content]
        : _newWords[content] = NewWordSuggestions.fromAnswer(
            content,
            targetLanguage: lesson.targetLanguage,
          );
    if (suggestion == null) return child;
    // Added in this chat, or split off before, as when it is opened again.
    final added =
        _addedNewWords.contains(content) ||
        context.read<AppProvider>().isSplitOff(vocab.id, suggestion);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        child,
        const SizedBox(height: 6),
        OutlinedButton.icon(
          icon: const Icon(Icons.call_split),
          label: Text(
            'Add "${suggestion.word}" (${suggestion.meaning}) as a new word',
          ),
          onPressed: () => _addNewWord(vocab, lesson, suggestion, content),
        ),
        if (added)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Added "${suggestion.word}" as a new word.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// Opens the word editor on the new word [suggestion] makes of [vocab], to
  /// edit and save in [lesson]. Nothing is added if the learner cancels.
  Future<void> _addNewWord(
    VocabItem vocab,
    Lesson lesson,
    NewWordSuggestion suggestion,
    String content,
  ) async {
    final word = NewWordSuggestions.newWord(
      vocab,
      suggestion,
      savedExamples: _savedExampleIds(vocab),
    );
    final saved = await VocabEditDialog.show(
      context,
      word,
      lessonId: lesson.id,
      copyOf: vocab,
      draftExamples: NewWordSuggestions.draftExamples(
        suggestion,
        targetLanguage: lesson.targetLanguage,
        meaningLanguage: lesson.meaningLanguage,
        isVerb: word.isVerb,
        lessonId: lesson.id,
      ),
      splitSuggestion: suggestion,
    );
    if (saved != true || !mounted) return;
    setState(() => _addedNewWords.add(content));
    // Offer to narrow the word of the chat, now that the sense is its own.
    final record = context.read<AppProvider>().splitInto(word.id);
    if (record != null) await offerSplitUpdate(context, record);
  }

  /// Asks which of [examples] to add to [vocab], then adds those. Nothing is
  /// added if the learner cancels.
  Future<void> _addExamples(
    VocabItem vocab,
    List<ExampleSentence> examples,
    String content,
  ) async {
    final chosen = await showDialog<List<ExampleSentence>>(
      context: context,
      builder: (_) => _ExamplePicker(
        word: vocab.targetWord,
        entryKind: _entryKind,
        examples: examples,
      ),
    );
    if (chosen == null || chosen.isEmpty || !mounted) return;
    final added = await context.read<AppProvider>().addSuggestedExamples(
      vocab,
      chosen,
    );
    if (!mounted) return;
    setState(() => _addedExamples[content] = added.length);
  }

  /// 배 "ship" (you have "pear"), or (also listed as "pear").
  static String _describeDuplicate(PossibleDuplicate duplicate) =>
      '${duplicate.word} "${duplicate.meaning}" '
      '(${duplicate.inList ? 'also listed as' : 'you have'} '
      '"${duplicate.otherMeaning}")';

  /// Opens [yaml] in the import screen under [lesson]'s name. Nothing is added
  /// until the learner imports it there, so the words can be edited first.
  void _addVocabulary(Lesson lesson, String yaml) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YamlImportView(
          initialLessonName: joinHierarchyPath([
            ...lesson.folderPath,
            lesson.displayTitle,
          ]),
          initialYaml: yaml,
          previewInitialYaml: true,
          vocabularyOnly: true,
          aiSuggested: true,
        ),
      ),
    );
  }

  /// The system prompt for the answer to [history], the saved conversation
  /// up to the question asked.
  String _systemPrompt(List<AiDiscussionMessage> history) {
    final provider = context.read<AppProvider>();
    return LessonAiPrompt.withInstructions(
      _basePrompt(firstAnswer: !history.any((m) => m.role == 'assistant')),
      provider.aiInstructions,
      languageInstructions: provider.languageAiInstructions(
        widget.targetLanguage,
      ),
      languageName: LanguageSelector.nameOf(
        AiQuestionSuggestions.learnerKey(widget.targetLanguage),
      ),
    );
  }

  String _basePrompt({required bool firstAnswer}) {
    if (widget.lesson case final lesson?) {
      return LessonAiPrompt.systemPrompt(lesson);
    }
    if (widget.orphaned) {
      return _isLessonChat
          ? OrphanedAiPrompt.forLesson(
              targetLanguage: widget.targetLanguage,
              meaningLanguage: widget.meaningLanguage,
            )
          : OrphanedAiPrompt.forWord(
              targetLanguage: widget.targetLanguage,
              meaningLanguage: widget.meaningLanguage,
            );
    }
    return WordAiPrompt.systemPrompt(
      targetLanguage: widget.targetLanguage,
      meaningLanguage: widget.meaningLanguage,
      targetWord: widget.targetWord,
      translation: _translation,
      reading: widget.vocab?.reading ?? '',
      entryInstructions: AiQuestionSuggestions.entryInstructions(
        language: widget.targetLanguage,
        word: widget.targetWord,
        categories: widget.categories,
      ),
      firstAnswer: firstAnswer,
      sentenceTarget: widget.sentenceTarget,
      sentenceTranslation: widget.sentenceTranslation,
      sentenceCount: widget.vocab?.sentenceIds.length,
      savedExamples: _savedExamplesForPrompt(),
      splitSenses: switch (widget.vocab) {
        final vocab? => context.read<AppProvider>().splitSensesOf(vocab.id),
        null => const [],
      },
      entryChanges: _entryChangesInstructions(),
    );
  }

  /// What the AI is told of the word's entry and of suggesting changes to
  /// it; null when the word could not be edited from this chat.
  String? _entryChangesInstructions() => _ofEditableWord(
    (vocab, language) =>
        EntryChangeSuggestions.instructions(vocab, language: language),
  );

  /// What [of] gives for the chat's word and its lesson's language, or null
  /// when the word is not known or in no lesson.
  T? _ofEditableWord<T>(T? Function(VocabItem vocab, String language) of) {
    final vocab = widget.vocab;
    final lesson = vocab == null ? null : _lessonOf(vocab);
    return lesson == null ? null : of(vocab!, lesson.targetLanguage);
  }

  /// The saved conversation as the AI should read it. In a word chat the
  /// newest question carries the example sentence on the card, and a reminder
  /// of the word's empty fields.
  List<AiDiscussionMessage> _history(List<AiDiscussionMessage> saved) {
    if (widget.lesson != null || widget.orphaned) return saved;
    return WordAiPrompt.withCurrentSentence(
      saved,
      sentenceTarget: widget.sentenceTarget,
      sentenceTranslation: widget.sentenceTranslation,
      entryNote: _ofEditableWord(
        (vocab, language) => EntryChangeSuggestions.reminder(
          vocab,
          language: language,
          history: saved,
        ),
      ),
    );
  }

  bool get _hasSentence => widget.sentenceTarget?.trim().isNotEmpty == true;

  bool get _isVerbOrAdjective => AiQuestionSuggestions.isVerbOrAdjective(
    language: widget.targetLanguage,
    word: widget.targetWord,
    categories: widget.categories,
  );

  /// What the chat's entry is called on screen: a word, unless the language
  /// has another name for its kind.
  String get _entryKind => AiQuestionSuggestions.entryKind(
    language: widget.targetLanguage,
    categories: widget.categories,
  );

  TypedQuestionScope get _scope => widget.lesson != null
      ? TypedQuestionScope.lesson
      : TypedQuestionScope.word;

  /// Questions the learner typed before in chats like this one and has not
  /// asked in this one, with their ids.
  Map<String, String> _typedQuestions(
    AppProvider provider,
    List<AiDiscussionMessage> messages,
  ) {
    if (widget.orphaned) return const {};
    return {
      for (final offer in TypedQuestions.offer(
        provider.typedQuestions,
        language: widget.targetLanguage,
        scope: _scope,
        subject: widget.targetWord,
        leaveOut: [
          for (final message in messages)
            if (message.role == 'user') message.content,
        ],
      ))
        offer.question: offer.id,
    };
  }

  /// Questions for a chat that has no messages yet: ones typed before, then
  /// fixed ones, those tapped most often in this language first.
  List<String> _firstQuestions(AppProvider provider, Iterable<String> typed) {
    // The questions are about a word or lesson that is not there to ask about.
    if (widget.orphaned) return const [];
    return AiQuestionSuggestions.firstQuestions(
      typed: typed,
      fixed: widget.lesson != null
          ? LessonAiPrompt.suggestedQuestions(false)
          : AiQuestionSuggestions.wordFirstQuestions(
              language: widget.targetLanguage,
              word: widget.targetWord,
              hasSentence: _hasSentence,
              verbOrAdjective: _isVerbOrAdjective,
              categories: widget.categories,
              taps: provider.suggestedQuestionTaps,
            ),
    );
  }

  /// Questions to offer after an answer: ones typed before and fixed ones,
  /// not asked yet, and the AI's suggestions once they have arrived.
  List<String> _followUpQuestions(
    List<AiDiscussionMessage> messages, {
    Iterable<String> typed = const [],
  }) {
    if (widget.orphaned) return const [];
    return AiQuestionSuggestions.followUps(
      typed: typed,
      hardcoded: widget.lesson != null
          ? LessonAiPrompt.suggestedQuestions(true)
          : AiQuestionSuggestions.wordFollowUps(
              language: widget.targetLanguage,
              word: widget.targetWord,
              hasSentence: _hasSentence,
              verbOrAdjective: _isVerbOrAdjective,
              categories: widget.categories,
            ),
      asked: [
        for (final message in messages)
          if (message.role == 'user') message.content,
      ],
      ai: _aiQuestions,
    );
  }

  /// Every question that fits this chat and was not asked in it, for the
  /// list the "More…" chip opens (#482): the ones typed before, most used
  /// first, the fixed ones, the language's own, and the AI's.
  List<OfferedQuestion> _allQuestions(AppProvider provider) {
    if (widget.orphaned) return const [];
    final asked = [
      for (final message in provider.getAiDiscussion(widget.discussionId))
        if (message.role == 'user') message.content,
    ];
    final typed = {
      for (final offer in TypedQuestions.all(
        provider.typedQuestions,
        language: widget.targetLanguage,
        scope: _scope,
        subject: widget.targetWord,
        leaveOut: asked,
      ))
        offer.question: offer.id,
    };
    final questions = AiQuestionSuggestions.allQuestions(
      typed: typed.keys,
      fixed: widget.lesson != null
          ? [
              ...LessonAiPrompt.suggestedQuestions(false),
              ...LessonAiPrompt.suggestedQuestions(true),
            ]
          : AiQuestionSuggestions.wordQuestions(
              language: widget.targetLanguage,
              word: widget.targetWord,
              hasSentence: _hasSentence,
              verbOrAdjective: _isVerbOrAdjective,
              categories: widget.categories,
              taps: provider.suggestedQuestionTaps,
            ),
      asked: asked,
      ai: _aiQuestions,
    );
    return [
      for (final question in questions)
        (question: question, typedId: typed[question]),
    ];
  }

  /// Opens the list of every question, and puts the one picked in the
  /// question field, as tapping its chip does.
  Future<void> _openAllQuestions() async {
    _moreOpened++;
    final picked = await showAllQuestions(context, questions: _allQuestions);
    if (picked == null || !mounted) return;
    // Nothing changed since it was picked, so the list is as it was shown.
    final position = _allQuestions(context.read<AppProvider>())
        .indexWhere((offered) => offered.question == picked.question);
    _selectSuggestedQuestion(
      picked.question,
      typed: picked.typedId != null,
      fromMore: position < 0 ? null : position,
    );
  }

  /// Asks the AI what the learner may want to ask next. The questions are a
  /// bonus, so a failure is not shown.
  Future<void> _loadAiQuestions({
    required int round,
    required AppProvider provider,
    required String question,
    required String answer,
  }) async {
    final language = widget.targetLanguage;
    if (!AiQuestionSuggestions.supports(language)) return;
    final isLesson = widget.lesson != null;
    try {
      final reply = await DeepSeekService.completeJson(
        apiKey: provider.deepSeekApiKey,
        maxTokens: 400,
        messages: AiQuestionSuggestions.aiRequest(
          language: language,
          subject: isLesson
              ? AiQuestionSuggestions.lessonSubject(
                  language: language,
                  title: widget.targetWord,
                )
              : AiQuestionSuggestions.wordSubject(
                  language: language,
                  word: widget.targetWord,
                  translation: _translation,
                  verbOrAdjective: _isVerbOrAdjective,
                  categories: widget.categories,
                ),
          meaningLanguage: widget.meaningLanguage,
          question: question,
          answer: answer,
          asked: [
            for (final message in provider.getAiDiscussion(widget.discussionId))
              if (message.role == 'user') message.content,
          ],
          // The other questions on screen, which the AI should not repeat.
          // Its own are not on screen yet.
          shown: _followUpQuestions(
            provider.getAiDiscussion(widget.discussionId),
            typed: _typedQuestions(
              provider,
              provider.getAiDiscussion(widget.discussionId),
            ).keys,
          ),
          categories: widget.categories,
          sentenceTarget: isLesson ? null : widget.sentenceTarget,
          sentenceTranslation: isLesson ? null : widget.sentenceTranslation,
        ),
      );
      if (!mounted || round != _suggestionRound) return;
      setState(
        () => _aiQuestions = AiQuestionSuggestions.parseAiQuestions(reply),
      );
    } catch (_) {
      // The fixed questions are shown without them.
    }
  }

  void _insertNewline() {
    final value = _questionController.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final text = value.text.replaceRange(start, end, '\n');
    _questionController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + 1),
    );
  }

  /// Where an offered [question] that the learner did not type came from:
  /// the AI, unless it is one of the fixed questions of this chat.
  SuggestedQuestionSource _sourceOf(String question) {
    final key = AiQuestionSuggestions.questionKey(question);
    bool listed(Iterable<String> questions) =>
        questions.any((q) => AiQuestionSuggestions.questionKey(q) == key);
    if (!listed(_aiQuestions)) return SuggestedQuestionSource.fixed;
    final fixed = widget.lesson != null
        ? [
            ...LessonAiPrompt.suggestedQuestions(false),
            ...LessonAiPrompt.suggestedQuestions(true),
          ]
        : [
            // All of them: which ones the tap counts put first doesn't matter.
            ...AiQuestionSuggestions.wordQuestions(
              language: widget.targetLanguage,
              word: widget.targetWord,
              hasSentence: _hasSentence,
              verbOrAdjective: _isVerbOrAdjective,
              categories: widget.categories,
            ),
            ...AiQuestionSuggestions.wordFollowUps(
              language: widget.targetLanguage,
              word: widget.targetWord,
              hasSentence: _hasSentence,
              verbOrAdjective: _isVerbOrAdjective,
              categories: widget.categories,
            ),
          ];
    return listed(fixed)
        ? SuggestedQuestionSource.fixed
        : SuggestedQuestionSource.ai;
  }

  /// Whether [text] in the question field is a question the learner typed
  /// and has not sent: not empty, and not an offered question left as it
  /// was tapped.
  bool _hasDraft(String text) {
    if (text.trim().isEmpty) return false;
    final picked = _pickedQuestion;
    return picked == null ||
        AiQuestionSuggestions.questionKey(picked) !=
            AiQuestionSuggestions.questionKey(text);
  }

  /// Puts the offered [question] in the field. [chip] is its chip's
  /// position, or [fromMore] its position in the list More… opens, for the
  /// question-offer log.
  void _selectSuggestedQuestion(
    String question, {
    bool typed = false,
    int? chip,
    int? fromMore,
  }) {
    _pickedQuestion = question;
    _pickedSource = typed ? null : _sourceOf(question);
    _pickedAgain = false;
    _offeredAtPick = _offered;
    _pickedChip = chip;
    _pickedFromMore = fromMore;
    _fillQuestion(question);
  }

  /// Puts a [question] asked before in the field, to edit or send again. The
  /// question and its answer stay in the chat.
  void _askAgain(String question) {
    _pickedQuestion = question;
    _pickedSource = null;
    _pickedAgain = true;
    _offeredAtPick = null;
    _pickedChip = null;
    _pickedFromMore = null;
    _fillQuestion(question);
  }

  void _fillQuestion(String question) {
    _questionController.value = TextEditingValue(
      text: question,
      selection: TextSelection.collapsed(offset: question.length),
    );
    _questionFocusNode.requestFocus();
  }

  KeyEventResult _handleComposerKeyEvent(FocusNode node, KeyEvent event) {
    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (event is KeyDownEvent &&
        isEnter &&
        (HardwareKeyboard.instance.isShiftPressed ||
            HardwareKeyboard.instance.isControlPressed)) {
      _insertNewline();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Whether there is a DeepSeek key to ask with; says so if not.
  bool _hasKey(AppProvider provider) {
    if (provider.deepSeekApiKey.isNotEmpty) return true;
    setState(
      () => _error = 'Add your DeepSeek API key in AI settings (More) first.',
    );
    return false;
  }

  /// Asks for the answer to [question], the chat's last message, which has
  /// none: its request failed, or the app was closed before it came. The
  /// question is saved and counted already.
  Future<void> _retry(String question) async {
    if (_awaitingAnswer) return;
    final provider = context.read<AppProvider>();
    if (!_hasKey(provider)) return;
    if (_followUpsController.isExpanded) _followUpsController.collapse();
    _startSending();
    await _requestAnswer(provider, question);
  }

  void _startSending() => setState(() {
    _sending = true;
    _error = null;
    _keyRejected = false;
    _streamingAnswer = '';
    _aiQuestions = const [];
    _suggestionRound++;
  });

  Future<void> _sendQuestion() async {
    final question = _questionController.text.trim();
    if (_sending || question.isEmpty) return;

    if (_followUpsController.isExpanded) {
      _panelOpened = true;
      _followUpsController.collapse();
    }
    FocusScope.of(context).unfocus();
    final provider = context.read<AppProvider>();
    if (!_hasKey(provider)) return;

    // A question tapped and sent as it was is the app's or the AI's, not
    // the learner's, unless it was offered as one they typed before.
    final picked = _pickedQuestion;
    final unchanged =
        picked != null &&
        AiQuestionSuggestions.questionKey(picked) ==
            AiQuestionSuggestions.questionKey(question);
    final tapped = unchanged ? _pickedSource : null;
    final again = _pickedAgain;
    final typed = tapped == null && !(again && unchanged);
    // Before the tap is counted, so the counts are those the chips showed.
    final offer = _offerEntry(switch ((picked, unchanged)) {
      (null, _) => QuestionOfferOutcome.typed,
      _ when again => QuestionOfferOutcome.typed,
      (_, false) => QuestionOfferOutcome.edited,
      _ when _pickedChip != null => QuestionOfferOutcome.chip,
      _ => QuestionOfferOutcome.sheet,
    });
    _resetOffer();
    _pickedQuestion = null;
    _pickedSource = null;
    _pickedAgain = false;

    // Before it is saved: a chat with no messages yet offered its first
    // questions, and one with an answer offered follow-ups.
    final turn = provider.getAiDiscussion(widget.discussionId).isEmpty
        ? SuggestedQuestionTurn.first
        : SuggestedQuestionTurn.followUp;

    _questionController.clear();
    _startSending();

    if (offer != null) unawaited(_recordOffer(provider, offer));

    await _requestAnswer(
      provider,
      question,
      save: () async {
        await provider.addAiDiscussionMessage(
          widget.discussionId,
          AiDiscussionMessage(role: 'user', content: question),
        );
        if (typed && !widget.orphaned) {
          try {
            await provider.recordTypedQuestion(
              question: question,
              subject: widget.targetWord,
              language: widget.targetLanguage,
              scope: _scope,
            );
          } catch (_) {
            // Offering it again later is a bonus; the answer still comes.
          }
        }
        if (tapped != null && !widget.orphaned) {
          try {
            await provider.recordSuggestedQuestionTap(
              question: question,
              subject: widget.targetWord,
              language: widget.targetLanguage,
              scope: _scope,
              source: tapped,
              turn: turn,
            );
          } catch (_) {
            // Only a count; the answer still comes.
          }
        }
      },
    );
  }

  /// Gets and saves the answer to [question], the chat's last message once
  /// [save] has saved it. On a failure the question stays without an answer,
  /// for [_retry].
  Future<void> _requestAnswer(
    AppProvider provider,
    String question, {
    Future<void> Function()? save,
  }) async {
    _answering.value = {..._answering.value, widget.discussionId};
    try {
      await save?.call();
      final saved = provider.getAiDiscussion(widget.discussionId);
      final messages = [
        AiDiscussionMessage(role: 'system', content: _systemPrompt(saved)),
        ..._history(saved),
      ];
      final answer = StringBuffer();
      var cutOff = false;
      // What came of an answer that is too long is kept: asking again would
      // most likely be cut off too.
      final chunks =
          DeepSeekService.replyStream(
            apiKey: provider.deepSeekApiKey,
            messages: messages,
          ).handleError(
            (_) => cutOff = true,
            test: (error) => error is DeepSeekTruncatedException,
          );
      await for (final chunk in chunks) {
        answer.write(chunk);
        if (mounted) {
          setState(() => _streamingAnswer = answer.toString());
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_messagesController.hasClients && _wasAtBottom) {
              _messagesController.jumpTo(
                _messagesController.position.maxScrollExtent,
              );
            }
          });
        }
      }
      await provider.addAiDiscussionMessage(
        widget.discussionId,
        AiDiscussionMessage(role: 'assistant', content: answer.toString()),
      );
      if (cutOff && mounted) {
        setState(
          () => _error = 'The answer is cut off: it reached DeepSeek\'s limit.',
        );
      }
      if (!widget.orphaned) {
        unawaited(
          _loadAiQuestions(
            round: _suggestionRound,
            provider: provider,
            question: question,
            answer: answer.toString(),
          ),
        );
      }
    } catch (error) {
      final rejected = isRejectedKey(error);
      if (error is DeepSeekException) provider.noteAiError(error);
      if (mounted) {
        setState(() {
          _keyRejected = rejected;
          _error = rejected
              ? 'DeepSeek rejected your API key. Enter a new API key to '
                    'ask again.'
              : 'Could not get an answer: $error';
        });
      }
    } finally {
      _answering.value = {..._answering.value}..remove(widget.discussionId);
      if (mounted) {
        setState(() {
          _sending = false;
          _streamingAnswer = '';
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_messagesController.hasClients && _wasAtBottom) {
            _messagesController.jumpTo(
              _messagesController.position.maxScrollExtent,
            );
          }
        });
      }
    }
  }

  /// Notes the chips [shown] on this build for the question-offer log:
  /// none while a question is being sent, or in a chat only being read.
  void _noteOffered(
    List<AiDiscussionMessage> messages,
    List<String> shown,
    Iterable<String> typed, {
    required bool hasMore,
  }) {
    if (!QuestionLog.enabled) return;
    if (_sending || _readOnly) {
      _offered = const [];
      return;
    }
    _offered = shown;
    _offeredTyped = typed.toSet();
    _offerTurn = messages.where((message) => message.role == 'user').length;
    if (hasMore && shown.isNotEmpty) _moreOffered = true;
  }

  /// Starts the next turn of the question-offer log.
  void _resetOffer() {
    _offered = const [];
    _offeredTyped = const {};
    _offeredAtPick = null;
    _moreOffered = false;
    _moreOpened = 0;
    _pickedChip = null;
    _pickedFromMore = null;
    _panelOpened = false;
  }

  /// The question-offer log's entry for the turn under way, ended with
  /// [outcome]; null when no chips were offered, or the log is off.
  QuestionOfferEntry? _offerEntry(QuestionOfferOutcome outcome) {
    if (!QuestionLog.enabled) return null;
    final shown = _offeredAtPick ?? _offered;
    if (shown.isEmpty) return null;
    final turn = _offerTurn == 0
        ? SuggestedQuestionTurn.first
        : SuggestedQuestionTurn.followUp;
    final taps = _provider.suggestedQuestionTaps;
    return QuestionOfferEntry(
      at: DateTime.now(),
      discussionId: widget.discussionId,
      turn: _offerTurn,
      language: AiQuestionSuggestions.learnerKey(widget.targetLanguage),
      scope: _scope,
      wordId: widget.vocab?.id,
      lessonId: widget.lesson?.id,
      shown: [
        for (final question in shown)
          if (_offeredTyped.contains(question))
            const OfferedChip.typed()
          else if (_sourceOf(question) == SuggestedQuestionSource.ai)
            OfferedChip.ai(question)
          else
            OfferedChip.fixed(
              template: SuggestedQuestionTaps.template(
                question: question,
                subject: widget.targetWord,
                scope: _scope,
              ),
              recent: SuggestedQuestionTaps.recentCount(
                taps,
                question: question,
                subject: widget.targetWord,
                language: widget.targetLanguage,
                scope: _scope,
                turn: turn,
              ),
            ),
      ],
      panelOpened: _offerTurn == 0
          ? null
          : _panelOpened || _followUpsController.isExpanded,
      moreOffered: _moreOffered,
      moreOpened: _moreOpened,
      chip: _pickedChip,
      morePicked: _pickedFromMore,
      outcome: outcome,
    );
  }

  /// Adds [entry] to the question-offer log. Only a log for the
  /// maintainer, so a failure is not shown.
  static Future<void> _recordOffer(
    AppProvider provider,
    QuestionOfferEntry entry,
  ) async {
    try {
      await provider.recordQuestionOffer(entry);
    } catch (_) {}
  }

  /// [message], the one at [index], under a line with its day when it is the
  /// first of that day (#660). A message saved without a time gets no line, and
  /// the next one with a time is compared with the last that had one.
  Widget _underItsDay(
    List<AiDiscussionMessage> messages,
    int index,
    Widget message,
  ) {
    final time = messages[index].createdAt;
    if (time == null) return message;
    for (var i = index - 1; i >= 0; i--) {
      final earlier = messages[i].createdAt;
      if (earlier == null) continue;
      if (isSameDay(earlier, time)) return message;
      break;
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            dayLabel(time, DateTime.now()),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        message,
      ],
    );
  }

  /// A chip for an offered [question]. One the learner typed before has the
  /// [typedId] it is kept under, and can be removed.
  /// [position] is its place among the chips, for the question-offer log.
  Widget _questionChip(String question, String? typedId, int position) =>
      AiQuestionChip(
        label: question,
        onPressed: _sending
            ? null
            : () => _selectSuggestedQuestion(
                question,
                typed: typedId != null,
                chip: position,
              ),
        onRemove: typedId == null || _sending
            ? null
            : () => context.read<AppProvider>().removeTypedQuestion(typedId),
      );

  /// The button beside a [question] asked in this chat: *Ask again*, which
  /// puts it in the field, or for one still [unanswered], *Retry*, which
  /// sends it at once. As tall as a bubble of one line, so it adds no height.
  Widget _askAgainButton(String question, {required bool unanswered}) =>
      IconButton(
        tooltip: unanswered ? 'Retry' : 'Ask again',
        onPressed: _awaitingAnswer
            ? null
            : () => unanswered ? _retry(question) : _askAgain(question),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          fixedSize: const Size.square(40),
          padding: EdgeInsets.zero,
        ),
        color: unanswered
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.onSurfaceVariant,
        iconSize: 20,
        icon: const Icon(Icons.refresh),
      );

  /// The chip after the offered questions that opens the list of every
  /// question.
  Widget _moreQuestionsChip() => AiQuestionChip(
    label: AiDiscussionDialog.moreQuestionsLabel,
    onPressed: _sending ? null : _openAllQuestions,
  );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    // Every language's lessons: to find this chat's lesson or word by id.
    final lessons = provider.lessons;
    if (widget.lesson != null) _forgetStaleVocabularyOffers(lessons);
    final openSource = _openSource(lessons);
    final messages = provider.getAiDiscussion(widget.discussionId);
    final typedQuestions = _typedQuestions(provider, messages);
    final firstQuestions = _firstQuestions(provider, typedQuestions.keys);
    final followUps = _followUpQuestions(messages, typed: typedQuestions.keys);
    final hasMoreQuestions = AiQuestionSuggestions.hasMore(
      all: [for (final offered in _allQuestions(provider)) offered.question],
      shown: messages.isEmpty ? firstQuestions : followUps,
    );
    _noteOffered(
      messages,
      messages.isEmpty ? firstQuestions : followUps,
      typedQuestions.keys,
      hasMore: hasMoreQuestions,
    );
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final double maxWidth = 640;

    final lastSaved = messages.isNotEmpty ? messages.last : null;
    final needsKey = _keyRejected && !provider.canUseAi;
    final error = _keyRejected && !needsKey ? null : _error;
    // Its request failed, or the app was closed before the answer came.
    final unanswered = lastSaved?.role == 'user' && !_awaitingAnswer;
    final showStreaming =
        _sending &&
        _streamingAnswer.isNotEmpty &&
        !(lastSaved?.role == 'assistant' &&
            lastSaved?.content == _streamingAnswer);

    final dialog = Dialog(
      insetPadding: EdgeInsets.zero,
      alignment: Alignment.bottomCenter,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: height * 0.9,
        ),
        child: SizedBox(
          width: width < maxWidth ? width : maxWidth,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ask AI', style: theme.textTheme.titleLarge),
                          Text(
                            _translation.trim().isEmpty
                                ? widget.targetWord
                                : '${widget.targetWord} — $_translation',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    // A lesson chat is about no single word to relate, and a word
                    // that is gone has nothing to relate by.
                    if (!_isLessonChat && !widget.orphaned)
                      IconButton(
                        tooltip: 'Related discussions',
                        onPressed: _sending ? null : _openRelated,
                        icon: const Icon(Icons.manage_search),
                      ),
                    // Opening the chat's word or lesson (#528) comes first.
                    // AI settings are here so a chat
                    // opened during a review can change them without
                    // leaving it. Deleting is rare and
                    // permanent, so it lives in the menu too, and only once
                    // there is something to delete.
                    PopupMenuButton<_DialogMenuAction>(
                      tooltip: 'More',
                      enabled: !_sending,
                      onSelected: (action) {
                        switch (action) {
                          case _DialogMenuAction.openSource:
                            openSource?.open();
                          case _DialogMenuAction.aiSettings:
                            AiSettingsDialog.show(
                              context,
                              language: widget.targetLanguage,
                            );
                          case _DialogMenuAction.delete:
                            _deleteDiscussion();
                        }
                      },
                      itemBuilder: (_) => [
                        if (openSource != null)
                          PopupMenuItem(
                            value: _DialogMenuAction.openSource,
                            child: _MenuItemLabel(
                              icon: openSource.icon,
                              text: openSource.text,
                            ),
                          ),
                        const PopupMenuItem(
                          value: _DialogMenuAction.aiSettings,
                          child: _MenuItemLabel(
                            icon: Icons.tune,
                            text: 'AI settings',
                          ),
                        ),
                        if (messages.isNotEmpty)
                          const PopupMenuItem(
                            value: _DialogMenuAction.delete,
                            child: _MenuItemLabel(
                              icon: Icons.delete_outline,
                              text: 'Delete discussion',
                            ),
                          ),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Close',
                      // maybePop, so a typed question is asked about.
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (widget.sentenceTarget?.isNotEmpty == true)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8, bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: EmphasisText(
                      widget.sentenceTarget!,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                Expanded(
                  child: messages.isEmpty
                      ? Center(
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                Text(
                                  widget.lesson != null
                                      ? 'Ask a question about this lesson.'
                                      : 'Ask a question about this $_entryKind or sentence.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                if (_earlier.isNotEmpty) ...[
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Earlier discussions',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  for (final suggestion in _earlier)
                                    AiDiscussionSuggestionTile(
                                      suggestion: suggestion,
                                      onTap: _sending
                                          ? null
                                          : () => _openEarlier(suggestion),
                                    ),
                                  const SizedBox(height: 12),
                                ],
                                if (firstQuestions.isNotEmpty) ...[
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Try asking',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    width: double.infinity,
                                    child: Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final (position, question)
                                            in firstQuestions.indexed)
                                          _questionChip(
                                            question,
                                            typedQuestions[question],
                                            position,
                                          ),
                                        if (hasMoreQuestions)
                                          _moreQuestionsChip(),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _messagesController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: messages.length + (showStreaming ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (showStreaming && index == messages.length) {
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 500,
                                  ),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: StreamingMarkdown(
                                    content: _streamingAnswer,
                                  ),
                                ),
                              );
                            }
                            final message = messages[index];
                            final isUser = message.role == 'user';
                            final bubble = Container(
                              constraints: const BoxConstraints(maxWidth: 500),
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isUser
                                    ? theme.colorScheme.primaryContainer
                                    : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: isUser
                                  ? TouchScrollOverText(
                                      child: SelectableText(message.content),
                                    )
                                  : _answer(message.content),
                            );
                            if (!isUser || _readOnly) {
                              return _underItsDay(
                                messages,
                                index,
                                Align(
                                  alignment: isUser
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: bubble,
                                ),
                              );
                            }
                            return _underItsDay(
                              messages,
                              index,
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _askAgainButton(
                                    message.content,
                                    unanswered:
                                        unanswered &&
                                        index == messages.length - 1,
                                  ),
                                  Flexible(child: bubble),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                if (messages.isNotEmpty && followUps.isNotEmpty)
                  ExpansionTile(
                    controller: _followUpsController,
                    title: Text(
                      'Suggested next questions',
                      style: theme.textTheme.labelMedium,
                    ),
                    tilePadding: EdgeInsets.zero,
                    expandedAlignment: Alignment.centerLeft,
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    visualDensity: VisualDensity.compact,
                    initiallyExpanded: height > 1000,
                    // Opened, or closed after it was open: its chips were seen.
                    onExpansionChanged: (_) => _panelOpened = true,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final (position, question)
                                in followUps.indexed)
                              _questionChip(
                                question,
                                typedQuestions[question],
                                position,
                              ),
                            if (hasMoreQuestions) _moreQuestionsChip(),
                          ],
                        ),
                      ),
                    ],
                  ),
                SizedBox(
                  height: 2,
                  child: _awaitingAnswer
                      ? const LinearProgressIndicator(minHeight: 2)
                      : null,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                if (needsKey)
                  EnterApiKeyButton(language: widget.targetLanguage)
                else if (unanswered && !_readOnly)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'No answer yet. Tap '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              Icons.refresh,
                              size: 16,
                              color: theme.colorScheme.error,
                              semanticLabel: 'Retry',
                            ),
                          ),
                          const TextSpan(text: ' to try again.'),
                        ],
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 10),
                if (_readOnly)
                  _OrphanedNotice(
                    isLesson: _isLessonChat,
                    onContinue: () => setState(() => _readOnly = false),
                  )
                else ...[
                  if (widget.orphaned)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        _isLessonChat
                            ? 'The AI cannot see the deleted lesson, so it only has this conversation to go on.'
                            : 'The AI cannot see the deleted word, so it only has this conversation to go on.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Focus(
                          onKeyEvent: _handleComposerKeyEvent,
                          child: TextField(
                            controller: _questionController,
                            focusNode: _questionFocusNode,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.send,
                            decoration: InputDecoration(
                              hintText: widget.orphaned
                                  ? 'Ask a follow-up…'
                                  : widget.lesson != null
                                  ? 'Ask about this lesson…'
                                  : 'Ask about the ${_entryKind == 'word' ? 'vocabulary' : _entryKind} or sentence…',
                            ),
                            onSubmitted: (_) => _sendQuestion(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Send question',
                        onPressed: _sending ? null : _sendQuestion,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Enter to send · Shift/Ctrl+Enter for a new line',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    // A question typed and not sent is lost on closing: ask first (#280).
    // A suggestion tapped and sent as it was is not a draft.
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _questionController,
      builder: (context, value, child) => UnsavedChangesScope(
        hasChanges: _hasDraft(value.text),
        title: 'Discard your question?',
        message: 'The question you typed hasn\'t been sent.',
        child: child!,
      ),
      child: dialog,
    );
  }
}

/// The Ask AI dialog for a saved discussion. When its word or lesson is gone
/// it opens read-only. [canOpenSource] is
/// [AiDiscussionDialog.canOpenSource].
AiDiscussionDialog aiDiscussionDialogFor(
  AiDiscussionSummary discussion, {
  bool canOpenSource = false,
}) {
  return AiDiscussionDialog(
    discussionId: discussion.id,
    targetWord: discussion.title,
    translation: discussion.vocab?.translation ?? '',
    // A chat keeps no language of its own: with its lesson gone, its word's
    // script tells it, else it is unknown (#296).
    targetLanguage:
        discussion.lesson?.targetLanguage ??
        YamlParserService.scriptLanguage([discussion.title]) ??
        '',
    meaningLanguage: discussion.lesson?.aiMeaningLanguage ?? 'en',
    sentenceTarget: discussion.sentence?.targetText,
    sentenceTranslation: discussion.sentence?.translationText,
    categories: discussion.vocab?.categoryLabels ?? const [],
    lesson: discussion.isLesson ? discussion.lesson : null,
    vocab: discussion.isLesson ? null : discussion.vocab,
    orphaned: discussion.isOrphaned,
    canOpenSource: canOpenSource,
  );
}

/// Opens a saved discussion picked from a list of them (Recent Discussions,
/// Related discussions), so it offers to open its word or lesson (#528).
Future<void> showAiDiscussion(
  BuildContext context,
  AiDiscussionSummary discussion,
) async {
  final dialog = aiDiscussionDialogFor(discussion, canOpenSource: true);
  await showDialog<void>(context: context, builder: (_) => dialog);
}

/// Shown instead of the message box while a chat about a word or lesson that is
/// gone is only being read.
/// An icon and a label in the dialog header's More menu.
class _MenuItemLabel extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MenuItemLabel({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon),
      const SizedBox(width: 12),
      Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
    ],
  );
}

class _OrphanedNotice extends StatelessWidget {
  const _OrphanedNotice({required this.isLesson, required this.onContinue});

  final bool isLesson;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final what = isLesson ? 'lesson' : 'word';
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This $what no longer exists, so this chat is read-only. You can still search for it or delete it.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: onContinue,
                child: Text('Continue without the $what'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lists the example sentences an AI answer suggests for [word], each with a
/// checkbox, all ticked to start with. Closes with the ticked ones, or null
/// when cancelled.
class _ExamplePicker extends StatefulWidget {
  const _ExamplePicker({
    required this.word,
    required this.entryKind,
    required this.examples,
  });

  final String word;

  /// What [word] is called ([AiQuestionSuggestions.entryKind]).
  final String entryKind;
  final List<ExampleSentence> examples;

  @override
  State<_ExamplePicker> createState() => _ExamplePickerState();
}

class _ExamplePickerState extends State<_ExamplePicker> {
  late final List<bool> _ticked = List.filled(widget.examples.length, true);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = _ticked.where((ticked) => ticked).length;
    return AlertDialog(
      title: Text('Add examples to "${widget.word}"'),
      content: SizedBox(
        width: 480,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              'Suggested by AI: check each sentence and its translation. '
              'You can edit them later in the ${widget.entryKind}\'s editor.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < widget.examples.length; i++)
              CheckboxListTile(
                value: _ticked[i],
                onChanged: (value) =>
                    setState(() => _ticked[i] = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: EmphasisText(widget.examples[i].emphasis.target),
                subtitle: widget.examples[i].emphasis.translation.isEmpty
                    ? null
                    : EmphasisText(widget.examples[i].emphasis.translation),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: count == 0
              ? null
              : () => Navigator.pop(context, [
                  for (var i = 0; i < widget.examples.length; i++)
                    if (_ticked[i]) widget.examples[i],
                ]),
          child: Text(count == 1 ? 'Add 1 sentence' : 'Add $count sentences'),
        ),
      ],
    );
  }
}
