import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_json.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_store.dart';

Map<String, Object?> _feat(String att, String val) => {'att': att, 'val': val};

/// A sense as krdict's export writes one: its English equivalent among
/// other languages', and its examples by type (`문장`, `구`, `대화`).
Map<String, Object?> _sense(
  int number,
  String korean, {
  String? english,
  String? definition,
  List<(String, List<String>)> examples = const [],
}) => {
  'Equivalent': [
    {
      'feat': [
        _feat('language', '몽골어'),
        _feat('lemma', 'зах'),
        _feat('definition', '…'),
      ],
    },
    if (english != null)
      {
        'feat': [
          _feat('language', '영어'),
          _feat('lemma', english),
          _feat('definition', definition ?? ''),
        ],
      },
  ],
  if (examples.isNotEmpty)
    'SenseExample': [
      for (final (type, lines) in examples)
        {
          'feat': [
            _feat('type', type),
            for (final line in lines) _feat('example', line),
          ],
        },
    ],
  'att': 'id',
  // A single `feat` is often the item alone, not a list of one.
  'feat': _feat('definition', korean),
  'val': '$number',
};

Map<String, Object?> _entry(
  int id,
  String word, {
  String? level,
  String pos = '명사',
  String unit = '단어',
  String? meaning,
  String? topic,
  String? origin,
  List<String> forms = const [],
  required List<Map<String, Object?>> senses,
}) => {
  'Lemma': {'feat': _feat('writtenForm', word)},
  if (forms.isNotEmpty)
    'WordForm': [
      {
        'feat': [_feat('type', '발음'), _feat('pronunciation', word)],
      },
      for (final form in forms)
        {
          'feat': [_feat('type', '활용'), _feat('writtenForm', form)],
        },
    ],
  'Sense': senses.length == 1 ? senses.single : senses,
  'att': 'id',
  'feat': [
    _feat('homonym_number', '0'),
    _feat('lexicalUnit', unit),
    _feat('partOfSpeech', pos),
    if (level != null) _feat('vocabularyLevel', level),
    if (meaning != null) _feat('semanticCategory', meaning),
    if (topic != null) _feat('subjectCategiory', topic),
    if (origin != null) _feat('origin', origin),
  ],
  'val': '$id',
};

Map<String, Object?> _file(List<Map<String, Object?>> entries) => {
  'LexicalResource': {
    'GlobalInformation': {
      'feat': [
        _feat('label', '한국어기초사전 - 국립국어원 제공'),
        _feat('creationDate', '2026/12/19 12:37:01'),
      ],
    },
    'Lexicon': {'LexicalEntry': entries},
  },
};

