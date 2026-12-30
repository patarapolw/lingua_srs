import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/dictionary/dictionary_file.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';

import '../../../support/wiktionary_sample.dart';
import '../../../support/wiktionary_words_sample.dart';

void main() {
  List<WiktionaryEntry> read(String code, List<Map<String, Object?>> entries) =>
      readWiktionary(entries, WiktionaryWordsJson(code)).$2;

  /// The texts of the examples of [word], whose sentence is [text].
  String marked(String code, String word, String text, [List<List<int>>? at]) =>
      read(code, [
        wordEntry(code, word, 'verb', [
          {
            'glosses': ['meaning'],
            'examples': [wordExample(text, 'English', at)],
          },
        ]),
      ]).single.senses.single.examples.single.text;

  Map<String, Object?> glossed(String gloss, [List<String> tags = const []]) =>
      {
        'glosses': [gloss],
        'tags': tags,
      };

  test('leaves out inflected forms, tagged or only worded as one', () {
    final entries = read('it', [
      wordEntry('it', 'limitare', 'verb', [glossed('to limit')]),
      wordEntry('it', 'limita', 'verb', [
        glossed('inflection of limitare', ['form-of']),
      ]),
      wordEntry('it', 'limitarono', 'verb', [
        glossed('third-person plural past historic of limitare'),
      ]),
      wordEntry('it', 'limitandolo', 'verb', [
        glossed('compound of limitando, the gerund of limitare, with lo'),
      ]),
      wordEntry('it', 'limiti', 'noun', [
        glossed('only used in senza limiti'),
        glossed('alternative form of limite', ['alt-of', 'alternative']),
      ]),
      wordEntry('it', 'io', 'pron', [
        glossed('first-person singular pronoun: I'),
      ]),
      wordEntry('it', 'attrice', 'noun', [
        glossed('feminine equivalent of attore'),
      ]),
    ]);
    expect(
      [for (final entry in entries) entry.word],
      ['limitare', 'io', 'attrice'],
    );
  });

  test('leaves out names, parts of words, letters and other scripts', () {
    final entries = read('vi', [
      wordEntry('vi', 'Hà Nội', 'name', [glossed('Hanoi')]),
      wordEntry('vi', 'bất', 'prefix', [glossed('un-')]),
      wordEntry('vi', '家', 'noun', [glossed('home')]),
      wordEntry('vi', 'A', 'noun', [glossed('bishop')]),
      wordEntry('vi', 'e', 'noun', [
        glossed('The name of the Latin script letter E.'),
      ]),
      wordEntry('vi', 'y', 'noun', [glossed('medicine')]),
      wordEntry('fr', 'et', 'conj', [glossed('and')]),
    ]);
    expect([for (final entry in entries) entry.word], ['y']);
  });

  test('emphasizes a conjugated or split word where Wiktionary does', () {
    expect(
      marked('de', 'anfangen', 'Morgen fangen wir an.', [
        [7, 13],
        [18, 20],
      ]),
      'Morgen **fangen** wir **an**.',
    );
    // In characters, not UTF-16 units.
    expect(
      marked('es', 'ir', '🙂 Voy.', [
        [2, 5],
      ]),
      '🙂 **Voy**.',
    );
  });

  test('leaves out what is found inside other words, unless it is all', () {
    expect(
      marked('de', 'in', 'Kinder sind in Berlin.', [
        [1, 3],
        [8, 10],
        [12, 14],
        [19, 21],
      ]),
      'Kinder sind **in** Berlin.',
    );
    expect(
      marked('de', 'Helium', 'Heliumballon', [
        [0, 6],
      ]),
      '**Helium**ballon',
    );
  });

  test('takes the word itself when the emphasis misses it', () {
    // Past the end, on another word, or not there.
    for (final at in [
      [
        [37, 44],
      ],
      [
        [0, 2],
      ],
      null,
    ]) {
      expect(
        marked('de', 'Ärger', 'Es wird Ärger geben.', at),
        'Es wird **Ärger** geben.',
      );
    }
    // Not found as it is written, so it is only for the notes.
    expect(marked('es', 'fijar', 'tweet fijado'), 'tweet fijado');
  });

  test('keeps no quotation, and three examples at most, marked ones first', () {
    final sense = read('fr', [
      wordEntry('fr', 'aller', 'verb', [
        {
          'glosses': ['to go'],
          'examples': [
            wordExample('Il alla.', 'He went.', [
              [3, 7],
            ], 'quotation'),
            wordExample('On y va ?', 'Shall we?'),
            for (var number = 0; number < 3; number++)
              wordExample('Je vais $number.\nOui.', 'I go.', [
                [3, 7],
              ]),
          ],
        },
      ]),
    ]).single.senses.single;
    expect(
      [for (final example in sense.examples) example.text],
      ['Je **vais** 0. Oui.', 'Je **vais** 1. Oui.', 'Je **vais** 2. Oui.'],
    );
  });

  test('Russian is written plain, with its stress as the reading', () {
    Map<String, Object?> lock(String form, String gloss) => wordEntry(
      'ru',
      'замок',
      'noun',
      [
        {
          'glosses': [gloss],
          'examples': [
            wordExample('большо́й $form', 'a big one', [
              [9, 15],
            ]),
          ],
        },
      ],
      headword: '$form • (zamok) m inan (genitive замка*)',
      forms: [
        {
          'form': form,
          'tags': ['canonical'],
        },
      ],
    );
    final entries = read('ru', [
      lock('за́мок', 'castle'),
      lock('замо́к', 'lock'),
    ]);
    expect([for (final e in entries) e.word], ['замок', 'замок']);
    expect([for (final e in entries) e.reading], ['за́мок', 'замо́к']);
    final sense = entries.first.senses.single;
    expect(sense.grammar, 'за́мок m inan (genitive замка)');
    expect(sense.examples.single.text, 'большой **замок**');
    expect(sense.examples.single.reading, 'большо́й за́мок');
  });

  test('keeps the headword\'s line and labels, cut when very long', () {
    WiktionarySense sense(String headword) => read('fr', [
      wordEntry('fr', 'chat', 'noun', [
        {
          'raw_glosses': ['(Internet) chat (online discussion)'],
          'glosses': ['chat (online discussion)'],
        },
      ], headword: headword),
    ]).single.senses.single;
    expect(sense('chat m (plural chats)').grammar, 'chat m (plural chats)');
    expect(sense('chat').grammar, '');
    expect(sense('chat').labelled, '(Internet) chat (online discussion)');
    final long = sense('chat m (plural ${'chats, ' * 40}chats)').grammar;
    expect(long.length, lessThan(180));
    expect(long, endsWith('chats, …)'));
  });

  test('Vietnamese keeps a word\'s classifiers', () {
    final sense = read('vi', [
      wordEntry(
        'vi',
        'nhà',
        'noun',
        [glossed('house')],
        headword: 'nhà • (茄, 茹)',
        forms: [
          for (final (form, tag) in [
            ('茄', 'CJK'),
            ('cái', 'classifier'),
            ('căn', 'classifier'),
          ])
            {
              'form': form,
              'tags': [tag],
            },
        ],
      ),
    ]).single.senses.single;
    expect(sense.grammar, 'Classifier: cái, căn');
  });

  test('tags say example, part of speech and subject', () {
    final (header, entries) = wordsSample('es');
    expect(entries.first.senses.single.tags, [
      'example:any',
      'partOfSpeech:verb',
    ]);
    // The file's order says which goes first (wiktionary_word_use_test).
    expect(entries.first.rank, WiktionaryRank.others);
    expect(entries.last.senses.single.tags, [
      'partOfSpeech:noun',
      'subject:Foods',
    ]);
    expect(
      {for (final tag in header.tags) tag.kind},
      {
        WiktionaryTagKind.example,
        WiktionaryTagKind.partOfSpeech,
        WiktionaryTagKind.subject,
      },
    );
  });

  group('how a word sounds', () {
    String sound(String code, List<(String, List<String>, String?)> sounds) =>
        read(code, [
          wordEntry(
            code,
            'xword',
            'noun',
            [glossed('meaning')],
            sounds: [
              {'audio': 'x.ogg'},
              for (final (ipa, tags, note) in sounds)
                {'ipa': ipa, 'tags': tags, 'note': ?note},
            ],
          ),
        ]).single.senses.single.sound;

    test('is the first without a label, or with that of the standard', () {
      for (final (code, sounds, expected) in [
        (
          'fr',
          [('/fabl/', <String>[], null), ('/fɑbl/', <String>[], null)],
          '/fabl/',
        ),
        (
          'fr',
          [
            ('/tã/', ['Quebec'], null),
            ('/tɑ̃/', ['France'], null),
          ],
          '/tɑ̃/',
        ),
        (
          'fr',
          [
            ('/ʃjɛ̃/', ['Belgium', 'France'], null),
          ],
          '/ʃjɛ̃/',
        ),
        (
          'de',
          [('[zy.no-]', <String>[], null), ('/zynoˈnyːm/', <String>[], null)],
          '/zynoˈnyːm/',
        ),
      ]) {
        expect(sound(code, sounds), expected);
      }
    });

    test('is empty when only another region or kind of speech has one', () {
      expect(
        sound('fr', [
          ('/tã/', ['Quebec'], null),
        ]),
        '',
      );
      expect(
        sound('fr', [
          ('/x/', ['Belgium'], null),
        ]),
        '',
      );
      expect(
        sound('fr', [
          ('/x/', ['France', 'informal'], null),
        ]),
        '',
      );
      expect(sound('fr', [('/ʁɔz/', const [], 'Meridional')]), '');
      expect(sound('fr', const []), '');
    });

    test('is not given where there is more than one standard', () {
      for (final code in ['es', 'pt', 'vi']) {
        expect(sound(code, [('/x/', const [], null)]), '');
      }
    });

    test('is of each part of speech, as Italian ancora', () {
      final entries = read('it', [
        for (final (pos, ipa) in [
          ('adv', '/anˈko.ra/'),
          ('noun', '/ˈan.ko.ra/'),
        ])
          wordEntry(
            'it',
            'ancora',
            pos,
            [glossed('meaning')],
            sounds: [
              {'ipa': ipa},
            ],
          ),
      ]);
      expect(
        [for (final sense in entries.single.senses) sense.sound],
        ['/anˈko.ra/', '/ˈan.ko.ra/'],
      );
    });

    test('is kept by the file, with no other text beside it', () {
      final (header, entries) = readWiktionary([
        wordEntry(
          'fr',
          'eau',
          'noun',
          [glossed('water')],
          sounds: [
            {'ipa': '/o/'},
          ],
        ),
      ], WiktionaryWordsJson('fr'));
      final [_, line] = WiktionaryFormat.encode(header, entries).toList();
      final row = DictionaryFile.rows(line).single;
      final back = WiktionaryFormat.entry(row, header.tags).senses.single;
      expect(back.sound, '/o/');
      expect(back.labelled, '');
    });
  });
}
