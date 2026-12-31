/// DeepSeek chat client for quiz discussions.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/ai_discussion_message.dart';

class DeepSeekService {
  /// Makes the client a call uses when it is given none. A device check
  /// (`tool/device_checks/ai_reply_frames.dart`) puts a fake DeepSeek here,
  /// so the app's own chat calls it without going online. Nothing else
  /// sets it.
  static http.Client Function() newClient = http.Client.new;

  /// The model every request asks for, without its thinking mode, which is on
  /// by default: an answer would start later and cost more, and `temperature`
  /// would do nothing (#705).
  static const _model = {
    'model': 'deepseek-flash',
    'thinking': {'type': 'disabled'},
  };

  /// https://api-docs.deepseek.com/api/create-chat-completion/
  static final Uri _chatCompletionsUri = Uri.https(
    'api.deepseek.com',
    '/chat/completions',
  );

  /// The answer to [messages], in the pieces it arrives in. Throws if it ends
  /// before DeepSeek says it is finished, so part of an answer isn't taken for
  /// all of it; for one that reached the token limit, that is a
  /// [DeepSeekTruncatedException] after its last piece.
  static Stream<String> replyStream({
    required String apiKey,
    required List<AiDiscussionMessage> messages,
    http.Client? client,
  }) async* {
    final trimmedApiKey = apiKey.trim();
    if (trimmedApiKey.isEmpty) {
      throw ArgumentError.value(apiKey, 'apiKey', 'API key cannot be empty.');
    }

    final requestClient = client ?? newClient();
    try {
      final request = http.Request('POST', _chatCompletionsUri)
        ..headers.addAll({
          'Authorization': 'Bearer $trimmedApiKey',
          'Content-Type': 'application/json',
          'Accept': 'text/event-stream',
        })
        ..body = jsonEncode({
          ..._model,
          'stream': true,
          'messages': messages.map((message) => message.toJson()).toList(),
        });

      final response = await requestClient
          .send(request)
          .timeout(const Duration(seconds: 60));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.stream.bytesToString().timeout(
          const Duration(seconds: 60),
        );
        if (response.statusCode == 401) {
          throw const DeepSeekException.rejectedKey();
        }
        throw DeepSeekException(
          'DeepSeek request failed (${response.statusCode}): $body',
          statusCode: response.statusCode,
        );
      }

      var receivedContent = false;
      var done = false;
      String? finishReason;
      await for (final line
          in response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .timeout(const Duration(seconds: 60))) {
        if (!line.startsWith('data:')) continue;
        final data = line.substring(5).trim();
        if (data.isEmpty) continue;
        if (data == '[DONE]') {
          done = true;
          break;
        }

        final decoded = jsonDecode(data);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException(
            'DeepSeek returned an invalid stream event.',
          );
        }
        if (decoded['error'] != null) {
          throw DeepSeekException(
            'DeepSeek request failed: ${decoded['error']}',
          );
        }
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty || choices.first is! Map) {
          continue;
        }
        final delta = choices.first['delta'];
        final content = delta is Map ? delta['content'] : null;
        if (content is String && content.isNotEmpty) {
          receivedContent = true;
          yield content;
        }
        if (choices.first['finish_reason'] case final String reason) {
          finishReason = reason;
        }
      }

      if (finishReason == 'insufficient_system_resource') {
        throw const DeepSeekException(
          'DeepSeek was too busy to finish its answer.',
        );
      }
      if (!done && finishReason == null) {
        throw const DeepSeekException(
          'The connection closed before the answer was finished.',
        );
      }
      if (!receivedContent) {
        throw const FormatException('DeepSeek returned an empty answer.');
      }
      if (finishReason == 'length') throw const DeepSeekTruncatedException();
    } finally {
      if (client == null) requestClient.close();
    }
  }

  /// One non-streaming request whose reply is a JSON object, returned as text.
  static Future<String> completeJson({
    required String apiKey,
    required List<AiDiscussionMessage> messages,
    int maxTokens = 4096,
    http.Client? client,
  }) async {
    final trimmedApiKey = apiKey.trim();
    if (trimmedApiKey.isEmpty) {
      throw ArgumentError.value(apiKey, 'apiKey', 'API key cannot be empty.');
    }
    final requestClient = client ?? newClient();
    try {
      final response = await requestClient
          .post(
            _chatCompletionsUri,
            headers: {
              'Authorization': 'Bearer $trimmedApiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              ..._model,
              'stream': false,
              'temperature': 0,
              'max_tokens': maxTokens,
              'response_format': {'type': 'json_object'},
              'messages': messages.map((m) => m.toJson()).toList(),
            }),
          )
          .timeout(const Duration(seconds: 60));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode == 401) {
          throw const DeepSeekException.rejectedKey();
        }
        throw DeepSeekException(
          'DeepSeek request failed (${response.statusCode}): ${response.body}',
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final choices = decoded is Map ? decoded['choices'] : null;
      final first = choices is List && choices.isNotEmpty
          ? choices.first
          : null;
      final message = first is Map ? first['message'] : null;
      final content = message is Map ? message['content'] : null;
      if (first is Map && first['finish_reason'] == 'length') {
        throw const DeepSeekTruncatedException();
      }
      if (content is! String || content.trim().isEmpty) {
        throw const FormatException('DeepSeek returned an empty answer.');
      }
      return content;
    } finally {
      if (client == null) requestClient.close();
    }
  }
}

class DeepSeekException implements Exception {
  final String message;
  final int? statusCode;

  const DeepSeekException(this.message, {this.statusCode});

  /// DeepSeek does not accept the API key.
  const DeepSeekException.rejectedKey()
    : message =
          'DeepSeek rejected your API key. Enter a new API key in Settings to '
          'use AI again.',
      statusCode = 401;

  bool get isAuthError => statusCode == 401;

  @override
  String toString() => message;
}

/// The answer hit the token limit, so it is cut off.
class DeepSeekTruncatedException extends DeepSeekException {
  const DeepSeekTruncatedException()
    : super(
        'DeepSeek stopped before finishing its answer (token limit reached).',
      );
}
