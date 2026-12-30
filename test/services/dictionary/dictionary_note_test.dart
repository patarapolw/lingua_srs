import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/note_formats.dart';
import 'package:lingua_srs/services/dictionary/dictionary_note.dart';

void main() {
  const note = DictionaryNote('jmdict', 'JMdict');

  test('writes a part a line, without those that have no text', () {
    expect(
      note.write('猫', const [
        (DictionaryNote.tags, 'noun'),
        (DictionaryNote.under, ''),
        (DictionaryNote.meaning, ' cat;\n  feline '),
      ]),
      '```jmdict 猫\ntags: noun\nmeaning: cat; feline\n```',
    );
  });

  test('no text can end the block', () {
    final written = note.write('a`b', const [
      (DictionaryNote.meaning, '```\n```'),
      (DictionaryNote.definition, 'after'),
    ]);
    expect(NoteFormats.expand(written), 'JMdict\n\n``` ```\n\nafter');
  });

  test('a block with nothing to say still names its source', () {
    expect(NoteFormats.expand(note.write('猫', const [])), 'JMdict');
  });

  test('reads only the labels it knows', () {
    expect(DictionaryNote.readLine('ipa: /a/'), ('ipa', '/a/'));
    expect(DictionaryNote.readLine('meaning 12: x: y'), ('meaning 12', 'x: y'));
    for (final line in ['ipa', 'note: mine', 'tags 2: x', 'meaning x: y']) {
      expect(DictionaryNote.readLine(line), isNull, reason: line);
    }
  });
}
