import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_json.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_reader.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';

Map<String, Object?> _pinyin(String text, [List<String> tags = const []]) => {
  'zh_pron': text,
  'tags': ['Mandarin', 'Standard-Chinese', 'Pinyin', ...tags],
};

List<Object?> _simplified(String form) => [
  {
    'form': form,
    'tags': ['Simplified-Chinese'],
  },
];

/// As Kaikki's file of one language has them; its raw data has the names
/// alone.
Map<String, Object?> _category(String name) => name.startsWith('zh:')
    ? {'name': name.substring(3), 'orig': name, 'langcode': 'zh'}
    : {'name': name};

/// An example in both scripts, as Kaikki has it: two, one after the other.
/// [at] is where the word is.
List<Object?> _example(
  String traditional,
  String simplified,
  List<int> at,
  String pinyin,
  String english,
) => [
  for (final (text, tag) in [
    (traditional, 'Traditional-Chinese'),
    (simplified, 'Simplified-Chinese'),
  ])
    {
      'type': 'example',
      'text': text,
      'tags': [tag],
      'bold_text_offsets': [at],
      'roman': pinyin,
      'english': english,
    },
];

Map<String, Object?> _entry(
  String word,
  String pos,
  List<Object?> sounds,
  List<Map<String, Object?>> senses, {
  List<Object?> forms = const [],
  List<Object?> categories = const [],
}) => {
  'word': word,
  'lang_code': 'zh',
  'pos': pos,
  'sounds': sounds,
  'forms': forms,
  'senses': senses,
  'categories': categories,
};

/// Entries laid out as Kaikki's Chinese file, with meanings of their own.
final wiktionarySampleEntries = <Map<String, Object?>>[
  _entry(
    '蘋果',
    'noun',
    [
      _pinyin('píngguǒ'),
      _pinyin('pin² go³', ['Sichuanese']),
      {
        'zh_pron': 'ping⁴ gwo²',
        'tags': ['Cantonese', 'Jyutping'],
      },
    ],
    [
      {
        'glosses': ['apple (fruit) (Classifier: 個／个; 顆／颗)'],
        'categories': [
          _category('zh:Fruits'),
          _category('Beginning Mandarin'),
          _category('Pages with 1 entry'),
        ],
        'examples': [
          ..._example(
            '我吃蘋果。',
            '我吃苹果。',
            [2, 4],
            'Wǒ chī píngguǒ.',
            'I eat apples.',
          ),
          {
            'type': 'quotation',
            'text': '那個蘋果很紅。',
            'bold_text_offsets': [
              [2, 4],
            ],
            'english': 'That apple is very red.',
            'ref': 'A novel',
          },
        ],
      },
      {
        'glosses': ['only a Cantonese meaning'],
        'tags': ['Cantonese'],
      },
      {
        'glosses': ['alternative form of 頻果'],
        'tags': ['alt-of', 'alternative'],
      },
    ],
    forms: _simplified('苹果'),
  ),
  _entry(
    '垃圾',
    'noun',
    [
      _pinyin('lājī', ['Mainland-China']),
      _pinyin('lèsè', ['Taiwan']),
    ],
    [
      {
        'glosses': ['garbage; rubbish; trash'],
        'examples': [
          {
            'type': 'example',
            'text': '扔垃圾',
            'tags': ['Traditional-Chinese', 'Simplified-Chinese'],
            'bold_text_offsets': [
              [1, 3],
            ],
            'roman': 'rēng lājī',
            'english': 'to litter',
          },
          // Another variety's, though not tagged so.
          {
            'type': 'example',
            'text': '垃圾食品',
            'bold_text_offsets': [
              [0, 2],
            ],
            'roman': '⁶la-shi',
            'english': 'junk food',
          },
        ],
      },
      {
        'glosses': ['junk messages; spam'],
        'tags': ['neologism', 'Internet'],
      },
    ],
  ),
  _entry(
    '打',
    'verb',
    [_pinyin('dǎ (da³)')],
    [
      {
        'glosses': ['to hit; to strike', 'to play (a drum; a gong)'],
        'tags': ['transitive'],
      },
    ],
  ),
  // Its simplified form is only in the words with it.
  _entry(
    '馬',
    'character',
    [_pinyin('mǎ (ma³)')],
    [
      {
        'glosses': ['horse'],
        'categories': [_category('Elementary Mandarin')],
      },
    ],
  ),
  _entry(
    '馬上',
    'adv',
    [_pinyin('mǎshàng')],
    [
      {
        'glosses': ['at once; immediately'],
      },
    ],
    forms: _simplified('马上'),
  ),
  _entry(
    '行',
    'verb',
    [_pinyin('xíng')],
    [
      {
        'glosses': ['to walk'],
      },
    ],
  ),
  _entry(
    '行',
    'noun',
    [_pinyin('háng')],
    [
      {
        'glosses': ['row; line'],
      },
    ],
  ),
  // A phrase's simplified form has no tags.
  _entry(
    '一見鍾情',
    'phrase',
    [_pinyin('yījiànzhōngqíng')],
    [
      {
        'glosses': ['to fall in love at first sight'],
        'tags': ['idiomatic'],
        'categories': [_category('Mandarin chengyu')],
      },
    ],
    forms: [
      {'form': '一见钟情'},
    ],
  ),
  // Not Mandarin, not a word in Han characters, not Chinese, no meaning.
  _entry(
    '嘢',
    'noun',
    [
      {
        'zh_pron': 'je⁵',
        'tags': ['Cantonese', 'Jyutping'],
      },
    ],
    [
      {
        'glosses': ['thing'],
      },
    ],
  ),
  _entry(
    'A',
    'verb',
    [_pinyin('ēi')],
    [
      {
        'glosses': ['to take'],
      },
    ],
  ),
  {
    ..._entry(
      '水',
      'noun',
      [_pinyin('shuǐ')],
      [
        {
          'glosses': ['water'],
        },
      ],
    ),
    'lang_code': 'ja',
  },
  {
    'word': '苹果',
    'lang_code': 'zh',
    'pos': 'noun',
    'redirects': ['蘋果'],
    'senses': [
      {
        'tags': ['no-gloss'],
      },
    ],
  },
  // Enough fruits for the subject to be a tag.
  for (var number = 0; number < 20; number++)
    _entry(
      '果${String.fromCharCode(0x4E00 + number)}',
      'noun',
      [_pinyin('guǒ $number')],
      [
        {
          'glosses': ['fruit $number'],
          'categories': [
            _category('zh:Fruits'),
            _category('zh:Rare things'),
          ].take(number == 0 ? 2 : 1).toList(),
        },
      ],
    ),
];

