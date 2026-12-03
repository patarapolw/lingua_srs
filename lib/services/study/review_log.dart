import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/review_log_entry.dart';

/// What the study screen knows about a review that the provider does not:
/// the session it was made in, the word, and how long the answer took.
class ReviewLogContext {
  const ReviewLogContext({
    required this.session,
    this.wordId,
    this.thinkMs,
    this.answerMs,
  });

  final ReviewSessionKind session;
  final String? wordId;
  final int? thinkMs;
  final int? answerMs;
}

/// The review log (#339): one [ReviewLogEntry] per rating that changed a
/// card's schedule, to measure the scheduler before deciding between a
/// modified SM-2 and FSRS.
///
/// Recorded only while [enabled], which is debug builds for now. Kept on the
/// device and in backups, never synced, and exported from Settings as
/// [toJsonl].
abstract final class ReviewLog {
  /// Whether reviews are recorded. Debug builds only; tests turn it off to
  /// check that nothing is recorded in a release build.
  static bool enabled = kDebugMode;

  /// The file name the export is offered under.
  static const exportFileName = 'lingua_srs_review_log.jsonl';

  /// [entries] as JSON Lines, one review per line, oldest first.
  static String toJsonl(Iterable<ReviewLogEntry> entries) {
    final sorted = [...entries]..sort((a, b) => a.at.compareTo(b.at));
    return sorted.map((entry) => '${jsonEncode(entry.toJson())}\n').join();
  }
}
