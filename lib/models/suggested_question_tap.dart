import 'saved_time.dart';
import 'typed_question.dart';

/// Where a question the app offered as a button came from.
enum SuggestedQuestionSource {
  /// One of the app's fixed questions.
  fixed,

  /// One the AI suggested after an answer.
  ai,
}

/// How often a question the app offered was tapped and sent as it was.
///
/// Counted only to learn which suggestions are used; nothing in the app reads
/// it yet. It is saved on the device and in backups, not synced. A fixed
/// question is counted on its own, with the word or lesson title as
/// [scope]'s placeholder. The AI's questions are worded differently each
/// time, so they share one count per language and chat kind, with no
/// [template]. See `SuggestedQuestionTaps`.
class SuggestedQuestionTap {
  const SuggestedQuestionTap({
    required this.language,
    required this.scope,
    required this.source,
    required this.template,
    required this.uses,
    required this.lastUsed,
  });

  /// The language being learned, as `AiQuestionSuggestions.learnerKey`
  /// gives it: `ko`, `zh` for every Mandarin region, `yue`, `en-gb`.
  final String language;
  final TypedQuestionScope scope;
  final SuggestedQuestionSource source;

  /// The fixed question, with the word or lesson title as [scope]'s
  /// placeholder. Null for [SuggestedQuestionSource.ai].
  final String? template;

  /// How many times it was sent.
  final int uses;
  final DateTime lastUsed;

  SuggestedQuestionTap copyWith({
    String? template,
    int? uses,
    DateTime? lastUsed,
  }) => SuggestedQuestionTap(
    language: language,
    scope: scope,
    source: source,
    template: template ?? this.template,
    uses: uses ?? this.uses,
    lastUsed: lastUsed ?? this.lastUsed,
  );

  Map<String, dynamic> toJson() => {
    'language': language,
    'scope': scope.name,
    'source': source.name,
    if (template != null) 'template': template,
    'uses': uses,
    'lastUsed': savedTime(lastUsed),
  };

  factory SuggestedQuestionTap.fromJson(Map<String, dynamic> json) {
    final language = json['language'];
    final template = json['template'];
    final uses = json['uses'];
    final lastUsed = json['lastUsed'];
    final scope = TypedQuestionScope.values
        .where((value) => value.name == json['scope'])
        .firstOrNull;
    final source = SuggestedQuestionSource.values
        .where((value) => value.name == json['source'])
        .firstOrNull;
    final parsedLastUsed = lastUsed is String ? tryLoadedTime(lastUsed) : null;
    final validTemplate = switch (source) {
      SuggestedQuestionSource.fixed =>
        template is String && template.trim().isNotEmpty,
      SuggestedQuestionSource.ai => template == null,
      null => false,
    };
    if (language is! String ||
        language.isEmpty ||
        scope == null ||
        source == null ||
        !validTemplate ||
        uses is! int ||
        uses < 1 ||
        parsedLastUsed == null) {
      throw const FormatException('Invalid suggested question tap.');
    }
    return SuggestedQuestionTap(
      language: language,
      scope: scope,
      source: source,
      template: template as String?,
      uses: uses,
      lastUsed: parsedLastUsed,
    );
  }
}
