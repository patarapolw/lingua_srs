/// SRS state (SM-2 intervals, reps, due date).
library;

import 'dart:math';

import 'package:uuid/uuid.dart';

import 'saved_time.dart';

enum CardDirection {
  targetToNative, // e.g. KO -> EN
  nativeToTarget, // e.g. EN -> KO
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
  int lapses;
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
    this.lastMistakeDate,
    this.lastRating,
    this.mistakesClearedAt,
    this.introducedAt,
  }) : id = id ?? const Uuid().v4(),
       dueDate = dueDate ?? DateTime.now();

  /// Studied: its direction is enabled and it is not suspended.
  bool get isActive => isEnabled && !isSuspended;

  /// Never reviewed. New cards are not "due": they have their own daily limit.
  bool get isNewCard => isActive && status == SrsStatus.isNew;

  /// Already learned or being learned, and scheduled for now or earlier.
  bool get isDue =>
      isActive && status != SrsStatus.isNew && !dueDate.isAfter(DateTime.now());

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
}
