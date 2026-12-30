part of '../app_provider.dart';

/// Settings: autoplay, AI, pronunciation lines and the DeepSeek key.
mixin _SettingsArea on _AppProviderState {
  List<Sentence> get sentences => _sentences;

  bool get autoplayAudio => _autoplayAudio;

  /// False when the learner turned AI features off in Settings: the
  /// Discussions tab, Ask AI and the AI buttons are hidden. The web demo
  /// has them too (#443): the browser calls DeepSeek itself, whose API
  /// allows any origin.
  bool get showAi => _showAi;

  /// The learner's own instructions added to every AI chat's system prompt.
  String get aiInstructions => _aiInstructions;

  /// The learner's own instructions added only to the AI chats of
  /// [language] (a lesson's language or a `Lesson.languageKey`), after
  /// [aiInstructions]. Mandarin's regions share theirs. Empty when there are
  /// none.
  String languageAiInstructions(String language) =>
      _languageAiInstructions[AiQuestionSuggestions.learnerKey(language)] ?? '';

  bool showRomanization(PronunciationTarget target) =>
      _pronunciationOptions.contains('${target.name}_romanization');

  bool showIpa(PronunciationTarget target) =>
      _pronunciationOptions.contains('${target.name}_ipa');

  /// Whether a card shows how a word of [language] sounds where its notes say
  /// it (`WordSound`). Per language, off by default. Korean's vocabulary IPA
  /// switch covers it there.
  bool showWordSound(String language) =>
      LanguageSupport.of(language).hasPronunciationLine
      ? showIpa(PronunciationTarget.vocabulary)
      : readingStyleOf(language).ipa;

  /// How readings in [language] (a lesson's language or a
  /// `Lesson.languageKey`) are shown.
  ReadingStyle readingStyleOf(String? language) =>
      _readingStyles[Lesson.languageKeyOf(language ?? '')] ??
      const ReadingStyle();

  String get deepSeekApiKey => _deepSeekApiKey;

  /// Whether the key is saved for the next start. False in the web demo while
  /// it is kept only until the tab closes, and without a key.
  bool get apiKeyRemembered => _apiKeyRemembered;

  /// The sync account this device is signed in to, if any.
  SyncPairing? get syncPairing => _syncPairing;

  /// False without a key, after DeepSeek rejected it (until it changes), and
  /// while AI features are turned off.
  @override
  bool get canUseAi =>
      showAi && _deepSeekApiKey.trim().isNotEmpty && !_deepSeekKeyRejected;

  /// The saved key if DeepSeek rejected it, which turned the AI helpers off
  /// ([canUseAi]), for the settings to say so; else null.
  String? get rejectedDeepSeekApiKey =>
      _deepSeekKeyRejected ? _deepSeekApiKey : null;

  List<VocabMergeRecord> get mergeHistory => List.unmodifiable(_mergeHistory);

  bool get isLoading => _isLoading;

  String? get selectedLessonId => _selectedLessonId;

  /// The review limit's size of the language shown, null for no limit.
  int? get maxReviews24h => maxReviews24hOf(activeLanguage);

  /// The new-card limit's size of the language shown, null for no limit. At
  /// 0 no new cards start.
  int? get maxNewCards24h => maxNewCards24hOf(activeLanguage);

  /// The review limit's size of [language]: its own, else the default. Null
  /// is no limit.
  @override
  int? maxReviews24hOf(String? language) =>
      _languageMaxReviews24h.containsKey(language)
      ? _languageMaxReviews24h[language]
      : _maxReviews24h;

  /// The new-card limit's size of [language]: its own, else the default.
  /// Null is no limit.
  @override
  int? maxNewCards24hOf(String? language) =>
      _languageMaxNewCards24h.containsKey(language)
      ? _languageMaxNewCards24h[language]
      : _maxNewCards24h;

  void selectLesson(String? lessonId) {
    _selectedLessonId = lessonId;
    notifyListeners();
  }

  Future<void> toggleAutoplay() async {
    _autoplayAudio = !_autoplayAudio;
    await StorageService.saveAutoplay(_autoplayAudio);
    notifyListeners();
  }

  Future<void> setAiInstructions(String value) async {
    final text = value.trim();
    if (_aiInstructions == text) return;
    _aiInstructions = text;
    await StorageService.saveAiInstructions(text);
    notifyListeners();
  }

  /// Sets the instructions of [language] ([languageAiInstructions]). Empty
  /// removes them.
  Future<void> setLanguageAiInstructions(String language, String value) async {
    final key = AiQuestionSuggestions.learnerKey(language);
    final text = value.trim();
    if ((_languageAiInstructions[key] ?? '') == text) return;
    _languageAiInstructions = {..._languageAiInstructions};
    if (text.isEmpty) {
      _languageAiInstructions.remove(key);
    } else {
      _languageAiInstructions[key] = text;
    }
    await StorageService.saveLanguageAiInstructions(_languageAiInstructions);
    notifyListeners();
  }

  /// Whether Latin letters typed in a reading card's answer turn into
  /// kana as they are typed. Kept on this device only.
  bool get kanaInput => _kanaInput;

  Future<void> setKanaInput(bool value) async {
    if (_kanaInput == value) return;
    _kanaInput = value;
    await StorageService.saveKanaInput(value);
    notifyListeners();
  }

  Future<void> setShowAi(bool value) async {
    if (_showAi == value) return;
    _showAi = value;
    await StorageService.saveShowAi(value);
    notifyListeners();
  }

  /// Shows readings in [language] in [style] from now on. Other languages
  /// keep theirs.
  Future<void> setReadingStyle(String language, ReadingStyle style) async {
    if (readingStyleOf(language) == style) return;
    final key = Lesson.languageKeyOf(language);
    _readingStyles = {..._readingStyles, key: style};
    if (style.isDefault) _readingStyles.remove(key);
    notifyListeners();
    await StorageService.saveReadingStyles(_readingStyles);
  }

  /// Shows or hides how a word of [language] sounds ([showWordSound]).
  Future<void> toggleWordSound(String language) {
    if (LanguageSupport.of(language).hasPronunciationLine) {
      return toggleIpa(PronunciationTarget.vocabulary);
    }
    final style = readingStyleOf(language);
    return setReadingStyle(language, style.copyWith(ipa: !style.ipa));
  }

  Future<void> toggleRomanization(PronunciationTarget target) =>
      _togglePronunciation('${target.name}_romanization');

  Future<void> toggleIpa(PronunciationTarget target) =>
      _togglePronunciation('${target.name}_ipa');

  Future<void> _togglePronunciation(String option) async {
    if (!_pronunciationOptions.remove(option)) {
      _pronunciationOptions.add(option);
    }
    await StorageService.savePronunciationOptions(_pronunciationOptions);
    notifyListeners();
  }

  /// Uses [apiKey] from now on; empty removes it. The apps save it in the
  /// keychain. The web demo has none, so there it is saved only with
  /// [remember]; without, a key saved before is deleted from the browser, and
  /// this one is gone once the tab closes or reloads (#632).
  Future<void> setDeepSeekApiKey(String apiKey, {bool remember = false}) async {
    final trimmedApiKey = apiKey.trim();
    final saved = !WebDemo.enabled || remember;
    await StorageService.saveDeepSeekApiKey(saved ? trimmedApiKey : '');
    _deepSeekApiKey = trimmedApiKey;
    _apiKeyRemembered = saved && trimmedApiKey.isNotEmpty;
    _deepSeekKeyRejected = false;
    notifyListeners();
  }
}
