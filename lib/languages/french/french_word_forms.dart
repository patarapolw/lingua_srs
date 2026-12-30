import '../../services/search/accents.dart';
import 'french_verb_tenses.dart';

/// The forms of a French word in its dictionary form: the simple tenses and
/// past participle of a verb, and the plural and feminine of a noun or
/// adjective ([FrenchSupport]).
///
/// A word's part of speech isn't known, so a word that could be a verb or a
/// noun has the forms of both (`dîner`: `dînons`, `dîners`). Rules also make
/// forms that don't exist (`papier`: `papions`). Those are in no sentence, so
/// they do no harm; words whose made form is another common word are in lists
/// ([_notVerbs], [_noFeminine], [_noPlural]).
///
/// Irregular forms are in short lists written with AI (docs/ai-content.md),
/// checked against Wiktionary's. They only find words, and are never shown.
/// Verbs in two parts (`j'ai mangé`) are not covered.
class FrenchWordForms {
  FrenchWordForms._(this.present, this.tenses, this.participle, this.inflected);

  /// The present tense of a verb.
  final Set<String> present;

  /// The other tenses of a verb ([FrenchVerbTenses]), without the forms that
  /// are the present's too.
  final Set<String> tenses;

  /// The past participle of a verb, with its feminine and plural.
  final Set<String> participle;

  /// The plural and feminine of a noun or adjective.
  final Set<String> inflected;

  /// Every form, without the word itself.
  late final Set<String> all = {
    ...present,
    ...tenses,
    ...participle,
    ...inflected,
  };

  /// The forms of [word], in lowercase: none when it isn't one word.
  static FrenchWordForms of(String word) => _cache.putIfAbsent(word, () {
    if (_cache.length >= 4096) _cache.clear();
    if (!_oneWord.hasMatch(word)) return FrenchWordForms._({}, {}, {}, {});
    Set<String> kept(Iterable<String> forms) => {
      for (final form in forms)
        if (form != word && !_notForms.contains(form)) form,
    };
    final verb = _irregularVerbs[word];
    final present = kept(verb?.present ?? _regularPresent(word));
    final participle = verb?.participle ?? _regularParticiple(word);
    return FrenchWordForms._(
      present,
      kept(
        FrenchVerbTenses.of(
          word,
          present: present,
          participle: participle,
          irregular: verb != null,
        ),
      ).difference(present),
      kept(_agreeing(participle)),
      kept(_nounForms(word)),
    );
  });

  /// Asked for one word many times, by Find duplicates and search.
  static final _cache = <String, FrenchWordForms>{};

  static final _oneWord = RegExp(r'^[a-zà-öø-ÿœ]{2,}$');

  /// Whether [word] is the infinitive of an irregular verb in the lists.
  static bool isIrregularVerb(String word) => _irregularVerbs.containsKey(word);

  /// The irregular verb that [word] is typed without its accents, such as
  /// `être` for `etre`; null when it is none.
  static String? accentedVerb(String word) => _accentedVerbs[word];

  static final _accentedVerbs = {
    for (final verb in _irregularVerbs.keys)
      if (Accents.fold(verb) case final plain when plain != verb) plain: verb,
  };

  /// The irregular verbs with [form] in one of its tenses or as participle: `être`
  /// and `suivre` for `suis`.
  static Set<String> irregularVerbsWith(String form) =>
      _verbsByForm[form] ?? const {};

  /// The dictionary forms that [form] can be a form of: `parler` for
  /// `parlons`, `être` and `suivre` for `suis`. Without accents, as typed in
  /// a search box, it can be a form that has them: `achete` is `acheter`.
  static Set<String> wordsWith(String form) {
    final plain = Accents.fold(form) == form;
    bool has(String word) {
      final all = of(word).all;
      return all.contains(form) ||
          plain && form.length > 2 && all.any((f) => Accents.fold(f) == form);
    }

    return {
      ...irregularVerbsWith(form),
      if (plain && form.length > 2) ...?_verbsByPlainForm[form],
      ...?_nounsByForm[form],
      for (final (ending, endings) in _undone)
        if (form.length > ending.length && form.endsWith(ending))
          for (final other in endings.split(' '))
            if (form.substring(0, form.length - ending.length) +
                    (other == '-' ? '' : other)
                case final word when word != form && has(word))
              word,
      for (final word in FrenchVerbTenses.verbsOf(form))
        if (word != form && has(word)) word,
    };
  }