/// A few entries in two files, as krdict's export writes them.
final krdictSampleFiles = [
  _file([
    _entry(
      1001,
      '학생',
      level: '초급',
      meaning: '교육 > 교수 학습 주체',
      topic: '학교생활',
      origin: '學生',
      senses: [
        _sense(
          1,
          '학교에 다니면서 공부하는 사람.',
          english: 'student',
          definition: 'A person who attends school.',
          examples: [
            ('구', ['학생 시절.']),
            ('문장', ['저는 학생이에요.']),
            ('문장', ['학생들이 교실에 있다.']),
            ('문장', ['그 학생은 키가 크다.']),
          ],
        ),
      ],
    ),
    _entry(
      1002,
      '음식',
      level: '초급',
      meaning: '식생활 > 음식',
      topic: '음식 주문하기',
      origin: '飮食',
      senses: [
        _sense(
          1,
          '사람이 먹거나 마시는 모든 것.',
          english: 'food; dish',
          definition: 'Anything people eat or drink.',
          examples: [
            ('문장', ['이 식당은 음식이 맛있어요.']),
          ],
        ),
      ],
    ),
    _entry(
      1003,
      '가다',
      level: '초급',
      pos: '동사',
      meaning: '사회 생활 > 교통 이용 행위',
      forms: ['가', '가니'],
      senses: [
        _sense(
          1,
          '한 곳에서 다른 곳으로 움직이다.',
          english: 'go',
          definition: 'To move from one place to another.',
          examples: [
            ('문장', ['어제 학교에 갔어요.']),
          ],
        ),
      ],
    ),
    // Sense 2 before sense 1, as the export has some.
    _entry(
      1004,
      '춥다',
      level: '초급',
      pos: '형용사',
      meaning: '자연 > 기상 및 기후',
      topic: '날씨와 계절',
      forms: ['추운', '추워', '추우니', '춥습니다'],
      senses: [
        _sense(
          2,
          '대기의 온도가 낮다.',
          english: 'cold',
          definition: '(temperature) Low.',
        ),
        _sense(
          1,
          '몸으로 느끼기에 기온이 낮다.',
          english: 'cold; chilly',
          definition: 'For one\'s body to feel that the air is cold.',
          examples: [
            ('구', ['몸이 춥다.']),
            ('대화', ['눈길을 걸어왔더니 너무 추워요.', '차라도 한잔 마시세요.']),
            ('문장', ['아, 추워. 담요 좀 가져다줘.']),
          ],
        ),
      ],
    ),
    _entry(
      1005,
      '컴퓨터',
      level: '중급',
      meaning: '과학 > 과학 및 기술',
      origin: 'computer',
      senses: [_sense(1, '전자 회로를 이용한 기계.', english: 'computer')],
    ),
    _entry(
      1006,
      '첫인상',
      level: '고급',
      meaning: '인간 > 태도',
      origin: '첫印象',
      senses: [
        _sense(
          1,
          '처음 보았을 때의 인상.',
          english:
              'first impression; the impression one makes on first meeting; '
              'how someone looks to people meeting them for the first time',
        ),
      ],
    ),
    _entry(
      1007,
      '눈',
      level: '초급',
      meaning: '인간 > 신체 부위',
      senses: [
        _sense(
          1,
          '사람이나 동물의 얼굴에 있는 감각 기관.',
          english: 'eye',
          examples: [
            ('문장', ['눈물이 났다.']),
            ('문장', ['눈이 아파요.']),
          ],
        ),
        _sense(2, '시력.', english: 'eyesight; vision'),
      ],
    ),
  ]),
  _file([
    _entry(
      1008,
      '눈',
      level: '초급',
      meaning: '자연 > 기상 및 기후',
      senses: [
        _sense(
          1,
          '하늘에서 내리는 얼음 결정.',
          english: 'snow',
          examples: [
            ('문장', ['눈이 와요.']),
          ],
        ),
      ],
    ),
    _entry(
      1009,
      '첫',
      level: '초급',
      pos: '관형사',
      senses: [
        _sense(
          1,
          '맨 처음의.',
          english: 'first',
          definition: 'The &apos;first&apos; one, before the others.',
        ),
      ],
    ),
    // An idiom under the word 첫, with its number and no level.
    _entry(
      1009,
      '첫 단추를 끼우다',
      pos: '품사 없음',
      unit: '관용구',
      senses: [
        _sense(
          1,
          '일을 처음 시작하다.',
          english: 'to make a start',
          examples: [
            ('문장', ['첫 단추를 잘 끼워야 한다.']),
          ],
        ),
      ],
    ),
    // A conjugation that points to its word, to look it up: no word.
    _entry(
      1011,
      '쳐다보-',
      level: '없음',
      pos: '감탄사',
      senses: [_sense(1, '(쳐다보고, 쳐다보니)→ 쳐다보다')],
    ),
    _entry(
      1010,
      '갈비탕',
      level: '없음',
      meaning: '식생활 > 음식',
      origin: '갈비湯',
      senses: [_sense(1, '갈비를 넣고 끓인 국.', english: 'galbitang')],
    ),
  ]),
];

final (KrdictHeader, List<KrdictEntry>) krdictSample = KrdictJson.read(
  // Through JSON text, as the tool reads the export.
  krdictSampleFiles.map((file) => jsonDecode(jsonEncode(file))),
);

/// The sample as the file the app downloads.
Uint8List krdictSampleFile() => krdictFile(krdictSample.$2);

/// [entries], with the sample's tags, as the file the app downloads.
Uint8List krdictFile(
  List<KrdictEntry> entries, {
  KrdictHeader? header,
}) => Uint8List.fromList(
  gzip.encode(
    utf8.encode(
      '${KrdictFormat.encode(header ?? krdictSample.$1, entries).join('\n')}\n',
    ),
  ),
);

/// A store that keeps its file in memory, and downloads [offered] with no
/// network.
class MemoryKrdictStore extends KrdictStore {
  MemoryKrdictStore({
    this.kept,
    Uint8List? offered,
    String date = '2026-12-19',
    bool offline = false,
  }) : super(
         newClient: () => MockClient((request) async {
           if (offline) throw http.ClientException('offline');
           final file = offered ?? krdictSampleFile();
           return request.url.path.endsWith('.gz')
               ? http.Response.bytes(file, 200)
               : http.Response(
                   jsonEncode({
                     'format': KrdictHeader.format,
                     'date': date,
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
