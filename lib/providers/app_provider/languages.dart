part of '../app_provider.dart';

/// The languages of the lessons, and the one shown.
mixin _LanguagesArea on _AppProviderState {
  List<Lesson> get lessons => _lessons;

  /// The languages being learned, as [Lesson.languageKey]s, in the order
  /// their first lessons were added.
  @override
  List<String> get languages {
    final seen = <String>{};
    return [
      for (final lesson in _lessons)
        if (seen.add(lesson.languageKey)) lesson.languageKey,
    ];
  }

  /// The language shown: lessons, pools, the study queue and Study activity
  /// are of one language at a time, so that Korean and Chinese do not mix.
  /// The one picked with [setActiveLanguage] while it still has lessons,
  /// else the first there is. Null while there are no lessons.
  @override
  String? get activeLanguage {
    final all = languages;
    if (all.isEmpty) return null;
    return all.contains(_pickedLanguage) ? _pickedLanguage : all.first;
  }

  /// The lessons of [activeLanguage]: all of them while only one language
  /// is being learned.
  @override
  List<Lesson> get activeLessons {
    final all = languages;
    if (all.length < 2) return _lessons;
    final active = all.contains(_pickedLanguage) ? _pickedLanguage : all.first;
    return [
      for (final lesson in _lessons)
        if (lesson.languageKey == active) lesson,
    ];
  }

  /// The Sentence Pool of [activeLanguage]. A pool is shared by the regions
  /// of a language, so Mainland and Taiwan Mandarin lessons have one pool,
  /// and every sentence is in exactly one: see [_sentenceLanguages].
  List<Sentence> get activeSentences {
    final active = activeLanguage;
    if (active == null || languages.length < 2) return _sentences;
    final code = Lesson.languageCodeOf(active);
    final codes = {
      for (final language in languages) Lesson.languageCodeOf(language),
    };
    if (codes.length < 2) return _sentences;
    final languageOf = _sentenceLanguages(codes);
    return [
      for (final sentence in _sentences)
        if (languageOf[sentence.id] == code) sentence,
    ];
  }

  /// The language of every sentence, as one of [codes] (language codes
  /// without a region):
  /// - that of the lessons whose words use it, the first of them if they
  ///   are of several languages;
  /// - else that of the lesson it came with;
  /// - else the language it was added to the pool in ([Sentence.language]);
  /// - else the language its script says ([LanguageSupport.detect]);
  /// - else that of the first lesson.
  @override
  Map<String, String> _sentenceLanguages(Set<String> codes) {
    final certain = _sentenceCodes();
    final fallback = Lesson.languageCodeOf(_lessons.first.languageKey);
    String? known(String? code) => codes.contains(code) ? code : null;
    return {
      for (final sentence in _sentences)
        sentence.id:
            known(certain[sentence.id]) ??
            known(LanguageSupport.detect([sentence.targetText])) ??
            fallback,
    };
  }

  /// The language of every sentence that something says it of, as a code
  /// without a region: the first three of [_sentenceLanguages], without its
  /// guesses.
  @override
  Map<String, String> _sentenceCodes() {
    final byUse = <String, String>{};
    final byLesson = <String, String>{};
    for (final lesson in _lessons) {
      // From the key, so that `cmn` is in the pool of `zh`.
      final code = Lesson.languageCodeOf(lesson.languageKey);
      byLesson[lesson.id] = code;
      for (final vocab in lesson.vocabularies) {
        for (final id in vocab.sentenceIds) {
          byUse.putIfAbsent(id, () => code);
        }
      }
    }
    return {
      for (final sentence in _sentences)
        sentence.id:
            ?byUse[sentence.id] ??
            byLesson[sentence.lessonId] ??
            sentence.language,
    };
  }

  /// Shows [language], a [Lesson.languageKey], from now on. Kept on this
  /// device only.
  Future<void> setActiveLanguage(String language) async {
    if (_pickedLanguage == language) return;
    final shown = activeLanguage;
    _pickedLanguage = language;
    if (shown != activeLanguage) notifyListeners();
    await StorageService.saveActiveLanguage(language);
  }

  /// Whether [language] stands for every lesson: while one language is
  /// being learned nothing is told apart, and counts are the totals.
  @override
  bool _isEveryLanguage(String? language) =>
      language == null || languages.length < 2;

  /// The lessons of [language]: all of them when [_isEveryLanguage].
  @override
  Iterable<Lesson> _lessonsOf(String? language) => _isEveryLanguage(language)
      ? _lessons
      : _lessons.where((lesson) => lesson.languageKey == language);

  /// The lessons in [language], whichever the switch shows, and none when
  /// it isn't being learned: for making new lessons in it.
  List<Lesson> lessonsIn(String language) {
    final key = Lesson.languageKeyOf(language);
    return _lessons.where((lesson) => lesson.languageKey == key).toList();
  }

  /// The words of [lessonsIn] a language, each once.
  List<VocabGroup> vocabGroupsIn(String language) =>
      _vocabGroupsIn(lessonsIn(language), null);

  /// The language that takes the reviews recorded without one: the one
  /// settled on while it still has lessons, else the first there is.
  @override
  String? get _restLanguage {
    final all = languages;
    if (all.isEmpty) return null;
    return all.contains(_activityRestLanguage)
        ? _activityRestLanguage
        : all.first;
  }

  Lesson? get currentLesson {
    if (_selectedLessonId == null) return null;
    try {
      return _lessons.firstWhere((l) => l.id == _selectedLessonId);
    } catch (_) {
      return null;
    }
  }
}

