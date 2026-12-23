import '../word_in_sentence.dart';
import 'korean_text_search.dart';

/// Finds a Korean word in a sentence, from the start of a spaced word: a
/// noun with its particles or the copula (`학교` in `학교에서는`), and a `-다`
/// word with its endings, irregular forms included (`가다` in `가요`, `춥다`
/// in `추워요`) ([KoreanSupport.findInSentences]).
///
/// The rest of the spaced word has to be particles or endings the word can
/// take, so `가다` isn't found in `가방`. `KoreanTextSearch.variants` goes the
/// other way, from a sentence's word to its possible stems, which suits
/// search but not this: it takes particles and endings off alike, so `나도`
/// ("me too") would be `나다`, and `내요` would be `넣다`.
///
/// A word of one syllable is easily another word with a particle or an
/// ending (`수도`, `사자`, `잘`), so it is looked for with fewer of them.
abstract final class KoreanSentenceForms {
  static final _hangul = RegExp(r'^[가-힣]+$');
  static final _spaces = RegExp(r'\s+');

  /// Not after another letter of the same spaced word.
  static const _start = '(?<![가-힣一-鿿A-Za-z])';
  static const _end = '(?![가-힣])';

  static Iterable<WordInSentence> of(String form) {
    final parts = form.trim().split(_spaces);
    final word = parts.removeLast();
    if (word.isEmpty) return const [];
    // Words before the last of a phrase stay as they are: 시간이 없다.
    final before = parts.map((part) => '$part ').join();
    WordInSentence find(
      String literal,
      String rest, {
      required String unless,
    }) => WordInSentence.pattern(
      '$before$literal'.replaceAll(' ', ''),
      '$_start${before.isEmpty ? _notPhrases : ''}'
      '${RegExp.escape(before).replaceAll(' ', r'\s+')}'
      '${before.isEmpty && literal.length == 1 ? '(?!$unless)' : ''}'
      '${RegExp.escape(literal)}(?:$rest)$_end',
    );
    return [
      find(word, _particlesOf(word, single: before.isEmpty), unless: _notNouns),
      // 마다 (each) is a particle: 마세요 is 말다.
      if (word.length > 1 &&
          word != '마다' &&
          word.endsWith('다') &&
          _hangul.hasMatch(word))
        for (final MapEntry(key: literal, value: endings) in _verbForms(
          word.substring(0, word.length - 1),
          phrase: before.isNotEmpty,
        ).entries)
          find(literal, endings.join('|'), unless: _notVerbs),
    ];
  }

  /// Common words that look like a verb of one syllable with an ending: 감기
  /// (a cold) isn't 감다, nor is 나는 (I) 나다. 물은 and 물을 can be 묻다 (to
  /// ask), but are far more often water.
  static const _notVerbs = '감기|잡지|(?:나야|나는|너는|저는|비는|배는|이는|물은|물을)$_end';

  /// Common words that look like a noun of one syllable with a particle: 낮은
  /// (low) isn't 낮 (day), nor is 사는 (living) or 사랑을 (love) 사 (four).
  static const _notNouns = '(?:낮은|적은|남은|사는|오는)$_end|사랑|자랑|노랑|파랑|만들';

  /// Grammar that looks like a noun: 수도 있다 (it may be) isn't 수도 (a
  /// capital).
  static const _notPhrases = r'(?!수도\s+[있없])';

  // Particles.

  /// The particles and forms of the copula 이다 that can follow [word], by
  /// whether it ends in a consonant: 나이 isn't 나 with 이, which only
  /// follows a consonant.
  static String _particlesOf(String word, {required bool single}) {
    final last = KoreanTextSearch.decompose(word.substring(word.length - 1));
    final one = single && word.runes.length == 1;
    // Unknown for a word that doesn't end in Hangul (學生, SNS): any.
    final consonant = last == null || last[2] != 0;
    final vowel = last == null || last[2] == 0;
    final ro = last == null || last[2] == 0 || last[2] == 8;
    final first = [
      if (consonant) ...['은', '이', '을', '과', '이랑'],
      if (vowel) ...['는', '가', '를', '와', '랑'],
      '에게서?',
      '한테서?',
      '에서?',
      '께서?',
      '부터',
      '까지',
      '처럼',
      '보다',
      '마다',
      '조차',
      '마저',
      '밖에',
      '하고',
      if (!one) ...[
        '도',
        '만',
        '의',
        '뿐',
        '대로',
        '만큼',
        '요',
        if (consonant) ...['이나', '이라도', '이란', '아'],
        if (vowel) ...['나', '라도', '란', '야'],
        if (consonant && last?[2] != 8) '으로(?:부터|서|써)?',
        if (ro) '로(?:부터|서|써)?',
      ],
      // One syllable before 으로 is never 로 alone: 도로 isn't 도.
      if (one && consonant && last?[2] != 8) '으로',
    ].join('|');
    final copula = [
      '입니[다까]',
      if (consonant) ...['이에요', '이었[가-힣]*'],
      if (vowel) ...['예요', '였[가-힣]*'],
      if (!one) ...[
        '인',
        '인데요?',
        '인가요?',
        '일까요?',
        if (consonant) ...[
          '이다',
          '이고',
          '이야',
          '이지만',
          '이죠',
          '이네요?',
          '이라[가-힣]*',
          '이면',
        ],
        if (vowel) ...['지만', '죠', '네요', '라고', '라서'],
      ],
    ].join('|');
    // What may follow another particle: 학교에서는, 친구들에게도.
    const more = '(?:은|는|도|만|의|이|가|을|를|과|와|에|에서|에게|한테|까지|부터|으로|요)';
    return '들?(?:(?:$first)$more{0,2})?|들$more{1,2}|들?(?:$copula)';
  }

