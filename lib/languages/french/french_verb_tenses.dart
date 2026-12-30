/// The simple tenses of a French verb besides the present, made from its
/// present and participle ([FrenchWordForms.tenses]): the imperfect, future,
/// conditional, past historic, present subjunctive and present participle,
/// and the few imperatives that are not the present.
///
/// They follow from other forms far more often than the present does, so the
/// lists here, written with AI (docs/ai-content.md), have only the stems that
/// don't. The imperfect subjunctive (`qu'il fût`) is left out.
abstract final class FrenchVerbTenses {
  /// The forms of [verb], given its [present] and past [participle]. Those of
  /// an [irregular] verb have stems of their own.
  static Set<String> of(
    String verb, {
    required Iterable<String> present,
    required String? participle,
    required bool irregular,
  }) {
    if (present.isEmpty) return const {};
    if (_whole[verb] case final whole?) {
      return {
        ...whole.split(' '),
        ..._future(_futureStems[verb]!),
        if (verb != 'aller') ..._past(_of(_pastStems, verb)!),
      };
    }
    // je parlais is made from nous parlons.
    final we = [
      for (final form in present)
        if (form.endsWith('ons')) form.substring(0, form.length - 3),
      ?_impersonal[verb],
    ];
    // qu'il vienne is made from ils viennent, not from il vient.
    final they = [
      for (final form in present)
        if (form.endsWith('ent') &&
            !present.contains('${form.substring(0, form.length - 1)}s'))
          form.substring(0, form.length - 3),
    ];
    final own = _of(_subjunctives, verb);
    return {
      for (final stem in we) ...[
        for (final ending in ['ais', 'ait', 'aient', 'ant']) '$stem$ending',
        for (final ending in ['ions', 'iez']) '${_beforeI(stem)}$ending',
      ],
      for (final stem in own == null ? they : [own])
        for (final ending in ['e', 'es', 'ent']) '$stem$ending',
      if (own != null && _wholeSubjunctive.hasMatch(verb))
        for (final ending in ['ions', 'iez']) '$own$ending',
      if (verb == 'savoir') ...['sachant', 'sachons', 'sachez'],
      if (verb == 'vouloir') 'veuillez',
      for (final stem in _futures(verb, present, irregular)) ..._future(stem),
      if (irregular)
        ..._past(_of(_pastStems, verb) ?? _pastOf(participle!))
      else if (verb.endsWith('er'))
        ..._erPast(we.first, verb)
      else
        ..._past('${verb.substring(0, verb.length - 2)}i'),
    };
  }

  /// The words, not checked, that [form] could be a tense of by the rules for
  /// regular verbs: `parler` for `parlais`, `finir` for `finira`.
  static Iterable<String> verbsOf(String form) sync* {
    for (final ending in _endings) {
      if (form.length <= ending.length + 1 || !form.endsWith(ending)) continue;
      final stem = form.substring(0, form.length - ending.length);
      if (stem.endsWith('enverr')) {
        yield '${stem.substring(0, stem.length - 4)}voyer';
      }
      if (stem.endsWith('r')) {
        yield stem;
        yield '${stem}e';
        // achèter(a), appeller(a), paier(a).
        if (stem.endsWith('er')) {
          yield* _spelled(stem.substring(0, stem.length - 2));
        }
      }
      yield '${stem}er';
      yield '${stem}ir';
      yield '${stem}re';
      if (stem.endsWith('iss')) yield '${stem.substring(0, stem.length - 2)}r';
      if (stem.endsWith('e')) yield '${stem}r';
      if (stem.endsWith('ç')) yield '${_beforeI(stem)}er';
    }
  }

  /// The infinitives a stem before a silent ending can be of.
  static Iterable<String> _spelled(String stem) sync* {
    yield '${stem}er';
    if (stem.endsWith('i')) yield '${stem.substring(0, stem.length - 1)}yer';
    if (stem.endsWith('ll') || stem.endsWith('tt')) {
      yield '${stem.substring(0, stem.length - 1)}er';
    }
    final grave = stem.lastIndexOf('è');
    if (grave >= 0) {
      yield '${stem.replaceRange(grave, grave + 1, 'e')}er';
      yield '${stem.replaceRange(grave, grave + 1, 'é')}er';
    }
  }

  static const _endings = [
    'ais', 'ait', 'aient', 'ant', 'ions', 'iez', 'ai', 'as', 'a', 'ons', //
    'ez', 'ont', 'âmes', 'âtes', 'èrent', 'is', 'it', 'îmes', 'îtes', 'irent',
    'e', 'es', 'ent',
  ];

  /// mange(ait) and commenç(ait) are mang(ions) and commenc(ions).
  static String _beforeI(String stem) => stem.endsWith('ge')
      ? stem.substring(0, stem.length - 1)
      : stem.endsWith('ç')
      ? '${stem.substring(0, stem.length - 1)}c'
      : stem;

