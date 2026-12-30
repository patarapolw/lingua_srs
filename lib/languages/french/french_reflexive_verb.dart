import '../word_in_sentence.dart';
import 'french_word_forms.dart';

/// A French verb listed with its pronoun, such as `se lever` or `s'appeler`,
/// which a sentence has in two parts: `je me lève`, `il s'est levé`,
/// `lève-toi`.
///
/// The whole of it is one place, pronoun included, with what stands between
/// its parts (`me suis pas levé`), as Wiktionary marks it. Words after the
/// verb belong to it (`se changer les idées`), except a preposition
/// (`se souvenir de`), which can be left out or joined (`du`).
class FrenchReflexiveVerb {
  FrenchReflexiveVerb._(this._verb, this._adverb, this._rest);

  /// [word], in lowercase, as such a verb; null when it isn't one.
  static FrenchReflexiveVerb? parse(String word) {
    final match = _listed.firstMatch(word);
    if (match == null) return null;
    final verb = match[2]!;
    if (FrenchWordForms.of(verb).present.isEmpty) return null;
    final rest = match[3] ?? '';
    return FrenchReflexiveVerb._(
      verb,
      match[1] ?? '',
      _prepositions.contains(rest) ? '' : rest,
    );
  }

  static final _listed = RegExp(
    "^(?:se\\s+|s['’])(?:(en|y)\\s+)?([a-zà-öø-ÿœ]{2,})(?:\\s+(.+))?\$",
  );

  static const _prepositions = {'à', 'de', 'en', 'sur', 'dans', 'avec'};

  /// [query], a search in lowercase, without the pronoun of its verb: a
  /// sentence can have another one (`me` for `se lever`).
  static String withoutPronoun(String query) =>
      query.replaceFirst(_pronounFirst, '');

  static final _pronounFirst = RegExp("^(?:(?:me|te|se)\\s+|[mts]['’])");

  /// The infinitive, without its pronoun.
  final String _verb;

  /// `en` or `y` of `s'en aller` and `s'y prendre`, or empty.
  final String _adverb;

  /// The words after the verb that belong to it, or empty.
  final String _rest;

  static final _etre = {'être', ...FrenchWordForms.of('être').all};

  Set<String> get _finite {
    final forms = FrenchWordForms.of(_verb);
    return {...forms.present, ...forms.tenses};
  }

  /// Finds it in its own example.
  RegExp get pattern {
    final participle = FrenchWordForms.of(_verb).participle;
    return RegExp(
      [
        _withPronoun(_anyPronoun, _any({_verb, ..._finite})),
        _withPronoun(_anyPronoun, _compound(participle)),
        _imperative(_any(_finite), 'toi|vous|nous'),
      ].join('|'),
      caseSensitive: false,
      unicode: true,
    );
  }

  /// Finds it in any sentence. There the pronoun has to be the subject's own,
  /// since `il me lève` is `lever`.
  Iterable<WordInSentence> get inSentences {
    final participle = FrenchWordForms.of(_verb).participle;
    return [
      for (final form in _finite)
        _find(
          form,
          [
            _withPronoun(_ownPronoun, form),
            // comment t'appelles-tu, comment vous appelez-vous
            _withPronoun("$_start(?:te\\s+|t['’])", '$form-tu'),
            _withPronoun('${_start}vous\\s+', '$form-vous'),
            _imperative(form, 'toi'),
          ].join('|'),
        ),
      _find(_verb, _withPronoun(_infinitivePronoun, _verb)),
      for (final form in participle)
        _find(form, _withPronoun(_ownPronoun, _compound({form}))),
    ];
  }

  static WordInSentence _find(String form, String pattern) {
    late final regExp = RegExp(pattern, caseSensitive: false, unicode: true);
    // Most sentences are ruled out by the form, which is far quicker.
    return .where(
      form,
      (sentence) =>
          sentence.toLowerCase().contains(form) && regExp.hasMatch(sentence),
    );
  }

  static const _start = r'(?<![\p{L}\p{M}\p{N}])';
  static const _end = r'(?![\p{L}\p{M}\p{N}])';

  static const _anyPronoun = "$_start(?:(?:me|te|se|nous|vous)\\s+|[mts]['’])";
  static const _ownPronoun =
      "$_start(?:(?:se\\s+|s['’])"
      "|(?<=${_start}je\\s+(?:ne\\s+)?)(?:me\\s+|m['’])"
      "|(?<=${_start}tu\\s+(?:ne\\s+)?)(?:te\\s+|t['’])"
      '|(?<=${_start}nous\\s+(?:ne\\s+)?)nous\\s+'
      '|(?<=${_start}vous\\s+(?:ne\\s+)?)vous\\s+)';

  /// je vais me lever, tu dois te lever.
  static const _infinitivePronoun =
      "$_start(?:(?:se\\s+|s['’])"
      "|(?<=$_start(?:je\\s|j['’])[^.,;:!?]{1,30})(?:me\\s+|m['’])"
      "|(?<=${_start}tu\\s[^.,;:!?]{1,30})(?:te\\s+|t['’])"
      '|(?<=${_start}nous\\s[^.,;:!?]{1,30})nous\\s+'
      '|(?<=${_start}vous\\s[^.,;:!?]{1,30})vous\\s+)';

  String _withPronoun(String pronoun, String verb) {
    final between = _adverb.isEmpty
        ? "(?:(?:le|la|les|en|y)\\s+|l['’])?"
        : '$_adverb\\s+';
    return '$pronoun$between$verb$_end$_after';
  }

  /// me suis levé, me suis pas encore levé.
  static String _compound(Set<String> participle) =>
      '${_any(_etre)}\\s+(?:(?:pas|plus|jamais|déjà|encore|bien|mal|tous'
      '|toutes|tout|vite|vraiment|enfin|toujours|trop)\\s+){0,2}'
      '${_any(participle)}';

  /// lève-toi, va-t'en, allez-vous-en.
  String _imperative(String verb, String pronouns) => _adverb.isEmpty
      ? '$_start$verb-(?:$pronouns)$_end$_after'
      : "$_start$verb-(?:t['’]|(?:$pronouns)-)$_adverb$_end$_after";

  String get _after => _rest.isEmpty
      ? ''
      : '\\s+${_rest.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+')}'
            '$_end';

  static String _any(Iterable<String> words) => '(?:${words.join('|')})';
}
