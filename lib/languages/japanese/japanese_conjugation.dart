import '../language_support.dart';

/// Finds a Japanese verb or い-adjective, given in its dictionary form, as it
/// is conjugated in a sentence: `食べる` in `食べました`, `飲む` in `飲んだ`,
/// `高い` in `高かった` ([JapaneseSupport.inflectedForms]).
///
/// The rules are strict: each kind of word has only its own endings, so a
/// godan `飲む` is found as `飲み`, `飲ま`, `飲ん` and the rest of the ま row,
/// never as `飲ら`. What the rules miss is marked with `**` by hand.
abstract final class JapaneseConjugation {
  /// The pattern for [word]'s conjugated forms, or null when [word] isn't a
  /// verb or an い-adjective, or has nothing before its ending to anchor on.
  static RegExp? patternOf(String word) {
    final alternatives = _alternatives(word.trim());
    if (alternatives.isEmpty) return null;
    return RegExp(alternatives.map((a) => '(?:$a)').join('|'));
  }

  /// Whether [form], a whole word, is [word] conjugated: `食べました` is
  /// `食べる`, `高かった` is `高い`. A word is not a form of itself.
  static bool isFormOf(String word, String form) {
    if (word == form) return false;
    final pattern = _whole.putIfAbsent(word, () {
      if (_whole.length >= 4096) _whole.clear();
      final alternatives = _alternatives(word.trim());
      if (alternatives.isEmpty) return null;
      return RegExp('^(?:${alternatives.join('|')})\$');
    });
    return pattern?.hasMatch(form.trim()) ?? false;
  }

  /// [isFormOf]'s patterns by word: Find duplicates asks for one word many
  /// times.
  static final _whole = <String, RegExp?>{};

  static List<String> _alternatives(String word) {
    if (word.length < 2) return const [];

    // する alone needs an ending: し or さ by themselves are in many words.
    if (word == 'する') {
      return ['す(?:る|れば?)(?:$_aux)*', '(?:し|さ|せ)(?:$_aux)+', 'しろ|せよ'];
    }
    // する verbs: 勉強する → 勉強します, 勉強した, 勉強させる; する alone.
    if (word.endsWith('する')) {
      final base = RegExp.escape(word.substring(0, word.length - 2));
      return ['$base$_suru'];
    }
    // 来る, くる: 来ます, 来ない, きた, こない, くれば.
    if (word == '来る') return ['来(?:$_aux)+', '来い'];
    if (word == 'くる') {
      return ['く(?:る|れば?)(?:$_aux)*', '(?:き|こ)(?:$_aux)+', 'こい'];
    }
    // いい is よかった, よくない; 良い follows the い-adjective rule.
    if (word == 'いい') return ['いい', 'よ$_adjective'];

    final ending = word[word.length - 1];
    final stem = word.substring(0, word.length - 1);
    final escaped = RegExp.escape(stem);
    final last = stem[stem.length - 1];

    // い-adjectives: 高い → 高く, 高かった, 高ければ, 高さ, 高そう.
    if (ending == 'い' && _endsAdjective(last)) {
      return ['$escaped$_adjective'];
    }

    var row = _godanRows[ending];
    if (row == null) return const [];
    // 行く is 行って and 行った, not 行いて.
    if (stem.endsWith('行') || word == 'いく') row = '$rowっ';
    return [
      // An -いる/-える verb, or one whose kanji hides the vowel before る,
      // may be ichidan (食べる → 食べます), so it is looked for both ways.
      if (ending == 'る' && _mayBeIchidan(last)) '$escaped(?:$_aux)+',
      '$escaped[$row](?:$_aux)*',
    ];
  }

  /// The kana a godan verb's last syllable becomes, by that syllable: its
  /// row, and the sound change of its て and た forms (`っ`, `ん`, `い`).
  static const _godanRows = {
    'う': 'わいうえおっ',
    'く': 'かきくけこい',
    'ぐ': 'がぎぐげごい',
    'す': 'さしすせそ',
    'つ': 'たちつてとっ',
    'ぬ': 'なにぬねのん',
    'ぶ': 'ばびぶべぼん',
    'む': 'まみむめもん',
    'る': 'らりるれろっ',
  };

  /// Kana of the い and え rows, which come before an ichidan verb's る.
  static const _iOrE =
      'いきしちにひみりぎじぢびぴえけせてねへめれげぜでべぺ'
      'イキシチニヒミリギジヂビピエケセテネヘメレゲゼデベペ';

  static bool _mayBeIchidan(String before) =>
      _iOrE.contains(before) || Scripts.han.hasMatch(before);

  /// An い-adjective's stem ends in kanji or in kana other than い
  /// (`高い`, `おいしい`, `たのしい`); a word ending `いい` here is not one.
  static bool _endsAdjective(String before) =>
      before != 'い' &&
      (Scripts.han.hasMatch(before) || Scripts.kana.hasMatch(before));

  /// The endings that follow a verb's stem or each other, longest first so
  /// that `ませんでした` wins over `ません`. Particles (`が`, `を`, `に`,
  /// `は`, `の`, `と`, `も`, `か`, `ね`) are left out, so a match ends before
  /// them, and so is the copula: `食べたいです` is found as `食べたい`. `い`
  /// is the start of `いる` after `て` (`食べています`, `食べていない`).
  static final String _aux = ([
    'ませんでした',
    'ましょう',
    'ません',
    'ました',
    'ます',
    'まし',
    'なかった',
    'なければ',
    'なきゃ',
    'なくて',
    'なく',
    'ない',
    'ず',
    'たかった',
    'たくない',
    'たくて',
    'たく',
    'たい',
    'たら',
    'たり',
    'だら',
    'だり',
    'た',
    'だ',
    'て',
    'で(?!す|しょ)',
    'ば',
    'られる',
    'られ',
    'させる',
    'させ',
    'れる',
    'れ',
    'せる',
    'せ',
    'よう',
    'ろ',
    'る',
    'う',
    'い',
    'おく',
    'おき',
    'おい',
    'しまう',
    'しまっ',
    'ちゃう',
    'ちゃっ',
    'じゃう',
    'じゃっ',
    'ください',
  ]..sort((a, b) => b.length.compareTo(a.length))).join('|');

  /// What follows the noun of a する verb: its forms, or nothing, as
  /// `勉強` alone is the same word.
  static final String _suru = '(?:(?:する|すれば?|しろ|せよ|し|さ|せ)(?:$_aux)*)?';

  /// The endings of an い-adjective after its stem.
  static const String _adjective =
      '(?:かった|かろう|ければ|くて|くない|くなかった|く|い|さ|そう|すぎ(?:る|た|ます|て)?)';
}
