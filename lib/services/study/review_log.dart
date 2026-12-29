import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/review_log_entry.dart';

/// What the study screen knows about a review that the provider does not:
/// the session it was made in, the word and the help it gave, and how long the
/// answer took.
class ReviewLogContext {
  const ReviewLogContext({
    required this.session,
    this.wordId,
    this.thinkMs,
    this.answerMs,
    this.help,
  });

  final ReviewSessionKind session;
  final String? wordId;
  final int? thinkMs;
  final int? answerMs;
  final ReviewHelp? help;
}

/// The review log (#339): one [ReviewLogEntry] per rating that changed a
/// card's schedule, to measure the scheduler before deciding between a
/// modified SM-2 and FSRS, and one per repeat of a card in the session that
/// rated it, marked as not scheduled ([ReviewLogEntry.scheduled]), for FSRS's
/// short-term memory. It is also what leech rules are compared on (#651).
///
/// Recorded only while [enabled]: in debug builds, and in profile and release
/// builds made with `--dart-define=REVIEW_LOG=true` ([buildFlag], #361). Kept
/// on the device and in backups, never synced, and exported from Settings as
/// [toJsonl].
abstract final class ReviewLog {
  /// Whether the app was built with `--dart-define=REVIEW_LOG=true`, which
  /// turns the log on in profile and release builds, for the maintainer's own
  /// study without a slow debug build (#361). Public releases are built
  /// without it.
  static const buildFlag = bool.fromEnvironment('REVIEW_LOG');

  /// Whether reviews are recorded: see [isEnabled]. Tests turn it off to check
  /// that nothing is recorded in a release build.
  static bool enabled = isEnabled(debug: kDebugMode, buildFlag: buildFlag);

  /// Whether a build records reviews: every [debug] build, and any other
  /// build made with the [buildFlag].
  @visibleForTesting
  static bool isEnabled({required bool debug, required bool buildFlag}) =>
      debug || buildFlag;

  /// The file name the export is offered under.
  static const exportFileName = 'lingua_srs_review_log.jsonl';

  /// [entries] as JSON Lines, one review per line, oldest first.
  static String toJsonl(Iterable<ReviewLogEntry> entries) {
    final sorted = [...entries]..sort((a, b) => a.at.compareTo(b.at));
    return sorted.map((entry) => '${jsonEncode(entry.toJson())}\n').join();
  }
}