  /// What a form's ending can be in the word it is a form of (`-` for
  /// nothing). [wordsWith] checks each word it makes.
  static final _undone = [
    ('e', 'er - eur'),
    ('es', 'er -'),
    ('ent', 'er re'),
    ('ons', 'er re'),
    ('ez', 'er re'),
    ('eons', 'er'),
    ('çons', 'cer'),
    ('é', 'er'),
    ('ée', 'er é'),
    ('és', 'er é'),
    ('ées', 'er é'),
    ('ie', 'yer ir i'),
    ('ies', 'yer ir i'),
    ('ient', 'yer'),
    ('i', 'ir'),
    ('is', 'ir i'),
    ('it', 'ir'),
    ('issons', 'ir'),
    ('issez', 'ir'),
    ('issent', 'ir'),
    ('s', 're -'),
    ('d', 'dre'),
    ('t', 're'),
    ('u', 're'),
    ('ue', 're u'),
    ('us', 're u'),
    ('ues', 're u'),
    ('x', '-'),
    ('aux', 'al ail'),
    ('ales', 'al'),
    ('ive', 'if'),
    ('ives', 'if'),
    ('euse', 'eux eur'),
    ('euses', 'eux eur'),
    ('rice', 'eur'),
    ('rices', 'eur'),
    ('ère', 'er érer erer'),
    ('ères', 'er érer erer'),
    ('lle', 'l ler'),
    ('lles', 'l ler'),
    ('llent', 'ler'),
    ('tte', 't ter'),
    ('ttes', 't ter'),
    ('ttent', 'ter'),
    ('nne', 'n'),
    ('nnes', 'n'),
    ('ète', 'et'),
    ('ètes', 'et'),
    for (final c in 'b c d g l m n p r s t v br gl gn gr gu tr ch qu'.split(
      ' ',
    ))
      for (final e in ['e', 'es', 'ent']) ('è$c$e', 'e${c}er é${c}er'),
  ];

  // Verbs.

  static final _vowel = RegExp('[aeiouyàâéèêëîïôûùü]');
  static final _accentVerb = RegExp(
    r'^(.*)([eé])([bcdfglmnprstvz]|gu|qu|ch|gn|[bcdfgptv][lr])er$',
  );

  static List<String> _regularPresent(String word) {
    if (_notVerbs.contains(word)) return const [];
    final stem = word.substring(0, word.length - 2);
    if (word.endsWith('er') && _vowel.hasMatch(stem)) {
      return _erPresent(word, stem);
    }
    if (_irVerb.hasMatch(word)) {
      return [
        for (final ending in ['is', 'it', 'issons', 'issez', 'issent'])
          '$stem$ending',
      ];
    }
    if (_reVerb.hasMatch(word)) {
      return [
        for (final ending in ['s', word.endsWith('pre') ? 't' : ''])
          '$stem$ending',
        for (final ending in ['ons', 'ez', 'ent']) '$stem$ending',
      ];
    }
    return const [];
  }

  /// Not `noir`, `clair` or `cuir`.
  static final _irVerb = RegExp('.(?:[^aeiou]|ou)ir\$');
  static final _reVerb = RegExp('(?:[eoa]nd|[eo]rd|omp)re\$');

  static List<String> _erPresent(String word, String stem) {
    // Before a silent ending: j'achète, je préfère, j'appelle, je paie.
    final silent = <String>{};
    if (_accentVerb.firstMatch(word) case final match?) {
      final before = match[1]!, e = match[2]!, consonant = match[3]!;
      silent.add('$beforeè$consonant');
      if (e == 'e' && 'lt'.contains(consonant)) {
        silent.add('$before$e$consonant$consonant');
      }
      if (e == 'e' && consonant.length > 1) silent.add(stem);
    } else if (stem.endsWith('y') && stem.length > 2) {
      silent.add('${stem.substring(0, stem.length - 1)}i');
      if (stem.endsWith('ay') || stem.endsWith('ey')) silent.add(stem);
    } else {
      silent.add(stem);
    }
    return [
      for (final start in silent)
        for (final ending in ['e', 'es', 'ent']) '$start$ending',
      if (stem.endsWith('g'))
        '${stem}eons'
      else if (stem.endsWith('c'))
        '${stem.substring(0, stem.length - 1)}çons'
      else
        '${stem}ons',
      '${stem}ez',
    ];
  }

