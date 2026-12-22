import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/romaji_input.dart';

void main() {
  const input = RomajiInput();

  /// [keys] typed one at a time at the end of the box, each edit turned as
  /// the answer box turns it, then finished when [submit] (Enter).
  String type(String keys, {bool katakana = false, bool submit = false}) {
    var value = TextEditingValue.empty;
    for (final key in keys.split('')) {
      final text = value.text + key;
      value = input.convert(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
        katakana: katakana,
      );
    }
    return submit ? input.finish(value.text, katakana: katakana) : value.text;
  }

  test('turns romaji into hiragana as it is typed', () {
    expect(type('taberu'), 'たべる');
    expect(type('shoku'), 'しょく');
    expect(type('kyou'), 'きょう');
    expect(type('kitte'), 'きって');
    expect(type('ra-men', submit: true), 'らーめん');
    expect(type('Taberu'), 'たべる');
    expect(type('ja'), 'じゃ');
  });

  test('a letter that does not finish a kana waits for the next', () {
    expect(type('k'), 'k');
    expect(type('ky'), 'ky');
    expect(type('kit'), 'きt');
    expect(type('kitt'), 'きtt');
  });

  test('n waits until the next letter says na or ん', () {
    expect(type('kan'), 'かn');
    expect(type('kani'), 'かに');
    expect(type('kanji'), 'かんじ');
    expect(type("kan'i"), 'かんい');
  });

  test('nn is ん at once', () {
    expect(type('honn'), 'ほん');
    expect(type('HONN'), 'ホン');
    expect(type('konnnichiha'), 'こんにちは');
    expect(type('onnna'), 'おんな');
    // As in an input method, `nn` doesn't also start the next kana.
    expect(type('konnichiha'), 'こんいちは');
    expect(type('nnn'), 'んn');
    expect(type('nnnn'), 'んん');
  });

  test('Enter finishes what waits', () {
    expect(type('hon', submit: true), 'ほん');
    expect(type('honn', submit: true), 'ほん');
    expect(type('kit', submit: true), 'きt');
  });

  test('its button says hiragana or katakana', () {
    expect(input.label(), 'あ');
    expect(input.label(katakana: true), 'ア');
  });

  test('one capital, as a keyboard makes after a space, is not katakana', () {
    // It waits for the next letter to say which it starts.
    expect(type('A'), 'A');
    expect(type('Ai'), 'あい');
    expect(type('AI'), 'アイ');
    expect(type('taberu / O'), 'たべる / O');
    expect(type('taberu / Oyogu'), 'たべる / およぐ');
    expect(type('A', submit: true), 'あ');
    expect(type('Ku', submit: true), 'く');
  });

  test('capitals and on\'yomi cards give katakana', () {
    expect(type('SHOKU'), 'ショク');
    expect(type('shoku', katakana: true), 'ショク');
    expect(type('jiki', katakana: true), 'ジキ');
    expect(type('kan', katakana: true, submit: true), 'カン');
  });

  test('punctuation, spaces and kana stay as typed', () {
    expect(type('ta.beru'), 'た.べる');
    expect(type('shoku / jiki'), 'しょく / じき');
    expect(type('たべru'), 'たべる');
    expect(type('学生'), '学生');
  });

  test('text an input method is composing is left alone', () {
    const composing = TextEditingValue(
      text: 'ka',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    expect(input.convert(composing), composing);
  });

  test('typed in the middle, the caret stays after what was typed', () {
    final value = input.convert(
      const TextEditingValue(
        text: 'たka べる',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    expect(value.text, 'たか べる');
    expect(value.selection, const TextSelection.collapsed(offset: 2));
  });
}
