part of '../app_provider.dart';

/// Sync: the account, running a sync, and applying pulled records.
mixin _SyncArea on _AppProviderState {
  Future<void> setSyncPairing(SyncPairing? pairing) async {
    final previous = _syncPairing;
    // Signing out forgets any keys derived for the account.
    if (pairing == null) SyncAccountService.clearKeyCache();
    await StorageService.saveSyncPairing(pairing);
    // Unlocked again for the new sign-in, so a key never outlives its account.
    try {
      await StorageService.saveSyncDataKey(null);
    } catch (error) {
      debugPrint('Could not remove the sync data key: $error');
    }
    _syncPairing = pairing;
    // Signing out, or into another account, starts the sync state again; a
    // new password for the same account keeps it.
    if (pairing == null ||
        previous == null ||
        previous.email != pairing.email ||
        previous.endpoint != pairing.endpoint) {
      await _queueSyncTracking(() async {
        final tracker = await StorageService.loadSyncChangeTracker();
        tracker.reset();
        await StorageService.saveSyncChangeTracker(tracker);
      });
      _lastSyncedAt = null;
      _syncProblem = null;
      await StorageService.saveLastSyncedAt(null);
    }
    notifyListeners();
  }

  /// A sync is running.
  bool get isSyncing => _syncing;

  /// When the last sync finished, on this device.
  DateTime? get lastSyncedAt => _lastSyncedAt;

  /// Why the last sync stopped or was incomplete, in words a person can act
  /// on; null when it went through.
  String? get syncProblem => _syncProblem;

  /// Whether the last sync failed in a way that is worth trying again on its
  /// own: the server could not be reached, or it failed on its side.
  bool get syncShouldRetry => _syncShouldRetry;

  /// Syncs with the server now: pulls, applies and pushes. Returns null when
  /// signed out or when a sync is already running. Never throws: a failure is
  /// kept in [syncProblem] and the local data stays as it is.
  Future<SyncResult?> syncNow() async {
    final pairing = _syncPairing;
    if (pairing == null || _syncing) return null;
    _syncing = true;
    notifyListeners();
    SyncResult? result;
    _syncShouldRetry = false;
    try {
      final synced = await PerfLog.time(
        'sync',
        () => _queueSyncTracking(() => _runSync(pairing)),
        always: true,
        detail: (synced) => {
          'outcome': synced.outcome.name,
          'pulled': synced.pulled,
          'pushed': synced.pushed,
        },
      );
      result = synced;
      _syncProblem = switch (synced.outcome) {
        SyncOutcome.signInRejected => describeSyncError(
          const SyncException('invalid_credentials', statusCode: 401),
          signedIn: true,
        ),
        SyncOutcome.accountChanged =>
          'This account was deleted and created again with the same email '
              'and password. Sync is paused so the two are not mixed. Your '
              'lessons and progress are still on this device. Sign out and '
              'sign in again to use the new account.',
        SyncOutcome.synced when synced.needsAppUpdate.isNotEmpty =>
          '${synced.needsAppUpdate.length} items were changed by a newer '
              'version of the app. Update the app to sync them.',
        SyncOutcome.synced when synced.unreadable > 0 =>
          '${synced.unreadable} items from the server could not be read.',
        SyncOutcome.synced => null,
      };
      if (synced.outcome == SyncOutcome.synced) {
        _lastSyncedAt = DateTime.now();
        await StorageService.saveLastSyncedAt(_lastSyncedAt);
      }
    } catch (error) {
      _syncProblem = describeSyncError(error, signedIn: true);
      _syncShouldRetry = isSyncRetryable(error);
    } finally {
      _syncing = false;
      notifyListeners();
    }
    return result;
  }

  Future<SyncResult> _runSync(SyncPairing pairing) async {
    var key = await StorageService.loadSyncDataKey();
    if (key == null || !key.belongsTo(pairing) || key.authKey == null) {
      key = await (syncAccounts ?? SyncAccountService()).unlockDataKey(pairing);
      await StorageService.saveSyncDataKey(key);
    }
    final tracker = await StorageService.loadSyncChangeTracker();
    final client = SyncClient(
      endpoint: pairing.endpoint,
      email: pairing.email,
      authKey: key.authKey!,
      client: syncHttpClient?.call(),
    );
    try {
      return await SyncEngine(
        client: client,
        cipher: await SyncRecordCipher.create(key.key),
        store: this,
        tracker: tracker,
        accountCreatedAt: key.createdAt,
        save: () => StorageService.saveSyncChangeTracker(tracker),
      ).sync();
    } finally {
      client.close();
    }
  }

  /// Runs [task] after any earlier one, so two never load and save the sync
  /// state at once.
  Future<T> _queueSyncTracking<T>(Future<T> Function() task) {
    final result = _syncTracking.then((_) => task());
    _syncTracking = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Notes which synced records changed since the last call, and returns
  /// them. Does nothing while signed out.
  /// See `docs/sync/engine.md`.
  Future<List<SyncRecordKey>> trackSyncChanges({DateTime? now}) {
    if (_syncPairing == null) return Future.value(const []);
    return _queueSyncTracking(
      () => PerfLog.time('sync.track', () => _trackSyncChanges(now)),
    );
  }

  Future<List<SyncRecordKey>> _trackSyncChanges(DateTime? now) async {
    final tracker = await StorageService.loadSyncChangeTracker();
    final changed = await tracker.trackInSlices(
      syncSnapshot(tracker.deviceId),
      now: (now ?? DateTime.now()).millisecondsSinceEpoch,
      stampNew: SyncSnapshot.knownChangeTime,
    );
    // Most calls find nothing new; then the state is as saved (#371).
    if (tracker.revision > 0) {
      await StorageService.saveSyncChangeTracker(tracker);
    }
    return changed;
  }

  @override
  Map<SyncRecordKey, Map<String, dynamic>> snapshot(String deviceId) =>
      syncSnapshot(deviceId);

  /// Applies records pulled by sync, saves what changed, and updates screens.
  @override
  Future<void> apply(
    String deviceId,
    Map<SyncRecordKey, Map<String, dynamic>?> changes, {
    bool firstSync = false,
  }) async {
    final data = SyncAppData(
      deviceId: deviceId,
      lessons: _lessons,
      sentences: _sentences,
      mergeHistory: _mergeHistory,
      splitHistory: _splitHistory,
      aiDiscussions: _aiDiscussions,
      typedQuestions: _typedQuestions,
      lessonOrder: _lessonHierarchyOrder,
      maxReviews24h: _maxReviews24h,
      maxNewCards24h: _maxNewCards24h,
      languageMaxReviews24h: {..._languageMaxReviews24h},
      languageMaxNewCards24h: {..._languageMaxNewCards24h},
      autoplayAudio: _autoplayAudio,
      pronunciationOptions: _pronunciationOptions,
      readingStyles: {..._readingStyles},
      showAi: _showAi,
      aiInstructions: _aiInstructions,
      languageAiInstructions: {..._languageAiInstructions},
      remoteActivity: {..._remoteActivity},
      newCardLessons: {..._newCardLessons},
      seenSentences: _seenSentences,
    );
    final changed = {...SyncApplier.apply(data, changes, firstSync: firstSync)};

    _lessons = data.lessons;
    _sentences = data.sentences;
    _mergeHistory = data.mergeHistory;
    _splitHistory = data.splitHistory;
    _aiDiscussions = data.aiDiscussions;
    _typedQuestions = data.typedQuestions;
    _lessonHierarchyOrder = _composedKeys(data.lessonOrder);
    _maxReviews24h = data.maxReviews24h;
    _maxNewCards24h = data.maxNewCards24h;
    _languageMaxReviews24h = _currentLimits(data.languageMaxReviews24h);
    _languageMaxNewCards24h = _currentLimits(data.languageMaxNewCards24h);
    _autoplayAudio = data.autoplayAudio;
    _pronunciationOptions = data.pronunciationOptions;
    _readingStyles = _currentReadingStyles(data.readingStyles);
    _showAi = data.showAi;
    _aiInstructions = data.aiInstructions;
    _languageAiInstructions = _currentInstructions(data.languageAiInstructions);
    _remoteActivity = data.remoteActivity;
    _newCardLessons = data.newCardLessons;
    // Before duplicates are merged below, which moves these along.
    _seenSentences = data.seenSentences;
    // A pulled sentence's text may have been edited on another device, while
    // its words' emphasis came in an older lesson record (one edited here won
    // the conflict). Fit the emphasis to the text, as an edit here would.
    final byId = {for (final sentence in _sentences) sentence.id: sentence};
    var carried = false;
    for (final entry in changes.entries) {
      if (entry.key.kind != SyncKinds.sentence || entry.value == null) continue;
      final sentence = byId[entry.key.localId];
      if (sentence != null && _carryEmphasisTo(sentence)) carried = true;
    }
    if (carried) changed.add(SyncAppPart.lessons);
    // Characters from a device on a version before #211: the same migration
    // as at start, the same way on every device.
    if (changed.contains(SyncAppPart.lessons)) {
      final idsBefore = _currentVocabIds();
      if (_migrateCharacterEntries()) {
        await _followVocabIdChanges(idsBefore);
        _linkSharedVocabProgress();
      }
    }
    if (changed.contains(SyncAppPart.lessons)) {
      final merged = _mergeSameVirtualPathLessons();
      if (merged.lessons) {
        changed
          ..add(SyncAppPart.lessons)
          ..add(SyncAppPart.sentences);
      }
      if (merged.chats) changed.add(SyncAppPart.aiDiscussions);
    }
    // A pulled sentence can be one this device imported separately: merge
    // them now, the same way on every device, rather than at the next start.
    if (changed.contains(SyncAppPart.sentences) ||
        changed.contains(SyncAppPart.lessons)) {
      final merged = _canonicalizeSentencePool();
      final deduped = _dedupeSentenceLinks();
      if (merged || deduped) {
        changed
          ..add(SyncAppPart.sentences)
          ..add(SyncAppPart.lessons);
      }
    }
    if (_selectedLessonId != null &&
        !_lessons.any((lesson) => lesson.id == _selectedLessonId)) {
      _selectedLessonId = _lessons.isEmpty ? null : _lessons.first.id;
    }

    if (changed.contains(SyncAppPart.lessons)) {
      await StorageService.saveLessons(_lessons);
    }
    if (changed.contains(SyncAppPart.sentences)) {
      await StorageService.saveSentences(_sentences);
    }
    if (changed.contains(SyncAppPart.mergeHistory)) {
      await StorageService.saveMergeHistory(_mergeHistory);
    }
    if (changed.contains(SyncAppPart.splitHistory)) {
      await StorageService.saveSplitHistory(_splitHistory);
    }
    if (changed.contains(SyncAppPart.aiDiscussions)) {
      await StorageService.saveAiDiscussions(_aiDiscussions);
    }
    if (changed.contains(SyncAppPart.typedQuestions)) {
      await StorageService.saveTypedQuestions(_typedQuestions);
    }
    if (changed.contains(SyncAppPart.lessonOrder)) {
      await StorageService.saveLessonHierarchyOrder(_lessonHierarchyOrder);
    }
    if (changed.contains(SyncAppPart.settings)) {
      await StorageService.saveMaxReviews24h(_maxReviews24h);
      await StorageService.saveMaxNewCards24h(_maxNewCards24h);
      await StorageService.saveLanguageMaxReviews24h(_languageMaxReviews24h);
      await StorageService.saveLanguageMaxNewCards24h(_languageMaxNewCards24h);
      await StorageService.saveAutoplay(_autoplayAudio);
      await StorageService.savePronunciationOptions(_pronunciationOptions);
      await StorageService.saveReadingStyles(_readingStyles);
      await StorageService.saveShowAi(_showAi);
      await StorageService.saveAiInstructions(_aiInstructions);
      await StorageService.saveLanguageAiInstructions(_languageAiInstructions);
    }
    if (changed.contains(SyncAppPart.newCardLessons)) {
      await StorageService.saveNewCardLessons(_newCardLessons);
    }
    if (changed.contains(SyncAppPart.seenSentences)) {
      await StorageService.saveSeenSentences(_seenSentences);
    }
    if (changed.contains(SyncAppPart.remoteActivity)) {
      await StorageService.saveSyncRemoteActivity(_remoteActivity);
    }
    notifyListeners();
  }

  /// The contents of every synced record, with this device's activity under
  /// [deviceId].
  Map<SyncRecordKey, Map<String, dynamic>> syncSnapshot(String deviceId) =>
      SyncSnapshot.build(
        lessons: _lessons,
        sentences: _sentences,
        mergeHistory: _mergeHistory,
        splitHistory: _splitHistory,
        aiDiscussions: _aiDiscussions,
        typedQuestions: _typedQuestions,
        lessonOrder: _syncLessonHierarchyOrder(),
        settings: SyncSettings(
          maxReviews24h: _maxReviews24h,
          maxNewCards24h: _maxNewCards24h,
          languageMaxReviews24h: _languageMaxReviews24h,
          languageMaxNewCards24h: _languageMaxNewCards24h,
          autoplayAudio: _autoplayAudio,
          pronunciationOptions: _pronunciationOptions,
          readingStyles: _readingStyles,
          showAi: _showAi,
          aiInstructions: _aiInstructions,
          languageAiInstructions: _languageAiInstructions,
        ),
        dailyReviewCounts: _dailyReviewCounts,
        dailyRatingCounts: _dailyRatingCounts,
        dailyNewCardCounts: _dailyNewCardCounts,
        reviewTimestamps: _reviewTimestamps,
        languageActivity: _languageActivity,
        newCardLessons: _newCardLessons,
        seenSentences: _seenSentences,
        deviceId: deviceId,
      );

  Map<String, int> _syncLessonHierarchyOrder() {
    final siblingsByParent = <String, List<String>>{};
    final seenByParent = <String, Set<String>>{};
    void addSibling(String parent, String key) {
      if (seenByParent.putIfAbsent(parent, () => {}).add(key)) {
        siblingsByParent.putIfAbsent(parent, () => []).add(key);
      }
    }

    for (final lesson in _orderedLessons()) {
      final path = <String>[];
      for (final folder in lesson.folderPath) {
        final parent = hierarchyFolderKey(path);
        path.add(folder);
        addSibling(parent, hierarchyFolderKey(path));
      }
      addSibling(hierarchyFolderKey(path), 'lesson:${lesson.id}');
    }
    return {
      for (final siblings in siblingsByParent.values)
        for (var index = 0; index < siblings.length; index++)
          siblings[index]: index,
    };
  }
}
