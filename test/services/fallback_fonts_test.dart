import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/fallback_fonts.dart';

void main() {
  late List<String> laidOut;
  late ChangeNotifier fontsChanged;

  setUp(() {
    laidOut = [];
    fontsChanged = ChangeNotifier();
    FallbackFonts.debugReset();
    FallbackFonts.debugEnabled = true;
    FallbackFonts.debugFontsChanged = fontsChanged;
    FallbackFonts.debugLayout = laidOut.add;
  });

  tearDown(FallbackFonts.debugReset);

  group('needsFallback', () {
    test('is false for what Roboto draws', () {
      for (final c in ['a', 'é', 'ß', 'Ω', 'Ж', '—', '…', '€', '️']) {
        expect(FallbackFonts.needsFallback(c.runes.single), isFalse, reason: c);
      }
    });

    test('is true for the letters of IPA that Roboto lacks', () {
      for (final c in ['ɛ', 'ʁ', 'ɲ', 'ɑ', 'ː', 'ˈ', '\u0361']) {
        expect(FallbackFonts.needsFallback(c.runes.single), isTrue, reason: c);
      }
      for (final c in ['ə', 'ø', 'œ', 'ŋ', '\u0303']) {
        expect(FallbackFonts.needsFallback(c.runes.single), isFalse, reason: c);
      }
    });

    test('is true for Korean, Chinese, Japanese and full-width text', () {
      for (final c in ['안', 'ㄱ', '学', '學', 'か', 'カ', '，', '。', '😀']) {
        expect(FallbackFonts.needsFallback(c.runes.single), isTrue, reason: c);
      }
    });
  });

  test('charactersToLoad keeps each character Roboto lacks once, with the '
      "app's symbols", () {
    final characters = FallbackFonts.charactersToLoad([
      'Hello 안녕',
      '안녕하세요 — 谢谢',
    ]);
    expect(characters.runes.toSet().length, characters.runes.length);
    for (final c in [...'안녕하세요谢'.split(''), '→', '✗']) {
      expect(characters, contains(c));
    }
    for (final c in ['H', ' ', '—']) {
      expect(characters, isNot(contains(c)));
    }
  });

  testWidgets('preload lays the text out and waits for its fonts to settle', (
    tester,
  ) async {
    var done = false;
    FallbackFonts.preload(['감사합니다']).then((_) => done = true);
    await tester.pump();
    expect(laidOut.single, contains('감'));
    expect(done, isFalse);

    fontsChanged.notifyListeners();
    await tester.pump(FallbackFonts.settle ~/ 2);
    expect(done, isFalse, reason: 'more fonts may still come');
    fontsChanged.notifyListeners();
    await tester.pump(FallbackFonts.settle ~/ 2);
    expect(done, isFalse, reason: 'a new font restarts the wait');
    await tester.pump(FallbackFonts.settle);
    expect(done, isTrue);
  });

  testWidgets('preload gives up after the timeout', (tester) async {
    var done = false;
    FallbackFonts.preload(['谢谢']).then((_) => done = true);
    await tester.pump(FallbackFonts.timeout - const Duration(milliseconds: 1));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(done, isTrue);
  });

  testWidgets('preload does not wait again for characters it asked for', (
    tester,
  ) async {
    FallbackFonts.preload(['谢谢']);
    await tester.pump(FallbackFonts.timeout);
    laidOut.clear();

    var done = false;
    FallbackFonts.preload(['谢谢 thanks']).then((_) => done = true);
    await tester.pump();
    expect(done, isTrue);
    expect(laidOut, isEmpty);

    FallbackFonts.preload(['谢谢你']);
    await tester.pump();
    expect(laidOut.single, '你', reason: 'only the new character');
    await tester.pump(FallbackFonts.timeout);
  });

  testWidgets('preload does nothing off the web', (tester) async {
    FallbackFonts.debugEnabled = false;
    var done = false;
    FallbackFonts.preload(['안녕']).then((_) => done = true);
    await tester.pump();
    expect(done, isTrue);
    expect(laidOut, isEmpty);
  });
}