  static String? _regularParticiple(String word) {
    if (_notVerbs.contains(word)) return null;
    final stem = word.substring(0, word.length - 2);
    if (word.endsWith('er') && _vowel.hasMatch(stem)) return '$stemé';
    if (_irVerb.hasMatch(word)) {
      return '${stem}i';
    }
    return _reVerb.hasMatch(word) ? '${stem}u' : null;
  }

  /// A participle and its feminine and plurals: `mis`, `mise`, `mises`.
  static List<String> _agreeing(String? participle) {
    if (participle == null) return const [];
    if (_unchanging.contains(participle)) return [participle];
    final base = participle == 'dû' ? 'du' : participle;
    return [
      participle,
      '${base}e',
      '${base}es',
      if (!base.endsWith('s')) '${base}s',
    ];
  }

  /// Irregular participles without a feminine or plural: `plus` is not a
  /// form of `plaire`.
  static const _unchanging = {
    'été', 'fallu', 'menti', 'nui', 'plu', 'déplu', 'pu', 'ri', 'souri', //
    'suffi', 'valu', 'dormi',
  };

  /// Irregular verbs that share endings, such as `prendre`, `apprendre` and
  /// `comprendre`: how each begins (`-` for nothing), the rest of the
  /// infinitive, its present and its past participle.
  static const _verbs = [
    ('-', 'être', 'suis es est sommes êtes sont', 'été'),
    ('-', 'avoir', 'ai as a avons avez ont', 'eu'),
    ('-', 'aller', 'vais vas va allons allez vont', 'allé'),
    ('- re dé satis', 'faire', 'fais fait faisons faites font', 'fait'),
    ('- re', 'dire', 'dis dit disons dites disent', 'dit'),
    ('contre inter pré', 'dire', 'dis dit disons disez disent', 'dit'),
    ('- re é', 'lire', 'lis lit lisons lisez lisent', 'lu'),
    ('é dé ré ins pres sous trans', 'crire', _crire, 'crit'),
    ('- sou', 'rire', 'ris rit rions riez rient', 'ri'),
    ('-', 'suffire', 'suffis suffit suffisons suffisez suffisent', 'suffi'),
    ('con intro pro repro ré sé tra', 'duire', _duire, 'duit'),
    ('cons dé ins recons', 'truire', _truire, 'truit'),
    ('- re', 'cuire', 'cuis cuit cuisons cuisez cuisent', 'cuit'),
    ('-', 'nuire', 'nuis nuit nuisons nuisez nuisent', 'nui'),
    ('- ad com é o per pro re sou trans', 'mettre', _mettre, 'mis'),
    ('- a com dé', 'battre', 'bats bat battons battez battent', 'battu'),
    ('- ap com entre mé re sur', 'prendre', _prendre, 'pris'),
    ('- abs appar con dé entre main ob re sou', 'tenir', _tenir, 'tenu'),
    ('- con de inter par pré pro re sou sur', 'venir', _venir, 'venu'),
    ('- pour pré re', 'voir', 'vois voit voyons voyez voient', 'vu'),
    ('-', 'savoir', 'sais sait savons savez savent', 'su'),
    ('-', 'pouvoir', 'peux puis peut pouvons pouvez peuvent', 'pu'),
    ('-', 'vouloir', 'veux veut voulons voulez veulent', 'voulu'),
    ('-', 'devoir', 'dois doit devons devez doivent', 'dû'),
    ('aper con dé per re', 'cevoir', _cevoir, 'çu'),
    ('- équi', 'valoir', 'vaux vaut valons valez valent', 'valu'),
    ('-', 'falloir', 'faut', 'fallu'),
    ('-', 'pleuvoir', 'pleut pleuvent', 'plu'),
    ('é pro', 'mouvoir', 'meus meut mouvons mouvez meuvent', 'mu'),
    ('-', 'asseoir', _asseoir, 'assis'),
    ('-', 'boire', 'bois boit buvons buvez boivent', 'bu'),
    ('-', 'croire', 'crois croit croyons croyez croient', 'cru'),
    ('- re', 'naître', 'nais naît nait naissons naissez naissent', 'né'),
    ('con mécon recon', 'naître', _naitre, 'nu'),
    ('- ap com dis', 'paraître', _paraitre, 'paru'),
    ('- dé', 'plaire', 'plais plaît plait plaisons plaisez plaisent', 'plu'),
    ('-', 'taire', 'tais tait taisons taisez taisent', 'tu'),
    ('dis ex sous', 'traire', 'trais trait trayons trayez traient', 'trait'),
    ('- pour', 'suivre', 'suis suit suivons suivez suivent', 'suivi'),
    ('- re sur', 'vivre', 'vis vit vivons vivez vivent', 'vécu'),
    ('- ac con dis par re se', 'courir', _courir, 'couru'),
    ('-', 'mourir', 'meurs meurt mourons mourez meurent', 'mort'),
    ('cou décou ou recou rou', 'vrir', 'vre vres vrons vrez vrent', 'vert'),
    ('of souf', 'frir', 'fre fres frons frez frent', 'fert'),
    ('- ac re', 'cueillir', _cueillir, 'cueilli'),
    ('- re', 'partir', 'pars part partons partez partent', 'parti'),
    ('- res', 'sortir', 'sors sort sortons sortez sortent', 'sorti'),
    ('- res con', 'sentir', 'sens sent sentons sentez sentent', 'senti'),
    ('- dé', 'mentir', 'mens ment mentons mentez mentent', 'menti'),
    ('- en', 'dormir', 'dors dort dormons dormez dorment', 'dormi'),
    ('- des res', 'servir', 'sers sert servons servez servent', 'servi'),
    ('- en', 'fuir', 'fuis fuit fuyons fuyez fuient', 'fui'),
    ('ac con re', 'quérir', 'quiers quiert quérons quérez quièrent', 'quis'),
    ('-', 'haïr', 'hais hait haïssons haïssez haïssent', 'haï'),
    ('-', 'bouillir', 'bous bout bouillons bouillez bouillent', 'bouilli'),
    ('- dé re', 'vêtir', 'vêts vêt vêtons vêtez vêtent', 'vêtu'),
    (_indre, 'ndre', 'ns nt gnons gnez gnent', 'nt'),
    ('-', 'résoudre', _resoudre, 'résolu'),
    ('- dé', 'coudre', 'couds coud cousons cousez cousent', 'cousu'),
    ('- con', 'vaincre', _vaincre, 'vaincu'),
    ('con ex', 'clure', 'clus clut cluons cluez cluent', 'clu'),
    ('in', 'clure', 'clus clut cluons cluez cluent', 'clus'),
  ];

