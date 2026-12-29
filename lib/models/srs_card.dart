/// SRS state (SM-2 intervals, reps, due date).
library;

import 'dart:math';

import 'package:uuid/uuid.dart';

import 'saved_time.dart';

/// Which card of a word this is. A card is named by what its front shows
/// ([front]) and what the learner is asked to recall from it ([answer]).
/// The back of every card is the same: the whole word.
///
/// Every word has the two cards that ask for the meaning or the word
/// ([targetToNative], [nativeToTarget]; their saved names come from
/// before, and say nothing of the reading). The reading cards
/// ([isReading]) are made only for a word with a reading to ask for, and
/// only once one is turned on (#470, `SharedVocab.readingCards`). Names are
/// saved, so a card keeps its progress whatever readings change later.
enum CardDirection {
  /// The word on the front, asking for its meaning.
  targetToNative,

  /// The meaning on the front, with a sentence the word is blanked out of,
  /// asking for the word.
  nativeToTarget,

  /// The word on the front, asking how it is read: 食べる to たべる, 学生
  /// to xuésheng, 學生 to 학생 (`LanguageSupport.readingCardOf`).
  wordToReading,

  /// The meaning on the front, as on [nativeToTarget], asking how the word
  /// is read rather than how it is written: "to eat" to たべる.
  meaningToReading,

  /// A kanji entry's character on the front, asking for its on'yomi (食
  /// to ショク).
  wordToOnyomi,

  /// A kanji entry's character on the front, asking for its kun'yomi (食
  /// to た.べる).
  wordToKunyomi,

  /// A kanji entry's meaning on the front, asking for its on'yomi ("eat,
  /// food" to ショク).
  meaningToOnyomi,

  /// A kanji entry's meaning on the front, asking for its kun'yomi ("eat,
  /// food" to た.べる).
  meaningToKunyomi,

  /// The word, or its meaning, on the front, asking for its reading in
  /// another system than the lesson's own (#566): a Cantonese word's pinyin,
  /// a Mandarin word's Jyutping or Zhuyin.
  wordToPinyin,
  meaningToPinyin,
  wordToJyutping,
  meaningToJyutping,
  wordToZhuyin,
  meaningToZhuyin;

  /// The cards that ask for a reading, in the order they are listed: a
  /// kanji's two of each kind side by side.
  static const readingCards = [
    wordToReading,
    meaningToReading,
    wordToOnyomi,
    meaningToOnyomi,
    wordToKunyomi,
    meaningToKunyomi,
    wordToPinyin,
    meaningToPinyin,
    wordToJyutping,
    meaningToJyutping,
    wordToZhuyin,
    meaningToZhuyin,
  ];

  /// Asks for a reading, from either front.
  bool get isReading => switch (answer) {
    CardAnswer.reading ||
    CardAnswer.onyomi ||
    CardAnswer.kunyomi ||
    CardAnswer.pinyin ||
    CardAnswer.jyutping ||
    CardAnswer.zhuyin => true,
    CardAnswer.meaning || CardAnswer.word => false,
  };

  /// What the front of the card shows.
  CardFront get front => switch (this) {
    nativeToTarget ||
    meaningToReading ||
    meaningToOnyomi ||
    meaningToKunyomi ||
    meaningToPinyin ||
    meaningToJyutping ||
    meaningToZhuyin => CardFront.meaning,
    targetToNative ||
    wordToReading ||
    wordToOnyomi ||
    wordToKunyomi ||
    wordToPinyin ||
    wordToJyutping ||
    wordToZhuyin => CardFront.word,
  };

  /// What the learner is asked to recall.
  CardAnswer get answer => switch (this) {
    targetToNative => CardAnswer.meaning,
    nativeToTarget => CardAnswer.word,
    wordToReading || meaningToReading => CardAnswer.reading,
    wordToOnyomi || meaningToOnyomi => CardAnswer.onyomi,
    wordToKunyomi || meaningToKunyomi => CardAnswer.kunyomi,
    wordToPinyin || meaningToPinyin => CardAnswer.pinyin,
    wordToJyutping || meaningToJyutping => CardAnswer.jyutping,
    wordToZhuyin || meaningToZhuyin => CardAnswer.zhuyin,
  };
}

/// What the front of a card shows. Other fronts, such as the word's audio,
/// may come later; each pairs with what the card asks for ([CardAnswer]).
enum CardFront {
  /// The word as written, with no reading.
  word,

  /// The word's meaning, with a sentence the word is blanked out of.
  meaning,
}