/// [language], saved as a [Lesson.languageKey], under the key the app uses
/// now: `zh-cn` for a plain `zh` saved before it was Mainland Mandarin,
/// `de` for a `de-at`.
String? _currentKey(String? language) =>
    language == null ? null : Lesson.languageKeyOf(language);

/// Limit sizes by language, saved by [Lesson.languageKey], under the keys
/// the app uses now ([_currentKey]). Of languages that come to one key, the
/// stricter size is kept: the smaller, where null is no limit.
Map<String, int?> _currentLimits(Map<String, int?> byLanguage) {
  final current = <String, int?>{};
  for (final entry in byLanguage.entries) {
    final key = Lesson.languageKeyOf(entry.key);
    final size = entry.value;
    if (!current.containsKey(key)) {
      current[key] = size;
    } else if (size != null) {
      final known = current[key];
      current[key] = known == null ? size : min(known, size);
    }
  }
  return current;
}

/// The reading styles [byLanguage] under the keys the language switch uses
/// now. When two are now the same, the first one is kept.
Map<String, ReadingStyle> _currentReadingStyles(
  Map<String, ReadingStyle> byLanguage,
) {
  final current = <String, ReadingStyle>{};
  for (final MapEntry(:key, :value) in byLanguage.entries) {
    if (value.isDefault) continue;
    current.putIfAbsent(Lesson.languageKeyOf(key), () => value);
  }
  return current;
}

/// [byLanguage], AI instructions by language, under the keys the app uses
/// now ([AiQuestionSuggestions.learnerKey]). Texts that come to one key are joined,
/// so none is lost.
Map<String, String> _currentInstructions(Map<String, String> byLanguage) {
  final current = <String, String>{};
  for (final entry in byLanguage.entries) {
    final text = entry.value.trim();
    if (text.isEmpty) continue;
    final key = AiQuestionSuggestions.learnerKey(entry.key);
    final known = current[key];
    current[key] = known == null || known == text ? text : '$known\n\n$text';
  }
  return current;
}

/// When a review of each language was last left, under the keys the app uses
/// now ([_currentKey]): the latest of languages that come to one key.
Map<String, DateTime> _latestByKey(Map<String, DateTime> leftAt) {
  final current = <String, DateTime>{};
  for (final entry in leftAt.entries) {
    final key = Lesson.languageKeyOf(entry.key);
    final known = current[key];
    if (known == null || entry.value.isAfter(known)) current[key] = entry.value;
  }
  return current;
}