  // Verbs and adjectives.

  /// Verbs whose last consonant changes before a vowel. The other verbs with
  /// ㄷ and ㅅ are regular, and so are the ones listed with ㅂ, so that 받다
  /// isn't looked for as 발아, nor 닫다 as 달을 (the moon).
  static const _irregularD = '듣걷묻싣긷붇컫';
  static const _irregularS = '짓낫붓긋잇젓';
  static const _regularB = '입잡씹뽑집접업좁꼽';
  static const _irregularH = '렇떻얗갛맣옇멓겋';

  // Jamo indices.
  static const _m = (a: 0, eo: 4, o: 8, eu: 18);
  static const _t = (n: 4, d: 7, l: 8, b: 17, s: 19, ss: 20, h: 27);

  /// The forms of the verb or adjective with [stem], as the unchanging start
  /// of each to the endings that can follow it.
  static Map<String, List<String>> _verbForms(
    String stem, {
    required bool phrase,
  }) {
    // The copula follows a noun in the same spaced word.
    if (stem == '이') return const {};
    final head = stem.substring(0, stem.length - 1);
    final last = stem.substring(stem.length - 1);
    final [initial, medial, tail] = KoreanTextSearch.decompose(last)!;
    String withTail(String text, int tail) {
      final [i, m, _] = KoreanTextSearch.decompose(
        text.substring(text.length - 1),
      )!;
      return text.substring(0, text.length - 1) +
          KoreanTextSearch.compose(i, m, tail);
    }

    final one = stem.length == 1 && !phrase;
    // A syllable without a final consonant is the easiest to mistake.
    final open = one && tail == 0;
    final forms = <String, List<String>>{};
    void add(String literal, List<String> endings) =>
        forms.putIfAbsent(literal, () => []).addAll(endings);

    // Endings on the stem as it is: 먹고, 먹지만, 먹는.
    const adnominal = '는(?:데(?:요|도)?|군요|구나|지|가|다|다고|다면)?';
    add(stem, [
      '다|다가|다고|다는|다면|고(?:요|는|도|서)?|지만요?|지요|죠|던|던데요?|거든요?|도록|자마자',
      '겠[가-힣]*',
      if (tail != _t.l) ...[adnominal, '네요?'],
      if (tail != 0 && tail != _t.l) '습니[다까]',
      // 사자, 가지, 가게, 자기 are other words.
      if (!open) ...['지(?:는|도|를|요)?', '게요?', '기(?:가|는|도|를|에|로|만)?'],
      if (!one) '자',
    ]);

    // Endings that start with 으 after a consonant, or that join the last
    // syllable after a vowel: 먹으면, 가면, 갑니다, 큰.
    const conditional = '면(?:서|요)?|려고요?|려면|러|며';
    const honorific = '니|니까요?|세요|셔요?|셨[가-힣]*|시(?:고|는|면|지만)|십니[다까]|십시오';
    void addVowelBase(String base) {
      final vowel = KoreanTextSearch.decompose(
        base.substring(base.length - 1),
      )![1];
      // 잘, 한, 산 are other words; 큰 and 쓸 aren't.
      final bare = base.length > 1 || phrase || vowel == _m.eu;
      add(withTail(base, _t.b), ['니[다까]', '시다']);
      add(withTail(base, _t.n), [
        '다|다고|다는|다면',
        if (bare) ...['', '데요?', '가요?', '지'],
      ]);
      add(withTail(base, _t.l), [
        '게요?|까요?|래요?|수록',
        if (bare) ...['', '지'],
      ]);
    }

    void addConsonantBase(String base) => add(base, [
      '으(?:$conditional|$honorific)',
      '은(?:데요?|가요?|지)?',
      '을(?:게요?|까요?|래요?|지|수록)?',
    ]);

    // Endings on the 아/어 form: 먹어요, 가서, 봤어요.
    void addInfinitive(String form) {
      add(form, [
        '요|서(?:요|는|도|야)?|야(?:지|지요|죠|만|겠[가-힣]*)?',
        // 가 and 나 are other words; 봐 and 해 aren't.
        if (!(open && form == stem)) ...['', '도', '라'],
      ]);
      add(withTail(form, _t.ss), ['[가-힣]*']);
    }

    final bright = medial == _m.a || medial == _m.o;
    final a = bright ? '아' : '어';
    if (tail == 0) {
      add(stem, ['$conditional|$honorific']);
      addVowelBase(stem);
      for (final form in _openInfinitives(head, initial, medial)) {
        addInfinitive(form);
      }
      if (stem == '아니') add(stem, ['에요', '야', '라[가-힣]*']);
    } else if (tail == _t.l) {
      // ㄹ is dropped before ㄴ, ㅂ and ㅅ: 사는, 삽니다, 사세요.
      final dropped = withTail(stem, 0);
      add(stem, [conditional, if (!one) '']);
      add(dropped, [adnominal, '네요?', honorific]);
      addVowelBase(dropped);
      addInfinitive('$stem$a');
    } else if (tail == _t.b && !_regularB.contains(last)) {
      // 추우면, 추운, 추워요; 도와요.
      final dropped = withTail(stem, 0);
      add('$dropped우', ['$conditional|$honorific']);
      addVowelBase('$dropped우');
      addInfinitive('$dropped${'돕곱'.contains(last) ? '와' : '워'}');
    } else if (tail == _t.h && head.isNotEmpty && _irregularH.contains(last)) {
      // 그러면, 그런, 그래요; 하얘요.
      final dropped = withTail(stem, 0);
      add(dropped, ['$conditional|$honorific']);
      addVowelBase(dropped);
      final joined = {0: 1, 2: 3, 4: 1, 6: 7}[medial]!;
      addInfinitive('$head${KoreanTextSearch.compose(initial, joined, 0)}');
    } else {
      final base = tail == _t.d && _irregularD.contains(last)
          ? withTail(stem, _t.l) // 들으면, 들어요
          : tail == _t.s && _irregularS.contains(last)
          ? withTail(stem, 0) // 나으면, 나아요
          : stem;
      addConsonantBase(base);
      addInfinitive('$base$a');
      // 묻다 (to bury) is regular.
      if (base != stem && last == '묻') {
        addConsonantBase(stem);
        addInfinitive('$stem$a');
      }
    }
    return forms;
  }

