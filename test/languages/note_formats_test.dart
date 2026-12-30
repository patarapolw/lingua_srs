import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/note_formats.dart';

void main() {
  test('a Pleco block is shown formatted, the rest as it is', () {
    const notes =
        'Before.\n'
        '\n'
        '```pleco 学生 學生\n'
        'noun 1 student 我是学生。 Wǒ shì xuésheng. I am a student. 2 pupil\n'
        '```\n'
        '\n'
        'After.';

    expect(
      NoteFormats.expand(notes),
      'Before.\n'
      '\n'
      '**noun**\n'
      '\n'
      '1. student\n'
      '   - 我是**学生**。 *Wǒ shì xuésheng.* — I am a student.\n'
      '2. pupil\n'
      '\n'
      'After.',
    );
  });

  test('a dictionary\'s block is shown as paragraphs, the source first', () {
    const notes =
        'Mine.\n'
        '\n'
        '```wiktionary соба́ка\n'
        'tags: noun; Dogs\n'
        'meaning: dog; hound\n'
        'under: animal\n'
        'grammar: соба́ка f anim (plural соба́ки)\n'
        'ipa: [sɐˈbakə]\n'
        'example: собака лает\n'
        'example reading: соба́ка ла́ет\n'
        'example meaning: a dog barks\n'
        'example: злая собака\n'
        'example meaning: beware of the dog\n'
        'measure word: x\n'
        'typed: by hand\n'
        'source: https://en.wiktionary.org/wiki/x#Russian\n'
        'license: CC BY-SA 4.0\n'
        '```\n'
        '\n'
        'IPA: /mine/';

    expect(
      NoteFormats.expand(notes),
      'Mine.\n'
      '\n'
      '[Wiktionary](https://en.wiktionary.org/wiki/x#Russian), CC BY-SA 4.0: '
      'noun; Dogs\n'
      '\n'
      'dog; hound\n'
      '\n'
      'Under: animal\n'
      '\n'
      'соба́ка f anim (plural соба́ки)\n'
      '\n'
      'IPA: [sɐˈbakə]\n'
      '\n'
      'соба́ка ла́ет — a dog barks\n'
      '\n'
      'злая собака — beware of the dog\n'
      '\n'
      'Measure word: x\n'
      '\n'
      'typed: by hand\n'
      '\n'
      'IPA: /mine/',
    );
  });

  test('a dictionary\'s other meanings are numbered', () {
    expect(
      NoteFormats.expand(
        '```krdict 눈\n'
        'definition: An organ.\n'
        'own definition: 기관.\n'
        'meaning 2: eyesight\n'
        'definition 2: The ability to see.\n'
        'meaning 3: look\n'
        'definition 4: Only explained.\n'
        '```',
      ),
      'Korean Basic Dictionary\n\nAn organ.\n\n기관.\n\n'
      '2. eyesight: The ability to see.\n\n3. look\n\n4. Only explained.',
    );
    expect(NoteFormats.expand('```jmdict 猫\ntags: noun\n```'), 'JMdict: noun');
  });

  test('a search has what is shown, not the labels of a block', () {
    const notes = 'mine\n\n```jmdict 猫\nmeaning: cat\n```';
    expect(NoteFormats.searchable(notes), 'mine\n\nJMdict\n\ncat');
    // Pleco's has no labels, and is searched as written.
    const pleco = '```pleco 猫\nnoun cat\n```';
    expect(NoteFormats.searchable(pleco), pleco);
  });

  test('how a word sounds is left out of a dictionary\'s block only', () {
    const own = 'IPA: /mine/\n\n```dart\nipa: /code/\n```';
    expect(
      NoteFormats.withoutSound(
        '```wiktionary maison\ngrammar: maison f\nipa: /mɛ.zɔ̃/\n'
        'license: x\n```\n\n$own',
      ),
      '```wiktionary maison\ngrammar: maison f\nlicense: x\n```\n\n$own',
    );
    // A block that says nothing else stays a block.
    expect(
      NoteFormats.expand(
        NoteFormats.withoutSound('```wiktionary x\nipa: /x/\n```'),
      ),
      'Wiktionary',
    );
  });

  test('a block of another kind stays a code block', () {
    const notes = '```dart\nvoid main() {}\n```';

    expect(NoteFormats.expand(notes), notes);
    expect(NoteFormats.expand('No blocks.'), 'No blocks.');
  });

  test('every block is formatted', () {
    final shown = NoteFormats.expand(
      '```pleco 猫\nnoun cat\n```\n\n```pleco 狗\nnoun dog\n```',
    );

    expect(shown, '**noun**\n\ncat\n\n**noun**\n\ndog');
  });
}
