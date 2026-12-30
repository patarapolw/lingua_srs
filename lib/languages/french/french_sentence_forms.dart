import '../word_in_sentence.dart';
import 'french_reflexive_verb.dart';
import 'french_word_forms.dart';

/// Finds a French word in any sentence, by its forms ([FrenchWordForms]) where
/// they can't easily be another word ([FrenchSupport.findInSentences]).
///
/// Many forms are also other words: `livre` is a book or a form of `livrer`,
/// `est` is `être` or the east. The word before it tells most of them apart:
///
/// - A verb that could be a noun comes after its subject or a pronoun
///   (`il livre`, `se livre`), a noun doesn't.
/// - A noun that could be a common verb comes after an article or preposition
///   (`l'est`, `au lit`).
/// - A past participle comes after `avoir` or `être` (`a parlé`), and a
///   present participle, which is often an adjective, after `en`.
/// - A verb in -ions comes after `nous` (`nous portions`, `les portions`).
///
/// Some that are most often another word are never looked for ([_others]), so
/// this misses some, such as `suis` for `suivre`.
abstract final class FrenchSentenceForms {
  static Iterable<WordInSentence> of(String form) {
    final word = form.trim().toLowerCase();
    if (word.isEmpty) return const [];
    if (FrenchReflexiveVerb.parse(word) case final verb?) {
      return [.wholeWord(word), ...verb.inSentences];
    }
    final forms = FrenchWordForms.of(word);
    return [
      if (_isAlsoCommonVerb(word))
        .wholeWord(word, after: _isNounPlace)
      else
        .wholeWord(word, after: _mayBeVerb(word) ? _isNotVerbPlace : null),
      for (final form in forms.present)
        if (!_isOther(word, form))
          .wholeWord(
            form,
            after: _isDistinctVerb(word, form) ? _isNotNounPlace : _isVerbPlace,
          ),
      for (final form in forms.tenses)
        if (!_isOther(word, form))
          .wholeWord(form, after: _placeOfTense(word, form)),
      for (final form in forms.participle)
        if (!_others.contains(form))
          .wholeWord(form, after: _participlePlace.hasMatch),
      for (final form in forms.inflected)
        if (!_others.contains(form) && !_otherNouns.contains(form))
          .wholeWord(
            form,
            after: form.endsWith('ions')
                ? _isNotWePlace
                : _mayBeVerb(form)
                ? _isNotVerbPlace
                : null,
          ),
    ];
  }

  /// The forms of [word] that are hardly ever another word, for telling that
  /// two words of a lesson are one ([FrenchSupport.areWordForms]): not
  /// `livre` for `livrer`, or `est` for `être`.
  static Set<String> distinctOf(String word) => _distinct.putIfAbsent(word, () {
    if (_distinct.length >= 4096) _distinct.clear();
    final forms = FrenchWordForms.of(word);
    return {
      for (final form in forms.present)
        if (_isDistinctVerb(word, form) && !_shortVerbs.contains(form)) form,
      for (final form in forms.tenses)
        if (_isDistinctVerb(word, form) &&
            !form.endsWith('ant') &&
            !form.endsWith('ions') &&
            !forms.participle.contains(form))
          form,
      for (final form in forms.participle.take(1))
        if (!_nounParticiples.contains(form)) form,
      for (final form in forms.inflected)
        if (!_otherNouns.contains(form)) form,
    }..removeWhere((form) => _isOther(word, form));
  });

  /// Find duplicates asks for one word with every other.
  static final _distinct = <String, Set<String>>{};

  // What comes before.

  static const _notLetter = r'(?:^|[^\p{L}\p{M}\p{N}])';

  /// A subject and the pronouns after it, or pronouns only a verb has.
  static final _verbPlace = RegExp(
    "$_notLetter(?:"
    "(?:(?:je|tu|il|elle|on|ils|elles|ça|cela|qui)\\s+|[jc]['’])"
    "(?:(?:ne|me|te|se|nous|vous|le|la|les|lui|leur|y|en)\\s+|[nmtsl]['’])*"
    "|(?:ne|me|te|se)\\s+|[nmts]['’])\$",
    unicode: true,
  );

  /// An article, a determiner or a preposition, and maybe an adjective.
  static final _nounPlace = RegExp(
    "$_notLetter(?:"
    '(?:le|la|les|un|une|des|du|de|au|aux|à|en|sans|avec|ce|cet|cette|ces|mon'
    '|ma|mes|ton|ta|tes|son|sa|ses|notre|nos|votre|vos|leur|leurs|chaque'
    '|quel|quelle|deux|trois|plusieurs|quelques)'
    r'\s+(?:(?:bon|bonne|petit|petite|grand|grande|beau|belle|même|autre'
    r'|premier|première|premiers|premières)\s+)?'
    "|[ld]['’])\$",
    unicode: true,
  );

  static final _participlePlace = RegExp(
    '$_notLetter(?:ai|as|a|avons|avez|ont|avais|avait|avions|aviez|avaient'
    '|aura|aurai|auras|aurez|aurons|auront|aurais|aurait|avoir|ayant'
    '|suis|es|est|sommes|êtes|sont|étais|était|étions|étiez|étaient'
    '|sera|serai|seras|serez|serons|seront|serait|être|été)'
    r'\s+(?:(?:pas|plus|jamais|déjà|bien|mal|tout|toujours|trop|beaucoup'
    r'|encore|enfin)\s+)?$',
    unicode: true,
  );

  static bool _isVerbPlace(String before) => _verbPlace.hasMatch(before);
  static bool _isNotWePlace(String before) => !_wePlace.hasMatch(before);
  static bool _isNotVerbPlace(String before) => !_isVerbPlace(before);