  /// The 아/어 forms of a stem ending in a vowel: [head] and the syllable of
  /// [initial] and [medial]. Both the joined and the full one, where there
  /// are two: 봐 and 보아.
  static List<String> _openInfinitives(String head, int initial, int medial) {
    String syllable(int medial, [int tail = 0]) =>
        KoreanTextSearch.compose(initial, medial, tail);
    final stem = '$head${syllable(medial)}';
    if (stem.endsWith('하')) return ['$head해', '$head하여'];
    if (medial == _m.eu) {
      final previous = head.isEmpty
          ? null
          : KoreanTextSearch.decompose(head.substring(head.length - 1));
      final bright =
          previous != null && (previous[1] == _m.a || previous[1] == _m.o);
      final joined = '$head${syllable(bright ? _m.a : _m.eo)}';
      if (!stem.endsWith('르') || previous == null || previous[2] != 0) {
        return [joined];
      }
      // 따라, 들러; 이르러; else 몰라, 불러.
      if (const ['따르', '치르', '들르'].any(stem.endsWith)) return [joined];
      return [
        '${head.substring(0, head.length - 1)}'
            '${KoreanTextSearch.compose(previous[0], previous[1], _t.l)}'
            '${bright ? '라' : '러'}',
        if (const ['이르', '푸르'].any(stem.endsWith)) '$stem러',
      ];
    }
    return switch (medial) {
      0 || 1 || 4 || 5 || 6 => [stem], // 가, 내, 서, 세, 켜
      8 => ['$head${syllable(9)}', '$stem아'], // 봐
      13 => ['$head${syllable(14)}', '$stem어'], // 줘
      // 마셔; 지어 is 짓다, not 지다.
      20 => ['$head${syllable(6)}', if (stem != '지') '$stem어'],
      11 => ['$head${syllable(10)}', '$stem어'], // 돼
      _ => ['$stem어'], // 쉬어
    };
  }
}