  static const _crire = 'cris crit crivons crivez crivent';
  static const _duire = 'duis duit duisons duisez duisent';
  static const _truire = 'truis truit truisons truisez truisent';
  static const _mettre = 'mets met mettons mettez mettent';
  static const _prendre = 'prends prend prenons prenez prennent';
  static const _tenir = 'tiens tient tenons tenez tiennent';
  static const _venir = 'viens vient venons venez viennent';
  static const _cevoir = 'çois çoit cevons cevez çoivent';
  static const _asseoir =
      'assieds assied asseyons asseyez asseyent '
      'assois assoit assoyons assoyez assoient';
  static const _naitre = 'nais naît nait naissons naissez naissent';
  static const _paraitre =
      'parais paraît parait paraissons paraissez paraissent';
  static const _courir = 'cours court courons courez courent';
  static const _cueillir = 'cueille cueilles cueillons cueillez cueillent';
  static const _indre =
      'attei contrai crai détei étei étrei fei joi pei plai poi rejoi '
      'restrei tei';
  static const _resoudre = 'résous résout résolvons résolvez résolvent';
  static const _vaincre = 'vaincs vainc vainquons vainquez vainquent';

  static final _irregularVerbs = {
    for (final (starts, infinitive, present, participle) in _verbs)
      for (final start in starts.split(' ').map((s) => s == '-' ? '' : s))
        // The spelling of 1990 writes naitre and connaitre.
        for (final ending in {infinitive, infinitive.replaceFirst('aî', 'ai')})
          '$start$ending': (
            present: [for (final form in present.split(' ')) '$start$form'],
            participle: '$start$participle',
          ),
  };

  static final _participles = {
    for (final verb in _irregularVerbs.values) verb.participle,
  };

