import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/question_offer_entry.dart';

/// The question-offer log (#340): one [QuestionOfferEntry] per turn of an AI
/// chat that offered questions, with the chips shown in order, whether
/// *More…* was opened, and what was sent, so that the next look at the order
/// of the questions can tell a habit from the pull of the first chip.
///
/// Recorded only while [enabled]: in debug builds, and in profile and release
/// builds made with `--dart-define=QUESTION_LOG=true` ([buildFlag]). Kept on
/// the device and in backups, never synced, and exported from Settings as
/// [toJsonl].
abstract final class QuestionLog {
  /// Whether the app was built with `--dart-define=QUESTION_LOG=true`, which
  /// turns the log on in profile and release builds. Public releases are
  /// built without it. Apart from `REVIEW_LOG`, so either log can be on
  /// without the other.
  static const buildFlag = bool.fromEnvironment('QUESTION_LOG');

  /// Whether turns are recorded: see [isEnabled]. Tests turn it off to check
  /// that nothing is recorded in a release build.
  static bool enabled = isEnabled(debug: kDebugMode, buildFlag: buildFlag);

  /// Whether a build records turns: every [debug] build, and any other build
  /// made with the [buildFlag].
  @visibleForTesting
  static bool isEnabled({required bool debug, required bool buildFlag}) =>
      debug || buildFlag;

  /// The file name the export is offered under.
  static const exportFileName = 'lingua_srs_question_log.jsonl';

  /// [entries] as JSON Lines, one turn per line, oldest first.
  static String toJsonl(Iterable<QuestionOfferEntry> entries) {
    final sorted = [...entries]..sort((a, b) => a.at.compareTo(b.at));
    return sorted.map((entry) => '${jsonEncode(entry.toJson())}\n').join();
  }
}