  static Iterable<String> _futures(
    String verb,
    Iterable<String> present,
    bool irregular,
  ) {
    final plain = verb.endsWith('e')
        ? verb.substring(0, verb.length - 1)
        : verb;
    if (irregular) return (_of(_futureStems, verb) ?? plain).split(' ');
    if (verb.endsWith('envoyer')) {
      return ['${verb.substring(0, verb.length - 5)}verr'];
    }
    return {
      plain,
      // j'achèterai, j'appellerai, je paierai.
      if (verb.endsWith('er'))
        for (final form in present)
          if (form.endsWith('e')) '${form}r',
    };
  }

  static Iterable<String> _future(String stem) => [
    for (final ending in [
      ...['ai', 'as', 'a', 'ons', 'ez', 'ont'],
      ...['ais', 'ait', 'ions', 'iez', 'aient'],
    ])
      '$stem$ending',
  ];

  static Iterable<String> _erPast(String stem, String verb) => [
    for (final ending in ['ai', 'as', 'a', 'âmes', 'âtes']) '$stem$ending',
    '${verb.substring(0, verb.length - 2)}èrent',
  ];

  /// The past historic of a [stem] with its vowel: `fini`, `voulu`, `vin`.
  static Iterable<String> _past(String stem) {
    final n = stem.endsWith('n') ? 'n' : '';
    final start = stem.substring(0, stem.length - 1 - n.length);
    final vowel = stem[start.length];
    final long = const {'i': 'î', 'u': 'û'}[vowel] ?? vowel;
    return [
      '$start$vowel${n}s',
      '$start$vowel${n}t',
      '$start$long${n}mes',
      '$start$long${n}tes',
      '$start$vowel${n}rent',
    ];
  }

  /// pris is pri(t), dit is di(t), and voulu voulu(t).
  static String _pastOf(String participle) {
    final base = participle.replaceFirst('dû', 'du');
    return base.endsWith('s') || base.endsWith('t')
        ? base.substring(0, base.length - 1)
        : base;
  }

  /// The value in [stems] for the longest ending of [verb] listed there, with
  /// what the verb has before it.
  static String? _of(Map<String, String> stems, String verb) {
    for (var start = 0; start < verb.length; start++) {
      if (stems[verb.substring(start)] case final stem?) {
        return [
          for (final one in stem.split(' ')) '${verb.substring(0, start)}$one',
        ].join(' ');
      }
    }
    return null;
  }

  /// Those with no rule but in the future and past historic.
  static const _whole = {
    'être':
        'étais était étions étiez étaient étant '
        'sois soit soyons soyez soient',
    'avoir':
        'avais avait avions aviez avaient ayant '
        'aie aies ait ayons ayez aient',
    'aller':
        'allais allait allions alliez allaient allant '
        'aille ailles aillent alla allai allas allâmes allâtes allèrent',
  };

  /// Those only used with `il`, by their stem.
  static const _impersonal = {'falloir': 'fall', 'pleuvoir': 'pleuv'};

  static const _futureStems = {
    'être': 'ser',
    'avoir': 'aur',
    'aller': 'ir',
    'faire': 'fer',
    'voir': 'verr',
    'prévoir': 'prévoir',
    'pourvoir': 'pourvoir',
    'savoir': 'saur',
    'pouvoir': 'pourr',
    'vouloir': 'voudr',
    'devoir': 'devr',
    'cevoir': 'cevr',
    'valoir': 'vaudr',
    'falloir': 'faudr',
    'pleuvoir': 'pleuvr',
    'mouvoir': 'mouvr',
    'tenir': 'tiendr',
    'venir': 'viendr',
    'courir': 'courr',
    'mourir': 'mourr',
    'quérir': 'querr',
    'cueillir': 'cueiller',
    'asseoir': 'assiér assoir',
  };

  static const _pastStems = {
    'être': 'fu',
    'avoir': 'eu',
    'faire': 'fi',
    'voir': 'vi',
    'pourvoir': 'pourvu',
    'cevoir': 'çu',
    'devoir': 'du',
    'mouvoir': 'mu',
    'pleuvoir': 'plu',
    'pouvoir': 'pu',
    'savoir': 'su',
    'crire': 'crivi',
    'duire': 'duisi',
    'truire': 'truisi',
    'cuire': 'cuisi',
    'nuire': 'nuisi',
    'battre': 'batti',
    'tenir': 'tin',
    'venir': 'vin',
    'naître': 'naqui',
    'naitre': 'naqui',
    'connaître': 'connu',
    'connaitre': 'connu',
    'mourir': 'mouru',
    'vrir': 'vri',
    'frir': 'fri',
    'vêtir': 'vêti',
    'indre': 'igni',
    'coudre': 'cousi',
    'vaincre': 'vainqui',
  };

  static const _subjunctives = {
    'faire': 'fass',
    'savoir': 'sach',
    'pouvoir': 'puiss',
    'vouloir': 'veuill',
    'valoir': 'vaill',
    'falloir': 'faill',
  };

  /// que nous fassions, but que nous voulions.
  static final _wholeSubjunctive = RegExp('(?:faire|savoir|pouvoir)\$');
}