  static final _verbsByForm = () {
    final verbs = <String, Set<String>>{};
    for (final verb in _irregularVerbs.keys) {
      for (final form in {
        ...of(verb).present,
        ...of(verb).tenses,
        ...of(verb).participle,
      }) {
        (verbs[form] ??= {}).add(verb);
      }
    }
    return verbs;
  }();

  /// [_verbsByForm] by the forms without their accents: `etes` for `êtes`.
  static final _verbsByPlainForm = () {
    final verbs = <String, Set<String>>{};
    for (final MapEntry(key: form, value: words) in _verbsByForm.entries) {
      (verbs[Accents.fold(form)] ??= {}).addAll(words);
    }
    return verbs;
  }();

  // Nouns and adjectives.

  /// Those whose plural or feminine no rule gives, each with its forms.
  static const _irregularNouns = {
    'œil': 'yeux',
    'ciel': 'cieux',
    'monsieur': 'messieurs',
    'madame': 'mesdames',
    'mademoiselle': 'mesdemoiselles',
    'tout': 'toute tous toutes',
    'copain': 'copains copine copines',
    'travail': 'travaux',
    'vitrail': 'vitraux',
    'corail': 'coraux',
    'bail': 'baux',
    'émail': 'émaux',
    'bonhomme': 'bonshommes bonhommes',
    'compagnon': 'compagnons compagne compagnes',
    'bijou': 'bijoux',
    'caillou': 'cailloux',
    'chou': 'choux',
    'genou': 'genoux',
    'hibou': 'hiboux',
    'joujou': 'joujoux',
    'pou': 'poux',
    'pneu': 'pneus',
    'bleu': 'bleus bleue bleues',
    'bal': 'bals',
    'carnaval': 'carnavals',
    'festival': 'festivals',
    'récital': 'récitals',
    'régal': 'régals',
    'banal': 'banals banale banales',
    'fatal': 'fatals fatale fatales',
    'final': 'finals finaux finale finales',
    'natal': 'natals natale natales',
    'naval': 'navals navale navales',
    'beau': 'beaux bel belle belles',
    'nouveau': 'nouveaux nouvel nouvelle nouvelles',
    'jumeau': 'jumeaux jumelle jumelles',
    'fou': 'fous fol folle folles',
    'mou': 'mous mol molle molles',
    'vieux': 'vieil vieille vieilles',
    'doux': 'douce douces',
    'faux': 'fausse fausses',
    'roux': 'rousse rousses',
    'jaloux': 'jalouse jalouses',
    'époux': 'épouse épouses',
    'neuf': 'neufs neuve neuves',
    'vif': 'vifs vive vives',
    'sauf': 'saufs sauve sauves',
    'veuf': 'veufs veuve veuves',
    'tiers': 'tierce tierces',
    'blanc': 'blancs blanche blanches',
    'franc': 'francs franche franches',
    'sec': 'secs sèche sèches',
    'grec': 'grecs grecque grecques',
    'turc': 'turcs turque turques',
    'public': 'publics publique publiques',
    'long': 'longs longue longues',
    'frais': 'fraîche fraîches fraiche fraiches',
    'gros': 'grosse grosses',
    'gras': 'grasse grasses',
    'bas': 'basse basses',
    'las': 'lasse lasses',
    'épais': 'épaisse épaisses',
    'bref': 'brefs brève brèves',
    'favori': 'favoris favorite favorites',
    'malin': 'malins maligne malignes maline malines',
    'aigu': 'aigus aiguë aiguës aigüe aigües',
    'chat': 'chats chatte chattes',
    'paysan': 'paysans paysanne paysannes',
  };

  /// Those that add these endings where no rule says so: many nouns end
  /// alike, and with an `e` are another word (`regard`, `regarde`; `port`,
  /// `porte`; `son`, `sonne`).
  static const _feminines = {
    'e':
        // t, d
        'petit grand droit étroit adroit maladroit parfait distrait satisfait '
        'idiot avocat candidat délicat ingrat plat gratuit subit court fort '
        'expert haut prêt frit saint cuit bavard blond chaud froid '
        'gourmand laid lourd marchand allemand normand profond rond second '
        'sourd vagabond lent vert désert direct correct exact géant agent '
        // n, l, r
        'brun fin vain sain plein serein féminin masculin latin marin voisin '
        'cousin orphelin câlin américain africain mexicain romain humain '
        'prochain lointain certain souverain urbain vilain républicain '
        'soudain contemporain divin gamin assassin lapin écrivain '
        'musulman partisan persan espagnol civil subtil seul noir dur pur clair '
        'obscur futur mûr sûr '
        'professeur auteur docteur ingénieur amateur '
        // i, u
        'ami ennemi vrai gai uni joli poli demi cru nu élu '
        // s
        'gris divers précis confus ras ours',
    'ne': 'bon breton champion cochon lion mignon patron baron',
    'le': 'gentil nul pareil réel tel quel',
    'te': 'cadet coquet muet net sot violet',
  };

