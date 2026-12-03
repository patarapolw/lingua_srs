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
