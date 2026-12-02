part of '../app_provider.dart';

/// Settings: autoplay, AI, pronunciation lines and the DeepSeek key.
mixin _SettingsArea on _AppProviderState {
  List<Sentence> get sentences => _sentences;

  bool get autoplayAudio => _autoplayAudio;

  /// False when the learner turned AI features off in Settings: the
  /// Discussions tab, Ask AI and the AI buttons are hidden. Always false in
  /// the web demo, which has no AI features ([WebDemo]).
  bool get showAi => _showAi && !WebDemo.enabled;

  /// The learner's own instructions added to every AI chat's system prompt.
  String get aiInstructions => _aiInstructions;

  bool showRomanization(PronunciationTarget target) =>
      _pronunciationOptions.contains('${target.name}_romanization');

  bool showIpa(PronunciationTarget target) =>
      _pronunciationOptions.contains('${target.name}_ipa');

  String get deepSeekApiKey => _deepSeekApiKey;

  /// The sync account this device is signed in to, if any.
  SyncPairing? get syncPairing => _syncPairing;

  /// False without a key, after DeepSeek rejected it (until it changes), and
  /// while AI features are turned off.
  @override
  bool get canUseAi =>
      showAi && _deepSeekApiKey.trim().isNotEmpty && !_deepSeekKeyRejected;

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

  Future<void> setShowAi(bool value) async {
    if (_showAi == value) return;
    _showAi = value;
    await StorageService.saveShowAi(value);
    notifyListeners();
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

  Future<void> setDeepSeekApiKey(String apiKey) async {
    final trimmedApiKey = apiKey.trim();
    await StorageService.saveDeepSeekApiKey(trimmedApiKey);
    _deepSeekApiKey = trimmedApiKey;
    _deepSeekKeyRejected = false;
    notifyListeners();
  }
}