  static final _feminineEnding = {
    for (final MapEntry(key: ending, value: words) in _feminines.entries)
      for (final word in words.split(' ')) word: ending,
  };

  static final _nounsByForm = () {
    final words = <String, Set<String>>{};
    for (final MapEntry(key: word, value: forms) in _irregularNouns.entries) {
      for (final form in forms.split(' ')) {
        (words[form] ??= {}).add(word);
      }
    }
    return words;
  }();

  static Iterable<String> _nounForms(String word) {
    if (_irregularNouns[word] case final forms?) return forms.split(' ');
    // The nouns `devoir` and `souvenir`.
    if (isIrregularVerb(word)) return ['${word}s'];
    return [
      ?_plural(word),
      for (final feminine in _feminine(word)) ...[feminine, '${feminine}s'],
      // An irregular participle on its own: assis, assise.
      if (_participles.contains(word)) ..._agreeing(word),
    ];
  }

  static String? _plural(String word) {
    if ('sxz'.contains(word[word.length - 1]) || _noPlural.contains(word)) {
      return null;
    }
    if (word.endsWith('al')) return '${word.substring(0, word.length - 1)}ux';
    return RegExp('(?:eau|au|eu|œu)\$').hasMatch(word)
        ? '${word}x'
        : '${word}s';
  }

  static Iterable<String> _feminine(String word) {
    if (_feminineEnding[word] case final ending?) return ['$word$ending'];
    if (word.length < 4 || _noFeminine.contains(word)) return const [];
    for (final (ending, taken, added) in _feminineRules) {
      if (ending.hasMatch(word)) {
        final start = word.substring(0, word.length - taken);
        return [for (final end in added.split(' ')) '$start$end'];
      }
    }
    return const [];
  }

  /// The first ending that fits decides: how many letters it takes off, and
  /// what it adds.
  static final _feminineRules = [
    (RegExp(r'eux$'), 1, 'se'),
    (RegExp(r'if$'), 1, 've'),
    (RegExp(r'er$'), 2, 'ère'),
    (RegExp(r'(?:érieur|meilleur|majeur|mineur)$'), 0, 'e'),
    (RegExp(r'teur$'), 3, 'rice euse'),
    (RegExp(r'eur$'), 1, 'se'),
    (RegExp(r'..(?:[cr]ret|plet|quiet)$'), 2, 'ète'),
    (RegExp(r'...el$'), 0, 'le'),
    (RegExp(r'[iéy]en$'), 0, 'ne'),
    // Not document or logement, nor ennui.
    (
      RegExp(
        r'(?:é|al|...ant|..[^m]ent|un|..[^eo]u|..[ao]is|..[dlnsv]i|...ri)$',
      ),
      0,
      'e',
    ),
  ];

  /// Nouns and adjectives like the infinitive of a verb: `étranges` isn't a
  /// form of `étranger`.
  static final _notVerbs = _words(
    'étranger gaucher usager oreiller rocher potager messager mensonger '
    'foyer berger verger horloger millier portier danger boulanger léger',
  );

  /// Forms of a verb that are nearly always another word: `devant` isn't a
  /// form of `devoir`.
  static const _notForms = {
    'plus', 'devant', 'pendant', 'maintenant', 'durant', 'moyennant', //
  };

  /// Words without a feminine that look like ones with it: `misère` isn't a
  /// form of `miser`, or `appelle` of `appel`.
  static final _noFeminine = _words(
    'appel rappel motif oubli individu argent accident serpent enfant miser '
    'manier prier trouver étager galer lisier',
  );

  /// Words without a plural that look like ones with it: `mois` isn't a form
  /// of `moi`.
  static final _noPlural = _words('peu moi toi la si do ré mi');

  static Set<String> _words(String list) => list.split(' ').toSet();
}