/// What a card asks the learner to recall. The back shows all of it.
///
/// [pinyin], [jyutping] and [zhuyin] are a word's readings in another system
/// than its lesson's own [reading] (#566).
enum CardAnswer {
  meaning,
  word,
  reading,
  onyomi,
  kunyomi,
  pinyin,
  jyutping,
  zhuyin,
}

enum SrsRating {
  again, // 1
  hard, // 2
  good, // 3
  easy, // 4
}

/// Review counts per rating as JSON, such as `{"good": 3, "again": 1}`.
/// Ratings without reviews are left out.
Map<String, int> ratingCountsToJson(Map<SrsRating, int> counts) => {
  for (final rating in SrsRating.values)
    if ((counts[rating] ?? 0) > 0) rating.name: counts[rating]!,
};

/// Reads [ratingCountsToJson]'s format. Unknown ratings and anything that is
/// not a positive count are ignored, so data from another app version can't
/// break it.
Map<SrsRating, int> ratingCountsFromJson(Object? json) {
  if (json is! Map) return {};
  final counts = <SrsRating, int>{};
  for (final rating in SrsRating.values) {
    final count = json[rating.name];
    if (count is num && count > 0) counts[rating] = count.toInt();
  }
  return counts;
}

enum SrsStatus { isNew, learning, review }

class SrsCard {
  final String id;
  final CardDirection direction;
  bool isEnabled;

  /// Taken out of reviews by the learner, keeping its progress, until it is
  /// unsuspended. Unlike [isEnabled], which says whether this direction of
  /// the word is studied at all (off by default for some words), this marks
  /// one card set aside, for example a leech.
  bool isSuspended;

  /// When the card was last suspended; null when it is not suspended, or was
  /// suspended before this was kept. The Vocab Pool lists the cards
  /// suspended most recently first.
  DateTime? suspendedAt;
  String backNotes;
  String frontHint;
  int interval; // in days
  int repetitions;

  /// The lowest ease a card can have. Reviews never take it lower, and a
  /// card loaded or imported with less is raised to it: below it, Easy no
  /// longer grows enough past Good for their labels to differ.
  static const double minEaseFactor = 1.3;

  double easeFactor;
  DateTime dueDate;
  DateTime? lastReviewed;
  SrsStatus status;

  /// Every lapse the card has had, kept for the review log and imports (a
  /// card imported with its count of wrong answers). Only [resetProgress]
  /// lowers it. What the person sees, and what makes a leech, is
  /// [recentAgains] instead, which counts Again in relearning too.
  int lapses;

  /// How many of a card's latest reviews [recentAgains] looks at (#565).
  static const int recentWindow = 8;

  /// Agains in the last [recentWindow] reviews that make an active card a
  /// leech ([isLeech]), until it is answered right [leechRecovery] times
  /// (#651).
  static const int leechAgains = 3;

  /// Right answers, Good or Easy as in Study activity (`rightWrongOf`), since
  /// its last Again that take a card off the leeches, even with [leechAgains]
  /// still in its last [recentWindow]. Hard between them neither adds nor
  /// starts the count again: it brings the card back within a day, so it
  /// doesn't show that the card is remembered.
  static const int leechRecovery = 4;

  /// The total [lapses] that made a leech before [againHistory] was kept.
  /// A card with this many and no [againHistory] yet stays a leech until
  /// enough reviews show it is learned.
  static const int _oldLeechLapses = 8;

  /// The ratings of the card's latest reviews, oldest first, at most
  /// [recentWindow] of them, by the numbers of their keys in a review: `1` for
  /// Again, `2` for Hard, `3` for Good and `4` for Easy. `0` is a review that
  /// wasn't Again but whose rating isn't known: until #651 only Again was told
  /// apart, which the name is from.
  ///
  /// Every review that changes the schedule counts once the card has been
  /// studied, except Hard, Good or Easy in the 1 h relearning step (#651): one
  /// follows every Again, so counting them pushed a failing card's Agains out
  /// of the window. Again in that step counts: a card failed again and again
  /// while relearning needs help as much as one that keeps lapsing.
  ///
  /// Only the first review of a new card is left out, and its Agains until
  /// it is first answered right, as failing a word never learned is not
  /// forgetting it (#424). Per card, saved, backed up and synced with its
  /// progress.
  ///
  /// Null until the card's first such review since this was kept: its
  /// history then starts from [lapses] ([recentHistory]). Histories saved
  /// before #651 still have those of the relearning step, as `0`, until newer
  /// reviews push them out.
  String? againHistory;

  DateTime? lastMistakeDate;
  SrsRating? lastRating;
  DateTime? mistakesClearedAt;

  /// When the card was first reviewed; null while it is still new. Drives the
  /// rolling new-cards-per-day limit.
  DateTime? introducedAt;