  /// In `il le fait`, `le` is a pronoun.
  static bool _isNounPlace(String before) =>
      _nounPlace.hasMatch(before) && !_isVerbPlace(before);
  static bool _isNotNounPlace(String before) => !_isNounPlace(before);

  static final _gerundPlace = RegExp(
    "${_notLetter}en\\s+(?:(?:me|te|se|nous|vous|le|la|les|lui|leur|y)\\s+"
    "|[mtsl]['’])*\$",
    unicode: true,
  );

  static final _wePlace = RegExp(
    "${_notLetter}nous\\s+(?:(?:ne|nous|vous|le|la|les|lui|leur|y|en)\\s+"
    "|[nl]['’])*\$",
    unicode: true,
  );

  /// Endings that hardly any other word has.
  static final _onlyVerb = RegExp(r'(?:iez|raient|èrent|ront)$');

  static bool Function(String before)? _placeOfTense(
    String verb,
    String form,
  ) => form.endsWith('ant')
      ? _gerundPlace.hasMatch
      : form.endsWith('ions')
      ? _wePlace.hasMatch
      : _onlyVerb.hasMatch(form)
      ? null
      : _isDistinctVerb(verb, form) &&
            !FrenchWordForms.of(verb).participle.contains(form)
      ? _isNotNounPlace
      : _isVerbPlace;

  // Which forms are also other words.

  /// Whether [form], as a noun or adjective, is written as a verb may be:
  /// `livre`, `portes`.
  static bool _mayBeVerb(String form) =>
      form.length > 3 && (form.endsWith('e') || form.endsWith('es')) ||
      form == 'puis';

  /// Whether [word] is also a tense of an irregular verb, which is more often
  /// in a sentence: `est`, `fait`, `lit`, `but`. Not a participle, present
  /// or past, which is as often an adjective: `vivant`, `compris`.
  static bool _isAlsoCommonVerb(String word) =>
      !_alsoOtherWords.contains(word) &&
      !word.endsWith('ant') &&
      FrenchWordForms.irregularVerbsWith(word).any((verb) {
        final forms = FrenchWordForms.of(verb);
        return forms.present.contains(word) ||
            forms.tenses.contains(word) && !forms.participle.contains(word);
      });

  /// Those that are neither a noun nor most often a verb.
  static const _alsoOtherWords = {
    'puis', 'court', 'soit', 'vive', //
    'concours', 'discours', 'parcours', 'recours', 'secours',
  };

  /// Whether [form], in the present of [verb], is seldom another word.
  static bool _isDistinctVerb(String verb, String form) {
    if (_nounVerbs.contains(form)) return false;
    final silent = form.endsWith('e') || form.endsWith('es');
    return !silent ||
        _distinctVerbs.contains(verb) ||
        FrenchWordForms.isIrregularVerb(verb);
  }

  static Set<String> _words(String list) => list.split(' ').toSet();

  /// Verbs in -er whose forms in -e and -es are not also a common noun or
  /// adjective, unlike `porte` and `calme`.
  static final _distinctVerbs = _words(
    'accompagner acheter aimer ajouter appeler apporter arriver arrêter '
    'chanter chercher commencer considérer créer donner décider déclarer '
    'désirer employer envoyer espérer essayer exister exprimer fonctionner '
    'gagner habiter ignorer imaginer installer jeter lever manger mener '
    'monter nommer obliger observer occuper organiser oublier parler payer '
    'penser pleurer posséder prouver préférer préparer quitter raconter '
    'ramener rappeler regarder rentrer ressembler retourner retrouver '
    'réaliser répéter réveiller sembler séparer terminer travailler trouver '
    'utiliser éviter',
  );

  /// Forms that are also a common noun or another word.
  static final _nounVerbs = _words(
    'bois bout combat combats concours conduit discours parcours recours content cours court couvent dit écrit '
    'excellent fait fond fonds joint lis lit mets mort nuit offre offres '
    'parent part pars point président produit puis réduit ris secours sens '
    'sers sort sorts souris suffit tiens vis but bus vie vies vins vive vives '
    'voie voies aura sorte sortes tienne tiennes faille failles fonde fondes '
    'minerai para nota soit pus parte partes',
  );

  /// Forms of the commonest verbs that are too short to tell a word by.
  static final _shortVerbs = _words('es est a as ai');

  /// Participles that are also a common noun.
  static final _nounParticiples = _words(
    'été fait dit mort marché passé parti côté employé traité produit écrit',
  );

  static bool _isOther(String word, String form) =>
      _others.contains(form) ||
      word == 'suivre' && form == 'suis' ||
      word == 'voir' && (form == 'vis' || form == 'vit');

  /// Forms that are most often another word: `mais` isn't `mai`.
  static final _others = _words(
    'mais mois fois sous vers dans fils cours corps frais tapis tiens sois '
    'auras sus tu du comment dus',
  );

  /// Feminines and plurals that are most often a noun of their own.
  static final _otherNouns = _words(
    'partie parties marine marines morale morales moyenne moyennes capitale '
    'capitales pointe pointes commune communes droite droites nouvelles '
    'avenue avenues finale finales médecine romane romanes fonds partis '
    'seconde secondes centrale centrales portée portées issue issues '
    'conduite conduites découverte découvertes armée armées vue vues entrée '
    'entrées sortie sorties arrivée arrivées pensée pensées donnée données '
    'durée durées tenue tenues prise prises mise mises surprise surprises '
    'crainte craintes fumée fumées cuite cuites assise assises',
  );
}
