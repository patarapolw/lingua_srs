part of '../app_provider.dart';

/// The state [AppProvider]'s areas share. Each area of the provider
/// (`app_provider/<area>.dart`) is a mixin on this class; members one
/// area calls on another are declared here, abstract.
abstract class _AppProviderState extends ChangeNotifier
    implements SyncRecordStore {
  List<Lesson> _lessons = [];

  List<Sentence> _sentences = [];

  bool _autoplayAudio = true;

  /// Whether AI features are shown. A device-only preference, not synced.
  bool _showAi = true;

  /// Whether Latin letters typed in a reading card's answer turn into kana
  /// as they are typed, where the language converts them
  /// (`LanguageSupport.readingInput`). A device-only preference, not synced
  /// or backed up: a computer with a Japanese IME may want it off, a phone
  /// on.
  bool _kanaInput = true;

  String _aiInstructions = '';

  /// The learner's AI instructions for one language each, by
  /// `Lesson.aiInstructionsKeyOf`, sent only with that language's chats.
  Map<String, String> _languageAiInstructions = {};

  /// The language picked to be shown, as a [Lesson.languageKey]. See
  /// [activeLanguage] for the one in effect.
  String? _pickedLanguage;

  /// Enabled options as `<target>_romanization` / `<target>_ipa`.
  Set<String> _pronunciationOptions = {};

  /// How each language's readings are shown, per language by
  /// `Lesson.languageKey`; one not in here has the default. Synced as one
  /// record per language.
  Map<String, ReadingStyle> _readingStyles = {};

  /// The DeepSeek key, per device. In the web demo it may be only here, not
  /// in storage: see [_apiKeyRemembered].
  String _deepSeekApiKey = '';

  /// Whether [_deepSeekApiKey] is also in this device's storage, per device.
  /// The apps always save it; the web demo only when asked to (#632).
  bool _apiKeyRemembered = false;

  SyncPairing? _syncPairing;

  bool _deepSeekKeyRejected = false;

  List<VocabMergeRecord> _mergeHistory = [];

  /// Every sense split off a word as a new word, newest first (#478). Kept
  /// per word pair; synced as one `split` record each.
  List<VocabSplitRecord> _splitHistory = [];

  // By language ([LeftReview.language]).
  final Map<String, LeftReview> _leftReviews = {};

  Map<String, DateTime> _lastReviewLeftAt = {};

  Map<String, List<AiDiscussionMessage>> _aiDiscussions = {};

  /// Questions typed in AI chats, by id, to offer again. See
  /// [TypedQuestions].
  Map<String, TypedQuestion> _typedQuestions = {};

  /// Every rating that changed a card's schedule, oldest first, in debug
  /// builds. See [ReviewLog].
  List<ReviewLogEntry> _reviewLog = [];

  /// How often each offered AI question was tapped and sent, by id. See
  /// [SuggestedQuestionTaps].
  Map<String, SuggestedQuestionTap> _suggestedQuestionTaps = {};

  bool _isLoading = true;

  String? _selectedLessonId;

  Map<String, int> _lessonHierarchyOrder = {};

  Map<String, bool> _lessonFolderExpansion = {};

  /// Test hook: HTTP client used by the AI helpers when none is passed in.
  @visibleForTesting
  http.Client? aiClient;

  /// The limits' default sizes, null for no limit. 0 is a size.
  int? _maxReviews24h = StorageService.defaultMaxReviews24h;

  int? _maxNewCards24h = StorageService.defaultMaxNewCards24h;

  /// The limits' sizes of languages that have their own, by
  /// [Lesson.languageKey]. A language without one uses [_maxReviews24h] or
  /// [_maxNewCards24h], the default. A null size is no limit.
  Map<String, int?> _languageMaxReviews24h = {};

  Map<String, int?> _languageMaxNewCards24h = {};

  /// When this device's reviews that count toward the review limit were
  /// made, in every language, for as long as [ReviewLimit.keepTimes].
  List<DateTime> _reviewTimestamps = [];

  Map<DateTime, int> _dailyReviewCounts = {};

  /// This device's reviews per day and rating. Only reviews made since
  /// ratings were counted are here, so a day's total in [_dailyReviewCounts]
  /// can be larger than the sum of its ratings.
  Map<DateTime, Map<SrsRating, int>> _dailyRatingCounts = {};

  /// This device's new cards started per day: reviews of a card that was
  /// still new. They are also in [_dailyReviewCounts].
  Map<DateTime, int> _dailyNewCardCounts = {};

  /// Other devices' activity records, pulled by sync. This device's own
  /// counts stay in [_dailyReviewCounts] and [_reviewTimestamps].
  Map<String, Map<String, dynamic>> _remoteActivity = {};

  /// This device's reviews by language, next to the totals above. Only
  /// reviews made since languages were recorded are in it.
  LanguageActivity _languageActivity = LanguageActivity();

  /// The language the reviews in no language's share belong to: those made
  /// before languages were recorded, here or on a device with an older app.
  /// Settled once, see [_settleActivityRestLanguage].
  String? _activityRestLanguage;

  /// The lesson each language, by [Lesson.languageKey], starts the new cards
  /// of the review of every lesson at ([NewCardLesson]).
  Map<String, NewCardLesson> _newCardLessons = {};

  /// The sentences review cards have shown, by the language of the card's
  /// lesson ([Lesson.languageKey]), then by sentence id (#584). Synced as one
  /// record per language and sentence.
  Map<String, Map<String, SeenSentence>> _seenSentences = {};

  bool _syncing = false;

  DateTime? _lastSyncedAt;

  String? _syncProblem;

  /// Test hooks: where a sync unlocks the data key and sends its requests.
  @visibleForTesting
  SyncAccountService? syncAccounts;

  @visibleForTesting
  http.Client Function()? syncHttpClient;

  bool _syncShouldRetry = false;

  /// Where automatic backups are saved on this platform; null where there
  /// are none. Test hook: tests put a fake folder here.
  @visibleForTesting
  BackupFolder? backupFolderAccess = BackupFolder.forPlatform();

  Future<void> _syncTracking = Future.value();

  /// Where each sentence id was in [_sentences] when the index was last
  /// built. The list changes in many places, so a lookup checks the entry
  /// it finds and rebuilds the index when it is out of date.
  Map<String, int> _sentenceIndexById = const {};

  // Identity set of [_sentences], only maintained during a batch import.
  Set<Sentence>? _importSentenceSet;

  /// While lessons are imported, [_sentenceCodes] kept up to date by
  /// [_upsertSentence]: reading every word for each sentence would make a
  /// large import slow.
  Map<String, String>? _importSentenceCodes;

  // Where the sentences merged away during one lesson import went. Two words
  // of the same file can share a sentence, and the second one's upsert replaces
  // the first's, so ids handed out earlier have to be followed.
  Map<String, String>? _mergedInto;

  /// The newest regroup, to undo (`AppProvider.lastRegroup`). Per device,
  /// in memory only: gone when the app closes.
  RegroupUndo? _lastRegroup;

  // Members one area calls on another, implemented in their areas.
  Future<void> saveState();
  Future<void> saveCards(Iterable<SrsCard> cards);

  /// On the web, loads the fonts of characters new to a Han language, such
  /// as an imported lesson's (#474); until they arrive Flutter's fallback
  /// draws them.
  void _loadNewHanFonts();
  String? get activeLanguage;
  List<Lesson> get activeLessons;
  List<VocabGroup> get vocabGroups;
  List<VocabGroup> vocabGroupsOf([Set<String>? ids]);
  List<VocabGroup> _vocabGroupsIn(Iterable<Lesson> lessons, Set<String>? ids);
  Future<VocabMergeRecord?> mergeVocab({
    required String survivorId,
    required Iterable<String> absorbedIds,
    String source,
    String reason,
  });
  Sentence _upsertSentence(
    Sentence incoming, {
    required String? language,
    Map<String, List<Sentence>>? bySignature,
  });
  Map<String, String> _sentenceCodes();
  Map<String, String> _sentenceLanguages(Set<String> codes);
  void _linkSharedVocabProgress();
  Future<void> _followVocabIdChanges(Map<VocabItem, String> before);
  bool _migrateCharacterEntries();
  Map<VocabItem, String> _currentVocabIds();
  List<String> get languages;
  String? get _restLanguage;
  Iterable<Lesson> _lessonsOf(String? language);
  bool _isEveryLanguage(String? language);
  String _followMerges(String id);
  VocabItem? _findExistingVocab(
    VocabItem imported,
    Iterable<VocabItem> candidates,
  );
  int remainingReviews24hOf(String? language);
  int remainingNewCards24hOf(String? language);
  int? maxReviews24hOf(String? language);
  int? maxNewCards24hOf(String? language);
  Sentence? getSentenceById(String id);
  bool isSplitPair(String a, String b);
  List<SplitSense> splitSensesOf(String vocabId);
  bool isSplitOff(String vocabId, NewWordSuggestion suggestion);
  ({VocabItem vocab, Lesson lesson, VocabItem newWord})? splitOriginal(
    VocabSplitRecord record,
  );
  List<Sentence> examplesSharedBy(VocabSplitRecord record);
  VocabMergeSuggestion? withoutSplitPairs(VocabMergeSuggestion suggestion);
  Sentence? getRandomSentenceForVocab(VocabItem vocab);
  bool hasSentenceForVocab(VocabItem vocab, {String? language});
  Future<void> _lookingUpSentences(Future<void> Function() lookUp);
  List<VocabItem> wordsUsingCharacter(VocabItem entry, String languageKey);
  List<VocabItem> getDuplicateFrontVocabularies(
    VocabItem vocab,
    CardDirection direction, {
    String? language,
  });
  Lesson? _lessonOfVocab(VocabItem vocab);
  bool get canUseAi;
  Future<void> _settleActivityRestLanguage();
  void _reuseVocabProgressFromIndex(
    List<VocabItem> imported,
    Map<String, VocabItem> index,
    String lessonId,
  );
  void _reuseExistingVocabProgress(List<VocabItem> imported, String lessonId);
  List<Lesson> _orderedLessons();
  Set<String> _knownPiecesOf(String? language);
  Set<String> _piecesOf(VocabItem vocab, LanguageSupport support);
  bool Function(VocabItem vocab) _inSeenSentencesOf(String? language);
  double Function(VocabItem vocab) _useOf(String language);
  Iterable<Set<String>> _sentencePiecesOf(
    VocabItem vocab,
    LanguageSupport support,
  );
  List<Sentence> getSentencesForVocab(VocabItem vocab);
  void _followSeenSentences(Map<String, String> redirect, {String? code});
  Map<String, VocabItem> _newVocabProgressIndex();
  bool _moveAiDiscussions(Set<String> absorbedIds, String survivorId);
  void _mergeImportedLesson(
    Lesson lesson,
    YamlParseResult parsed,
    Map<String, List<Sentence>>? sentenceIndex, {
    required bool edits,
  });
  void _joinAiDiscussion(String key, List<AiDiscussionMessage> messages);
  bool _dedupeSentenceLinks();
  bool _carryEmphasisTo(Sentence sentence);
  bool _canonicalizeSentencePool();
  Map<DateTime, ActivityShare> _activityDays(
    String? language, {
    DateTime? only,
  });
  ({bool lessons, bool chats}) _mergeSameVirtualPathLessons();
  Set<String> _lessonIdsInGroup(List<String> folderPath);
  List<VocabItem> _vocabInSection(Lesson lesson, List<String> sectionPath);
  List<VocabItem> _copiesOf(VocabItem vocab);
  Leftovers _leftoversOf({
    Set<String> deletedLessonIds,
    Iterable<VocabItem> deletedVocab,
  });
  Future<bool> _removeLeftovers(
    Leftovers leftovers, {
    required bool sentences,
    required bool chats,
  });
  void _keepLanguageOfSentences(Set<String> deletedLessonIds);
}

const int _maxMergeHistory = 20;

const int _maxItemsPerRequest = 150;
