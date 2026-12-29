part of '../app_provider.dart';

/// Reviews and new cards per day and per language, and the 24-hour limits.
mixin _ActivityArea on _AppProviderState {
  /// Settles which language the reviews recorded without one belong to, once
  /// there are lessons: the language reviewed the most so far. For someone
  /// who studied one language before adding another, that is the first one.
  @override
  Future<void> _settleActivityRestLanguage() async {
    if (_activityRestLanguage != null || _lessons.isEmpty) return;
    final reviews = <String, int>{};
    for (final lesson in _lessons) {
      var count = 0;
      for (final vocab in lesson.vocabularies) {
        count += vocab.repetitions;
      }
      reviews[lesson.languageKey] = (reviews[lesson.languageKey] ?? 0) + count;
    }
    var most = languages.first;
    for (final language in languages) {
      if (reviews[language]! > reviews[most]!) most = language;
    }
    _activityRestLanguage = most;
    await StorageService.saveActivityRestLanguage(most);
  }

  /// Reviews per day of [language] on every device: this one's and those
  /// pulled by sync. Each day's reviews, ratings and new cards started.
  /// Only [only] when given, a day at midnight, for a caller that needs one
  /// day: starting a review needs today's, and every day takes longer (#403).
  @override
  Map<DateTime, ActivityShare> _activityDays(
    String? language, {
    DateTime? only,
  }) {
    final every = _isEveryLanguage(language);
    final takesRest = language == _restLanguage;
    final days = <DateTime, ActivityShare>{};
    void add(
      DateTime day,
      ActivityShare total,
      Map<String, ActivityShare> Function() byLanguage,
    ) {
      final share = every
          ? total
          : ActivityShare.of(
              total,
              byLanguage(),
              language!,
              takesRest: takesRest,
            );
      if (share.isEmpty) return;
      days.putIfAbsent(day, ActivityShare.new).add(share);
    }

    for (final day
        in only != null
            ? {only}
            : {
                ..._dailyReviewCounts.keys,
                ..._dailyRatingCounts.keys,
                ..._dailyNewCardCounts.keys,
              }) {
      add(
        day,
        ActivityShare(
          count: _dailyReviewCounts[day] ?? 0,
          ratings: {...?_dailyRatingCounts[day]},
          newCards: _dailyNewCardCounts[day] ?? 0,
        ),
        () => _languageActivity.sharesOn(day),
      );
    }
    for (final activity in _remoteActivity.values) {
      final day = DateTime.tryParse('${activity['day']}');
      if (day == null) continue;
      if (only != null &&
          (day.year != only.year ||
              day.month != only.month ||
              day.day != only.day)) {
        continue;
      }
      add(
        DateTime(day.year, day.month, day.day),
        ActivityShare.fromJson(activity),
        () => _remoteShares(activity),
      );
    }
    return days;
  }

  /// Reviews per day of the language shown ([activeLanguage]), on every
  /// device.
  Map<DateTime, int> get dailyReviewCounts =>
      dailyReviewCountsOf(activeLanguage);

  /// Reviews per day of [language], a [Lesson.languageKey], on every device:
  /// this one's and those pulled by sync. Null for every language.
  Map<DateTime, int> dailyReviewCountsOf(String? language) => Map.unmodifiable({
    for (final entry in _activityDays(language).entries)
      if (entry.value.count > 0) entry.key: entry.value.count,
  });

  /// Reviews per day and rating of the language shown, on every device.
  /// Reviews counted before ratings were recorded, here or on a device with
  /// an older app, are only in [dailyReviewCounts], so a day's ratings can
  /// add up to less than its total.
  Map<DateTime, Map<SrsRating, int>> get dailyRatingCounts => Map.unmodifiable({
    for (final entry in _activityDays(activeLanguage).entries)
      if (entry.value.ratings.isNotEmpty)
        entry.key: Map<SrsRating, int>.unmodifiable(entry.value.ratings),
  });

  /// New cards started per day of the language shown, on every device. Days
  /// from before this was counted, here or on a device with an older app,
  /// have none.
  Map<DateTime, int> get dailyNewCardCounts => Map.unmodifiable({
    for (final entry in _activityDays(activeLanguage).entries)
      if (entry.value.newCards > 0) entry.key: entry.value.newCards,
  });

  Map<String, List<AiDiscussionMessage>> get aiDiscussions => Map.unmodifiable(
    _aiDiscussions.map<String, List<AiDiscussionMessage>>(
      (id, messages) =>
          MapEntry(id, List<AiDiscussionMessage>.unmodifiable(messages)),
    ),
  );

  Map<String, int> get lessonHierarchyOrder =>
      Map.unmodifiable(_lessonHierarchyOrder);

  Map<String, bool> get lessonFolderExpansion =>
      Map.unmodifiable(_lessonFolderExpansion);

  /// Reviews of the language shown on every device in the last 24 hours,
  /// so studying on two devices does not double the limit.
  int get reviewsInLast24Hours => reviewsInLast24HoursOf(activeLanguage);

  /// Reviews of [language] on every device in the last 24 hours. Each
  /// language has the 24-hour limits to itself.
  int reviewsInLast24HoursOf(String? language) {
    final now = DateTime.now();
    return _reviewTimesOf(language)
        .where((time) => now.difference(time).inHours < 24)
        .length;
  }

  /// When the reviews of [language] on every device that count toward the
  /// review limit were made, in no order, for as long as they are kept
  /// ([ReviewLimit.keepTimes]).
  List<DateTime> _reviewTimesOf(String? language) {
    final now = DateTime.now();
    List<DateTime> timesIn(Object? reviews) => [
      if (reviews is List)
        for (final review in reviews)
          if (DateTime.tryParse('$review') case final time?
              when ReviewLimit.keeps(time, now))
            time,
    ];

    _reviewTimestamps.removeWhere((time) => !ReviewLimit.keeps(time, now));
    final every = _isEveryLanguage(language);
    final takesRest = language == _restLanguage;
    // What of [all] reviews is the language's, given each language's own.
    List<DateTime> share(
      List<DateTime> all,
      Map<String, List<DateTime>> byLanguage,
    ) {
      if (every) return all;
      final own = [...?byLanguage[language]];
      if (takesRest) {
        // Those no language has recorded.
        final recorded = <int, int>{};
        for (final time in byLanguage.values.expand((times) => times)) {
          final key = time.microsecondsSinceEpoch;
          recorded[key] = (recorded[key] ?? 0) + 1;
        }
        for (final time in all) {
          final key = time.microsecondsSinceEpoch;
          final left = recorded[key] ?? 0;
          if (left > 0) {
            recorded[key] = left - 1;
          } else {
            own.add(time);
          }
        }
      }
      return own;
    }

    final times = [
      ...share(_reviewTimestamps, {
        for (final entry in _languageActivity.reviewTimes.entries)
          entry.key: [
            for (final time in entry.value)
              if (ReviewLimit.keeps(time, now)) time,
          ],
      }),
    ];
    for (final activity in _remoteActivity.values) {
      final byLanguage = activity['languages'];
      // Another device may still record a language under an older key.
      final timesByLanguage = <String, List<DateTime>>{};
      if (byLanguage is Map) {
        for (final entry in byLanguage.entries) {
          if (entry.value is! Map) continue;
          timesByLanguage
              .putIfAbsent(Lesson.languageKeyOf('${entry.key}'), () => [])
              .addAll(timesIn((entry.value as Map)['reviews']));
        }
      }
      times.addAll(share(timesIn(activity['reviews']), timesByLanguage));
    }
    return times;
  }

  /// Cards of the language shown seen for the first time in the last 24
  /// hours.
  int get newCardsIntroducedLast24h =>
      newCardsIntroducedLast24hOf(activeLanguage);

  /// Cards of [language] seen for the first time in the last 24 hours.
  /// Derived from the cards, so undoing or re-rating a first review gives
  /// the quota back.
  int newCardsIntroducedLast24hOf(String? language) {
    final now = DateTime.now();
    final counted = <String>{};
    for (final lesson in _lessonsOf(language)) {
      for (final vocab in lesson.vocabularies) {
        for (final card in vocab.cards) {
          final introducedAt = card.introducedAt;
          if (introducedAt != null &&
              now.difference(introducedAt).inHours < 24) {
            counted.add(card.id);
          }
        }
      }
    }
    return counted.length;
  }

  /// Reviews of already-seen cards of the language shown. A card's first
  /// review counts against the new-card limit instead.
  int get reviewsOfSeenCardsInLast24Hours =>
      max(0, reviewsInLast24Hours - newCardsIntroducedLast24h);

  /// Reviews the language shown has left in its 24-hour limit.
  int get remainingReviews24h => remainingReviews24hOf(activeLanguage);

  /// Reviews [language] has left in the 24-hour limit, which every language
  /// has to itself, in its own size ([maxReviews24hOf]). Places come back a
  /// group of reviews at a time; see [ReviewLimit].
  @override
  int remainingReviews24hOf(String? language) {
    final limit = maxReviews24hOf(language);
    if (limit == null) return 999999;
    final now = DateTime.now();
    final times = _reviewTimesOf(language);
    final since = ReviewLimit.heldSince(times, now);
    if (since == null) return max(0, limit);
    final held = times.where((time) => !time.isBefore(since)).length;
    // A card's first review counts against the new-card limit instead. It is
    // a moment apart from the time the review was counted under.
    final newSince = since.subtract(const Duration(seconds: 1));
    final newCards = <String>{
      for (final lesson in _lessonsOf(language))
        for (final vocab in lesson.vocabularies)
          for (final card in vocab.cards)
            if (card.introducedAt case final at? when !at.isBefore(newSince))
              card.id,
    };
    return max(0, limit - max(0, held - newCards.length));
  }

  /// New cards of the language shown that can be started now.
  int get remainingNewCards24h => remainingNewCards24hOf(activeLanguage);

  /// New cards of [language] that can be started now. The limit, which
  /// every language has to itself in its own size ([maxNewCards24hOf]),
  /// refills 16 hours after a batch and stays at most the limit per 24 hours
  /// on average; see [NewCardQuota].
  @override
  int remainingNewCards24hOf(String? language) {
    final limit = maxNewCards24hOf(language);
    if (limit == null) return 999999;
    if (limit == 0) return 0;
    final starts = <String, DateTime>{};
    for (final lesson in _lessonsOf(language)) {
      for (final vocab in lesson.vocabularies) {
        for (final card in vocab.cards) {
          final introducedAt = card.introducedAt;
          if (introducedAt != null) starts[card.id] = introducedAt;
        }
      }
    }
    return NewCardQuota.remaining(limit, starts.values, DateTime.now());
  }

  /// Sets the review limit's size of [language] (null for no limit), the
  /// language shown when
  /// none is given. While one language is being learned this sets the
  /// default, which languages added later start from; see [_setLimit].
  Future<void> setMaxReviews24h(int? limit, {String? language}) async {
    if (_setLimit(_languageMaxReviews24h, limit, language ?? activeLanguage)) {
      _maxReviews24h = limit;
      await StorageService.saveMaxReviews24h(limit);
    }
    await StorageService.saveLanguageMaxReviews24h(_languageMaxReviews24h);
    notifyListeners();
  }

  /// Sets the new-card limit's size of [language] (null for no limit), the
  /// language shown when
  /// none is given. While one language is being learned this sets the
  /// default, which languages added later start from; see [_setLimit].
  Future<void> setMaxNewCards24h(int? limit, {String? language}) async {
    if (_setLimit(_languageMaxNewCards24h, limit, language ?? activeLanguage)) {
      _maxNewCards24h = limit;
      await StorageService.saveMaxNewCards24h(limit);
    }
    await StorageService.saveLanguageMaxNewCards24h(_languageMaxNewCards24h);
    notifyListeners();
  }

  /// Puts [limit] in [byLanguage] for [language] when two or more languages
  /// are being learned. Otherwise drops [language]'s own size and returns
  /// true: the caller sets the default instead, so that with one language
  /// there is one setting, as before languages had their own.
  bool _setLimit(Map<String, int?> byLanguage, int? limit, String? language) {
    if (_isEveryLanguage(language)) {
      byLanguage.remove(language);
      return true;
    }
    byLanguage[language!] = limit;
    return false;
  }
}

/// The shares by language in another device's activity record. A record
/// from an older app has none. Languages it records under an older key
/// ([Lesson.languageKeyOf]) are added to the one that key is now.
Map<String, ActivityShare> _remoteShares(Map<String, dynamic> activity) {
  final byLanguage = activity['languages'];
  final shares = <String, ActivityShare>{};
  if (byLanguage is Map) {
    for (final entry in byLanguage.entries) {
      shares
          .putIfAbsent(Lesson.languageKeyOf('${entry.key}'), ActivityShare.new)
          .add(ActivityShare.fromJson(entry.value));
    }
  }
  return shares;
}
