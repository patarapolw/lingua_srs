import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../support/app_harness.dart';

/// Fails to load every recording.
class _FailingAudio extends FakeAudioService {
  final played = <String?>[];
  var answerSequences = 0;

  @override
  Future<void> playAudio(
    String? urlOrPath, {
    String? playingKey,
    VoidCallback? onFailed,
  }) async {
    played.add(urlOrPath);
    onFailed?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #playAnswerSequence) answerSequences++;
    return super.noSuchMethod(invocation);
  }
}

void main() {
  setUpAppHarness();

  const message = "Couldn't play the recording";

  testWidgets('a review says that a recording failed when asked to play it, '
      'not on autoplay (#643)', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: ja
meaning: en
title: Verbs
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      audio: http://example.com/word.mp3
      examples:
        - target: パンを**食べる**。
          meaning: I eat bread.
          audio: http://example.com/one.mp3
        - target: すしを**食べる**。
          meaning: I eat sushi.
          audio: http://example.com/two.mp3
'''),
    ))!;
    expect(provider.autoplayAudio, isTrue);
    final audio = _FailingAudio();
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>.value(value: audio),
        ],
        child: MaterialApp(home: StudyView(lessonId: lesson.id)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    expect(audio.answerSequences, 1);

    // Changing the sentence plays the new one by itself, as autoplay does.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(audio.played, hasLength(1));
    expect(find.text(message), findsNothing);

    for (final (key, url) in [
      (LogicalKeyboardKey.keyR, 'http://example.com/word.mp3'),
      (LogicalKeyboardKey.keyS, audio.played.single),
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(audio.played.last, url);
      expect(find.text(message), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
    }
  });
}