/// [entries] read as `tool/wiktionary/build.dart` reads them.
(WiktionaryHeader, List<WiktionaryEntry>) readWiktionary(
  Iterable<Map<String, Object?>> entries, [
  WiktionaryReader? language,
]) {
  final reader = language ?? MandarinWiktionaryJson();
  entries.map(jsonEncode).forEach(reader.add);
  return reader.build(date: '2026-10-30');
}

final (WiktionaryHeader, List<WiktionaryEntry>) wiktionarySample =
    readWiktionary(wiktionarySampleEntries);

/// A [sample], Mandarin's by default, as the file the app downloads.
Uint8List wiktionarySampleFile([
  (WiktionaryHeader, List<WiktionaryEntry>)? sample,
]) {
  final (header, entries) = sample ?? wiktionarySample;
  return Uint8List.fromList(
    gzip.encode(
      utf8.encode('${WiktionaryFormat.encode(header, entries).join('\n')}\n'),
    ),
  );
}

/// A store that keeps its file in memory, and downloads the sample with no
/// network.
class MemoryWiktionaryStore extends WiktionaryStore {
  MemoryWiktionaryStore({
    this.kept,
    bool offline = false,
    WiktionaryLanguage source = WiktionaryLanguage.mandarin,
    (WiktionaryHeader, List<WiktionaryEntry>)? sample,
  }) : super(
         source,
         newClient: () => MockClient((request) async {
           if (offline) throw http.ClientException('offline');
           expect(
             request.url.pathSegments.last,
             startsWith('${source.file}-1.'),
           );
           final file = wiktionarySampleFile(sample);
           return request.url.path.endsWith('.gz')
               ? http.Response.bytes(file, 200)
               : http.Response(
                   jsonEncode({
                     'format': WiktionaryHeader.format,
                     'date': '2026-10-30',
                     'bytes': file.length,
                     'sha256': sha256.convert(file).toString(),
                   }),
                   200,
                 );
         }),
       );

  Uint8List? kept;

  @override
  Future<Uint8List?> read() async => kept;

  @override
  Future<void> write(Uint8List bytes) async => kept = bytes;

  @override
  Future<void> remove() async => kept = null;
}
