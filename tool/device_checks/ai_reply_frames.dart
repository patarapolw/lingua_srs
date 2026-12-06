// Times frames of asking AI about a card in review, on the real library,
// with sync off (#411): opening a review, opening Ask AI on the first card,
// sending a question, and a reply streamed in and saved. DeepSeek is faked:
// the reply is a fixed answer of about 4,000 characters with example
// sentences, sent in small pieces through DeepSeekService.newClient, so no
// request leaves the machine and no API key is needed. The check fails if
// the reply was not saved, and reports how many requests the fake answered.
//
// It reads and writes the app's real data (the chat is saved), so back it
// up first and restore it after, with windows_data.sh (AGENTS.md,
// "Automated device checks"):
//
//   tool/device_checks/windows_data.sh backup
//   flutter drive --profile -d windows --endless-trace-buffer //     --driver=tool/device_checks/driver.dart //     --target=tool/device_checks/ai_reply_frames.dart
//   tool/device_checks/windows_data.sh restore
//
// The times are printed on an AI_REPLY_FRAMES line and written to
// build/integration_response_data.json. worstUiFrameMs is the UI thread's
// longest frame in each step, read from the timeline: what the performance
// log calls a frame's build. Without --endless-trace-buffer the timeline
// drops the early steps. With --dart-define=TRACE=true it also saves the
// timeline, with every widget's build, layout and paint, for finding what
// the time goes on.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' show Timeline;

import 'package:flutter/rendering.dart'
    show debugProfileLayoutsEnabled, debugProfilePaintsEnabled;
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lingua_srs/main.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/coalescing_preferences_store.dart';
import 'package:lingua_srs/services/storage/timed_preferences_store.dart';
import 'package:lingua_srs/services/sync/sync_engine.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The app's provider with sync turned off, and a key for the fake AI.
class _NoSyncProvider extends AppProvider {
  @override
  Future<SyncResult?> syncNow() async => null;

  @override
  String get deepSeekApiKey => 'fake-key-for-the-check';
}

/// Whether to record a timeline, with every widget's build:
/// `--dart-define=TRACE=true`.
const _trace = bool.fromEnvironment('TRACE');

/// The fake answer: Markdown like a real one, with an `examples:` block.
final _answer = [
  for (var i = 1; i <= 12; i++) ...[
    '### Point $i\n',
    'This word is used in **everyday speech**, and here is a longer '
        'explanation of how it differs from similar words, with *emphasis* '
        'and a list:\n',
    '- first use, in a sentence about daily life;\n',
    '- second use, more formal, found in writing;\n',
    '- third use, in set phrases.\n\n',
  ],
  'Example sentences:\n\n',
  '```yaml\nexamples:\n',
  for (var i = 1; i <= 5; i++)
    '  - target: "Example sentence number $i for the check."\n'
        '    translation: "Translation of example $i."\n',
  '```\n',
].join();

/// How many requests reached the fake DeepSeek.
var _fakeCalls = 0;

