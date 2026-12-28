import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/widgets/audio/audio_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Fails to play every recording, or plays it when [works].
class _FakeAudio extends ChangeNotifier implements AudioService {
  _FakeAudio({this.works = false});

  final bool works;
  final played = <String?>[];

  @override
  bool get isPlaying => false;
  @override
  String? get currentlyPlayingKey => null;
  @override
  Future<void> playAudio(
    String? urlOrPath, {
    String? playingKey,
    VoidCallback? onFailed,
  }) async {
    played.add(urlOrPath);
    if (!works) onFailed?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  const message = "Couldn't play the recording";
  const link = 'http://example.com/sushi.mp3';

  Future<void> pumpButton(
    WidgetTester tester,
    _FakeAudio audio, {
    bool compact = true,
  }) => tester.pumpWidget(
    ChangeNotifierProvider<AudioService>.value(
      value: audio,
      child: MaterialApp(
        home: Scaffold(
          body: AudioButton(audioUrl: link, compact: compact),
        ),
      ),
    ),
  );

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('foldable', const Size(750, 832)),
    ('foldable on its side', const Size(832, 750)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('says that a recording failed, on a $name', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      // The test font is about twice as wide as a phone's.
      tester.platformDispatcher.textScaleFactorTestValue = 0.65;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final audio = _FakeAudio();

      await pumpButton(tester, audio);
      await tester.tap(find.byType(AudioButton));
      await tester.pumpAndSettle();

      expect(audio.played, [link]);
      expect(find.text(message), findsOneWidget);
      final text = tester.getRect(find.text(message));
      expect((Offset.zero & size).expandToInclude(text), Offset.zero & size);
      expect(text.height, lessThan(20), reason: 'on one line');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a second failure replaces the message', (tester) async {
    await pumpButton(tester, _FakeAudio(), compact: false);
    await tester.tap(find.byType(AudioButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AudioButton));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);
  });

  testWidgets('says nothing when the recording plays', (tester) async {
    await pumpButton(tester, _FakeAudio(works: true));
    await tester.tap(find.byType(AudioButton));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
  });
}