  SrsCard({
    String? id,
    required this.direction,
    this.isEnabled = true,
    this.isSuspended = false,
    this.suspendedAt,
    this.backNotes = '',
    this.frontHint = '',
    this.interval = 0,
    this.repetitions = 0,
    this.easeFactor = 2.5,
    DateTime? dueDate,
    this.lastReviewed,
    this.status = SrsStatus.isNew,
    this.lapses = 0,
    this.againHistory,
    this.lastMistakeDate,
    this.lastRating,
    this.mistakesClearedAt,
    this.introducedAt,
  }) : id = id ?? const Uuid().v4(),
       dueDate = dueDate ?? DateTime.now();

  /// Studied: its direction is enabled and it is not suspended.
  bool get isActive => isEnabled && !isSuspended;

  /// [againHistory], or for a card without one, a history made from its
  /// total [lapses]: an Again for each lapse, up to [leechAgains] - 1 so
  /// that no card becomes a leech it wasn't before, or up to [recentWindow]
  /// for a card that already was one; then reviews answered right, to fill
  /// the window. The Agains come first, as the oldest, so each review after
  /// takes one of them off.
  String get recentHistory => againHistory ?? _historyFromTotal(lapses);

  static String _historyFromTotal(int lapses) {
    if (lapses <= 0) return '';
    final kept = min(
      lapses,
      lapses >= _oldLeechLapses ? recentWindow : leechAgains - 1,
    );
    return '1' * kept + '0' * (recentWindow - kept);
  }

  /// Agains in the card's last [recentWindow] reviews: the count the word
  /// editor and the leech list show. It goes down as the card is answered
  /// right.
  int get recentAgains => '1'.allMatches(recentHistory).length;

  /// Right answers, Good or Easy, since the last Again of [recentHistory]. An
  /// unknown rating (`0`) counts as one.
  int get _rightSinceAgain =>
      recentHistory.split('1').last.replaceAll('2', '').length;

  /// Studied, answered Again in at least [leechAgains] of its last
  /// [recentWindow] reviews, and not yet right [leechRecovery] times since:
  /// Study activity lists it under *Leeches*.
  bool get isLeech =>
      isActive &&
      recentAgains >= leechAgains &&
      _rightSinceAgain < leechRecovery;

  /// Adds a review rated [rating] to [againHistory], dropping the oldest past
  /// [recentWindow].
  void recordReviewOutcome(SrsRating rating) {
    final history = '$recentHistory${rating.index + 1}';
    againHistory = history.length > recentWindow
        ? history.substring(history.length - recentWindow)
        : history;
  }

  /// Never reviewed. New cards are not "due": they have their own daily limit.
  bool get isNewCard => isActive && status == SrsStatus.isNew;

  /// Already learned or being learned, and scheduled for now or earlier.
  bool get isDue =>
      isActive && status != SrsStatus.isNew && !dueDate.isAfter(DateTime.now());

  /// The longest before its due time a review may take a card
  /// ([canReviewEarly]): as long as the wait after Again, which brings cards
  /// back that soon anyway.
  static const Duration maxEarlyReview = Duration(hours: 1);

  /// Not due at [now], but close enough to it that a review of due or new
  /// cards takes this one along, so that it doesn't come due right after the
  /// review ends (#666): in the last sixth of its scheduled wait, and at
  /// most [maxEarlyReview] before its due time. That is 10 minutes after
  /// Again (1 h), and 1 hour after Hard (12 h) and from 1 day on.
  ///
  /// A card without a [lastReviewed] has no known wait, so it is never
  /// early. [now] is passed in, as a queue asks this of every card.
  bool canReviewEarly(DateTime now) {
    final reviewed = lastReviewed;
    if (!isActive || status == SrsStatus.isNew || reviewed == null) {
      return false;
    }
    final left = dueDate.difference(now);
    if (left <= Duration.zero || left > maxEarlyReview) return false;
    return left * 6 <= dueDate.difference(reviewed);
  }

  /// Can be studied now: due, or new.
  bool get isAvailable => isNewCard || isDue;

  /// Last scheduled less than 24 h after its review (1 h after Again, 12 h
  /// after an early Hard). These cards are being re-learned within the same
  /// day, so they are exempt from the rolling 24 h review limit. Uses the real
  /// scheduled gap rather than [interval], which is 0 for any card that was
  /// never given a day-based interval. New and never-reviewed cards are not
  /// included: new cards have their own limit.
  bool get isShortInterval {
    final reviewed = lastReviewed;
    if (status == SrsStatus.isNew || reviewed == null) return false;
    return dueDate.difference(reviewed) < const Duration(hours: 24);
  }