/// A fake DeepSeek: the answer streamed in pieces of about 60 characters,
/// [pieceDelay] apart, and three suggested questions.
http.Client _fakeDeepSeek(Duration pieceDelay) => MockClient.streaming((
  request,
  body,
) async {
  _fakeCalls++;
  final json = jsonDecode(await body.bytesToString()) as Map<String, dynamic>;
  if (json['stream'] != true) {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final content = jsonEncode({
      'questions': ['How formal is it?', 'Is it used in writing?', 'Why?'],
    });
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': content},
              },
            ],
          }),
        ),
      ),
      200,
    );
  }
  Stream<List<int>> events() async* {
    for (var start = 0; start < _answer.length; start += 60) {
      await Future<void>.delayed(pieceDelay);
      final piece = _answer.substring(
        start,
        (start + 60).clamp(0, _answer.length),
      );
      final event = {
        'choices': [
          {
            'delta': {'content': piece},
          },
        ],
      };
      yield utf8.encode('data: ${jsonEncode(event)}\n\n');
    }
    yield utf8.encode('data: [DONE]\n\n');
  }

  return http.StreamedResponse(events(), 200);
});

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AI reply frames on the real library', (tester) async {
    CoalescingPreferencesStore.install();
    TimedPreferencesStore.install();
    final provider = _NoSyncProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => AudioService()),
        ],
        child: const LinguaSrsApp(),
      ),
    );
    for (var i = 0; i < 600 && provider.isLoading; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(provider.isLoading, isFalse, reason: 'library never loaded');
    await tester.pumpAndSettle();
    expect(find.byType(LessonListView), findsOneWidget);
    if (provider.autoplayAudio) provider.toggleAutoplay();
    await tester.pumpAndSettle();

    // What opening a chat with no messages costs (#416): the "Earlier
    // discussions" lookup for words with no chat, averaged.
    final related = _relatedLookupMs(provider);

    final client = _fakeDeepSeek(const Duration(milliseconds: 30));
    // Every DeepSeek call the app makes goes to the fake one.
    DeepSeekService.newClient = () => client;
    var saved = false;
    var openedChatMessages = -1;

    Future<void> ask() async {
      final navigator = Navigator.of(
        tester.element(find.byType(LessonListView)),
      );
      Timeline.instantSync('check: open review');
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const StudyView()),
      );
      await tester.pumpAndSettle();

      // Ask AI is in the ⋮ menu, once the answer shows.
      await tester.tap(find.textContaining('Show Answer').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More').first);
      await tester.pumpAndSettle();
      Timeline.instantSync('check: open chat');
      await tester.tap(find.text('Ask AI').last);
      await tester.pumpAndSettle();
      expect(find.byType(AiDiscussionDialog), findsOneWidget);
      // Whether the chat opened had messages: one without runs the
      // "Earlier discussions" lookup as it opens.
      openedChatMessages = provider
          .getAiDiscussion(
            tester
                .widget<AiDiscussionDialog>(find.byType(AiDiscussionDialog))
                .discussionId,
          )
          .length;
      final before = provider.aiDiscussions.values.fold<int>(
        0,
        (sum, messages) => sum + messages.length,
      );

      // Typed through the field's controller: enterText does not reach
      // the field in a driven app.
      tester
              .widget<TextField>(
                find.descendant(
                  of: find.byType(AiDiscussionDialog),
                  matching: find.byType(TextField),
                ),
              )
              .controller!
              .text =
          'How is this word used? (device check)';
      await tester.pump();
      debugPrint('AI_REPLY_STEP send, messages before: $before');
      Timeline.instantSync('check: send');
      await tester.tap(find.byTooltip('Send question'));
      // Frames on the real clock until the reply is saved, then the
      // suggestions after it.
      var streaming = false;
      for (var i = 0; i < 2000; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final count = provider.aiDiscussions.values.fold<int>(
          0,
          (sum, messages) => sum + messages.length,
        );
        if (!streaming && count >= before + 1) {
          streaming = true;
          Timeline.instantSync('check: stream');
        }
        if (count >= before + 2) {
          saved = true;
          Timeline.instantSync('check: saved');
          break;
        }
      }
      final errors = find.textContaining('Could not');
      debugPrint(
        'AI_REPLY_STEP after reply: saved $saved, streaming $streaming, '
        'errors ${[for (final e in errors.evaluate()) (e.widget as Text).data]}',
      );
      final end = DateTime.now().add(const Duration(seconds: 3));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      Timeline.instantSync('check: close');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    }

    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> frames) => timings.addAll(frames);
    SchedulerBinding.instance.addTimingsCallback(collect);
    if (_trace) {
      debugProfileBuildsEnabled = true;
      debugProfileLayoutsEnabled = true;
      debugProfilePaintsEnabled = true;
    }
    final timeline = await binding.traceTimeline(
      ask,
      streams: _trace ? const ['all'] : const ['Dart', 'Embedder'],
    );
    final events = [
      for (final event in timeline.traceEvents!)
        if (event.json!['ts'] is int) event.json!,
    ];
    final uiFrames = _uiFramesBySteps(events);
    await tester.pump(const Duration(seconds: 1));
    SchedulerBinding.instance.removeTimingsCallback(collect);

    double worst(Iterable<double> ms) => ms.fold(0.0, (a, b) => a > b ? a : b);
    String ms(double value) => value.toStringAsFixed(1);
    final buildMs = [
      for (final frame in timings) frame.buildDuration.inMicroseconds / 1000,
    ];
    final report = {
      if (_trace) 'timeline': timeline.toJson(),
      'relatedLookupMs': related,
      'openedChatMessages': openedChatMessages,
      'replySaved': saved,
      'fakeDeepSeekCalls': _fakeCalls,
      'answerChars': _answer.length,
      'worstUiFrameMs': {
        for (final MapEntry(:key, :value) in uiFrames.entries)
          key: ms(worst(value)),
      },
      'uiFramesOver50Ms': {
        for (final MapEntry(:key, :value) in uiFrames.entries)
          key: value.where((frame) => frame > 50).length,
      },
      'uiFrames': {
        for (final MapEntry(:key, :value) in uiFrames.entries)
          key: value.length,
      },
      'engineFrames': buildMs.length,
      'engineBuildsOver16Ms': buildMs.where((b) => b > 16).length,
      'worstEngineBuildMs': ms(worst(buildMs)),
    };
    binding.reportData = report;
    expect(saved, isTrue, reason: 'the fake reply was never saved');
    debugPrint('AI_REPLY_FRAMES ${{...report}..remove('timeline')}');
  });
}

/// The UI thread's frames (`Animator::BeginFrame`) in [events], in
/// milliseconds, by the step of the check they fall in: the steps are the
/// `check: …` marks.
Map<String, List<double>> _uiFramesBySteps(List<Map<String, dynamic>> events) {
  events.sort((a, b) => (a['ts'] as int).compareTo(b['ts'] as int));
  final frames = <String, List<double>>{};
  var step = 'before';
  final begun = <Object?, int>{};
  for (final event in events) {
    final name = event['name'];
    if (name is String && name.startsWith('check: ')) {
      step = name.substring('check: '.length);
    }
    if (name != 'Animator::BeginFrame') continue;
    final thread = event['tid'];
    if (event['ph'] == 'B') {
      begun[thread] = event['ts'] as int;
    } else if (event['ph'] == 'E') {
      final start = begun.remove(thread);
      if (start == null) continue;
      frames
          .putIfAbsent(step, () => [])
          .add(((event['ts'] as int) - start) / 1000);
    }
  }
  return frames;
}

/// Milliseconds the "Earlier discussions" lookup of a chat with no messages
/// takes (`AppProvider.relatedAiDiscussions`, #416), on average over up to
/// 20 words that have no chat.
Map<String, String> _relatedLookupMs(AppProvider provider) {
  final chats = provider.aiDiscussions;
  final ids = [
    for (final lesson in provider.activeLessons)
      for (final vocab in lesson.vocabularies)
        if (!chats.containsKey(AiDiscussionIds.forVocab(vocab.id))) vocab.id,
  ].take(20).toList();
  if (ids.isEmpty) return const {};
  final stopwatch = Stopwatch()..start();
  for (final id in ids) {
    provider.relatedAiDiscussions(AiDiscussionIds.forVocab(id));
  }
  final ms = stopwatch.elapsedMicroseconds / 1000 / ids.length;
  return {
    'average': ms.toStringAsFixed(1),
    'words': '${ids.length}',
    'chats': '${chats.length}',
  };
}
