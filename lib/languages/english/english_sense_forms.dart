/// Finds an English meaning that starts with "to", "be" or an article, or that
/// is a verb's, in the translation of an example, which seldom has it as a dictionary writes it:
/// `to go` in "I went home", `a dog` in "The dogs bark"
/// ([EnglishSupport.senseForms]).
///
/// The endings are rules, and [_irregularVerbs] is a short list made with AI
/// (docs/ai-content.md). What they miss is marked with `**` by hand.
abstract final class EnglishSenseForms {
  /// The forms to look for when [sense] isn't there as written, the closest
  /// first: [core], which is [sense] without its leading words, then [core]
  /// inflected. Both are in lowercase.
  static List<List<String>> of(String sense, String core) => [
    [core],
    _inflected(sense, core),
  ];

  /// The forms of [sense], the meaning of a verb written without "to", when it
  /// isn't there as written: `went` for `go`. It is in lowercase.
  static List<List<String>> ofVerb(String sense) {
    final forms = _verbPhraseForms(sense);
    return forms.isEmpty ? const [] : [forms];
  }

  static List<String> _inflected(String sense, String core) {
    if (sense == 'to $core') return _verbPhraseForms(core);
    // "a bus stop": the last word takes the plural.
    if (_article.hasMatch(sense)) {
      final words = core.split(' ');
      final start = core.substring(0, core.length - words.last.length);
      return [for (final form in _sForms(words.last)) '$start$form'];
    }
    return const [];
  }

  /// "pick up" as "picked up": the verb is the first word. "be" is left as it
  /// is, as "is" and "are" are in too many sentences.
  static List<String> _verbPhraseForms(String phrase) {
    if (phrase == 'be') return const [];
    final words = phrase.split(' ');
    final rest = words.skip(1).map((word) => ' $word').join();
    return [for (final form in _verbForms(words.first)) '$form$rest'];
  }

  static final _article = RegExp(r'^(to )?(be )?(a|an|the) ');
  static final _letters = RegExp(r'^[a-z]{2,}$');
  static final _consonantY = RegExp(r'[^aeiou]y$');
  static final _sibilantOrO = RegExp(r'(?:s|x|z|ch|sh|o)$');

  /// One syllable ending in a single vowel and consonant: `stop`, `plan`.
  static final _shortSyllable = RegExp(r'^(?:[^aeiou]*|qu)[aeiou][^aeiouwxy]$');

  /// A longer word with that ending, which doubles its last letter only when
  /// stressed there: `admitted`, but `visited`.
  static final _shortEnding = RegExp(r'[^aeiou][aeiou][^aeiouwxy]$');

  /// [word] with the -s of a plural or of "she goes".
  static List<String> _sForms(String word) {
    if (!_letters.hasMatch(word)) return const [];
    if (_consonantY.hasMatch(word)) {
      return ['${word.substring(0, word.length - 1)}ies'];
    }
    return ['${word}s', if (_sibilantOrO.hasMatch(word)) '${word}es'];
  }

  static List<String> _verbForms(String verb) {
    if (!_letters.hasMatch(verb)) return const [];
    final irregular = _irregularVerbs[verb];
    final past = irregular?.split(' ') ?? _withEnding(verb, 'ed');
    return [..._sForms(verb), ..._withEnding(verb, 'ing'), ...past];
  }

  /// [verb] with [ending], `ed` or `ing`. A spelling that isn't a word, such
  /// as `visitted`, does no harm; one that is another verb's, such as
  /// `hoping` for `hop`, is left out.
  static List<String> _withEnding(String verb, String ending) {
    final start = verb.substring(0, verb.length - 1);
    if (ending == 'ed') {
      if (verb.endsWith('e')) return ['${verb}d'];
      if (_consonantY.hasMatch(verb)) return ['${start}ied'];
    } else {
      if (verb.endsWith('ie')) {
        return ['${verb.substring(0, verb.length - 2)}ying'];
      }
      if (verb.endsWith('e') && !RegExp(r'[eoy]e$').hasMatch(verb)) {
        return ['$start$ending'];
      }
    }
    final doubled = '$verb${verb[verb.length - 1]}$ending';
    if (_shortSyllable.hasMatch(verb)) return [doubled];
    return ['$verb$ending', if (_shortEnding.hasMatch(verb)) doubled];
  }

  /// The past forms of common irregular verbs, and "has". Verbs that stay
  /// the same, such as "put", need no entry.
  static const _irregularVerbs = {
    'become': 'became',
    'begin': 'began begun',
    'bite': 'bit bitten',
    'blow': 'blew blown',
    'break': 'broke broken',
    'bring': 'brought',
    'build': 'built',
    'buy': 'bought',
    'catch': 'caught',
    'choose': 'chose chosen',
    'come': 'came',
    'do': 'did done',
    'draw': 'drew drawn',
    'drink': 'drank drunk',
    'drive': 'drove driven',
    'eat': 'ate eaten',
    'fall': 'fell fallen',
    'feel': 'felt',
    'fight': 'fought',
    'find': 'found',
    'fly': 'flew flown',
    'forget': 'forgot forgotten',
    'get': 'got gotten',
    'give': 'gave given',
    'go': 'went gone',
    'grow': 'grew grown',
    'have': 'has had',
    'hear': 'heard',
    'hide': 'hid hidden',
    'hold': 'held',
    'keep': 'kept',
    'know': 'knew known',
    'leave': 'left',
    'lend': 'lent',
    'lose': 'lost',
    'make': 'made',
    'mean': 'meant',
    'meet': 'met',
    'pay': 'paid',
    'ride': 'rode ridden',
    'ring': 'rang rung',
    'rise': 'rose risen',
    'run': 'ran',
    'say': 'said',
    'see': 'saw seen',
    'sell': 'sold',
    'send': 'sent',
    'sing': 'sang sung',
    'sit': 'sat',
    'sleep': 'slept',
    'speak': 'spoke spoken',
    'spend': 'spent',
    'stand': 'stood',
    'steal': 'stole stolen',
    'swim': 'swam swum',
    'take': 'took taken',
    'teach': 'taught',
    'tell': 'told',
    'think': 'thought',
    'throw': 'threw thrown',
    'understand': 'understood',
    'wake': 'woke woken',
    'wear': 'wore worn',
    'win': 'won',
    'write': 'wrote written',
  };
}