  bool get hasRecentMistake {
    if (!isActive) return false;
    bool counts(DateTime d) =>
        mistakesClearedAt == null || d.isAfter(mistakesClearedAt!);
    if (lastMistakeDate != null && counts(lastMistakeDate!)) {
      final hours = DateTime.now().difference(lastMistakeDate!).inHours;
      if (hours <= 48 &&
          (lastRating == SrsRating.again || status == SrsStatus.learning)) {
        return true;
      }
    }
    if (status == SrsStatus.learning &&
        lastReviewed != null &&
        counts(lastReviewed!)) {
      final hours = DateTime.now().difference(lastReviewed!).inHours;
      if (hours <= 48) return true;
    }
    return false;
  }

  /// Sets whether this direction is studied ([isEnabled]) and whether it is
  /// suspended, noting when it was suspended ([suspendedAt]). Its progress
  /// is kept either way.
  void setStudyState({required bool enabled, required bool suspended}) {
    if (suspended && !isSuspended) suspendedAt = DateTime.now();
    if (!suspended) suspendedAt = null;
    isEnabled = enabled;
    isSuspended = suspended;
  }

  void resetProgress() {
    interval = 0;
    repetitions = 0;
    easeFactor = 2.5;
    dueDate = DateTime.now();
    lastReviewed = null;
    status = SrsStatus.isNew;
    lapses = 0;
    againHistory = null;
    lastMistakeDate = null;
    lastRating = null;
    mistakesClearedAt = null;
    introducedAt = null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'direction': direction.name,
    'isEnabled': isEnabled,
    'isSuspended': isSuspended,
    if (suspendedAt != null) 'suspendedAt': savedTime(suspendedAt!),
    'backNotes': backNotes,
    'frontHint': frontHint,
    'interval': interval,
    'repetitions': repetitions,
    'easeFactor': easeFactor,
    'dueDate': savedTime(dueDate),
    'lastReviewed': lastReviewed == null ? null : savedTime(lastReviewed!),
    'status': status.name,
    'lapses': lapses,
    if (againHistory != null) 'againHistory': againHistory,
    'lastMistakeDate': lastMistakeDate == null
        ? null
        : savedTime(lastMistakeDate!),
    'lastRating': lastRating?.name,
    'mistakesClearedAt': mistakesClearedAt == null
        ? null
        : savedTime(mistakesClearedAt!),
    'introducedAt': introducedAt == null ? null : savedTime(introducedAt!),
  };

  factory SrsCard.fromJson(Map<String, dynamic> json) => SrsCard(
    mistakesClearedAt: json['mistakesClearedAt'] != null
        ? loadedTime(json['mistakesClearedAt'] as String)
        : null,
    introducedAt: json['introducedAt'] != null
        ? loadedTime(json['introducedAt'] as String)
        : null,
    id: json['id'] as String?,
    direction: CardDirection.values.firstWhere(
      (e) => e.name == json['direction'],
      orElse: () => CardDirection.targetToNative,
    ),
    isEnabled: json['isEnabled'] as bool? ?? true,
    isSuspended: json['isSuspended'] as bool? ?? false,
    suspendedAt: json['suspendedAt'] != null
        ? loadedTime(json['suspendedAt'] as String)
        : null,
    backNotes: json['backNotes'] as String? ?? '',
    frontHint: json['frontHint'] as String? ?? '',
    interval: json['interval'] as int? ?? 0,
    repetitions: json['repetitions'] as int? ?? 0,
    easeFactor: max(
      SrsCard.minEaseFactor,
      (json['easeFactor'] as num?)?.toDouble() ?? 2.5,
    ),
    dueDate: json['dueDate'] != null
        ? loadedTime(json['dueDate'] as String)
        : null,
    lastReviewed: json['lastReviewed'] != null
        ? loadedTime(json['lastReviewed'] as String)
        : null,
    status: SrsStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => SrsStatus.isNew,
    ),
    lapses: json['lapses'] as int? ?? 0,
    againHistory: _loadedAgainHistory(json['againHistory']),
    lastMistakeDate: json['lastMistakeDate'] != null
        ? loadedTime(json['lastMistakeDate'] as String)
        : null,
    lastRating: json['lastRating'] != null
        ? SrsRating.values.firstWhere(
            (e) => e.name == json['lastRating'],
            orElse: () => SrsRating.again,
          )
        : null,
  );

  /// [json]'s `againHistory` if it is one, its latest [recentWindow] reviews;
  /// anything else, such as data from another app version, as none.
  static String? _loadedAgainHistory(Object? json) {
    if (json is! String || !RegExp(r'^[0-4]*$').hasMatch(json)) return null;
    return json.length > recentWindow
        ? json.substring(json.length - recentWindow)
        : json;
  }
}
