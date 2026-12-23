import '../word_in_sentence.dart';
import 'japanese_conjugation.dart';

/// Finds a Japanese word in a sentence, by its plain text or conjugated
/// ([JapaneseConjugation]) ([JapaneseSupport.findInSentences]).
///
/// - A word of one character is not looked for: 人 is most often part of
///   another word (人気).
/// - A word of two or three kana is easily part of other text (いす in
///   食べています, いく in 続いた), so it has to look like a word of its own:
///   in hiragana, after a particle or the start of a phrase, and with a
///   particle, a verb ending or a break after it; in katakana, with no
///   other katakana around it (パン isn't in フライパン).
///
/// Japanese has no spaces, so this misses some, such as a word right after
/// another in kana.
abstract final class JapaneseSentenceForms {
  static final _kana = RegExp(r'^[ぁ-ゖァ-ヺー]+$');
  static final _katakana = RegExp(r'^[ァ-ヺー]+$');
  static final _han = RegExp(r'^[\p{Script=Han}々]$', unicode: true);

  static Iterable<WordInSentence> of(String form) {
    final word = form.trim();
    final length = word.runes.length;
    if (length < 2) return const [];
    if (length > 3 || !_kana.hasMatch(word)) {
      return [?_conjugated(word), if (!_isOneKanjiSuru(word)) .text(word)];
    }
    if (_katakana.hasMatch(word)) {
      return [.pattern(word, '(?<![ァ-ヺー])$word(?![ァ-ヺー])')];
    }
    return _shortKana(word);
  }

  /// 対する and 愛する: 対する is in 反対する too, and 愛 in 可愛い.
  static bool _isOneKanjiSuru(String word) =>
      word.length == 3 && word.endsWith('する') && _han.hasMatch(word[0]);

  /// Endings of a する verb's first part that make it a phrase (気にする),
  /// which is not found without する: 気に is in 気に入る.
  static const _particles = 'にをとがは';

  static WordInSentence? _conjugated(String word) {
    final pattern = JapaneseConjugation.patternOf(word);
    if (pattern == null) return null;
    final suru = word.endsWith('する');
    final stem = word.substring(0, word.length - (suru ? 2 : 1));
    final oneKanji = _isOneKanjiSuru(word);
    final needsSuru = oneKanji || suru && _particles.contains(stem.at(-1));
    final ru = !suru && word.endsWith('る') && word != '来る';
    return .where(
      stem,
      (sentence) => pattern.allMatches(sentence).any((match) {
        if (needsSuru && match.end - match.start == stem.length) return false;
        if (oneKanji && match.start > 0) {
          return !_han.hasMatch(sentence[match.start - 1]);
        }
        // No -る verb goes on like this, but others with its kanji do: 着いた
        // is 着く, 見せる isn't 見る, and 水着で is a noun.
        final next = match.start + stem.length;
        return !ru ||
            next >= sentence.length ||
            !'いうだでばせ'.contains(sentence[next]);
      }),
    );
  }

  // Short words in kana.

  /// What a kana word can follow, besides a break: a particle after a word
  /// in kanji or katakana, or after a common word in kana, and a few common
  /// adverbs. A particle's kana after other hiragana is often part of a word
  /// (さがして), and so is the と of 落とした.
  static const _before =
      '(?<=^|[^ぁ-ゖァ-ヺー一-鿿㐀-䶿々]|を'
      '|(?:[ァ-ヺー一-鿿㐀-䶿々0-9０-９A-Za-z」』）]'
      '|これ|それ|あれ|どれ|ここ|そこ|どこ|わたし|ぼく|あなた|だれ|なに'
      '|きょう|あした|きのう|こと|とき|ひと|さん|くん|ちゃん)'
      '(?<![落逃焦転剥])(?:には|では|とは|にも|でも|[はがにのとでもへ])'
      '|とても|もう|まだ|また|よく|すこし|もっと|ちょっと|たくさん|この|その|あの)';

  /// The end of the text or a character that isn't hiragana.
  static const _break = r'$|[^ぁ-ゖー]';

  /// What can follow a noun, or a verb or adjective in its dictionary form.
  static const _afterWord =
      '(?=$_break|は|が(?!とう)|を|に|の|と|で|へ(?!ん)|(?<!いつ)も(?![うちのっ])'
      '|から|まで|より|だけ|など|じゃ|なら|さん'
      '|だ(?=$_break|よ|ね|っ|と|か)|[かねよ](?=$_break))';

  /// What can follow a verb ending in た or る.
  static const _afterVerb =
      '(?=$_break|が|の|と|か(?!い)|よ|ね|こと|ひと|もの|ん(?:で|だ)|ので'
      '|から|まで|だけ|だろ|で(?:す|しょ)|なら)';

  static Iterable<WordInSentence> _shortKana(String word) {
    WordInSentence find(String start, String rest) =>
        .pattern(start, '$_before$start(?:$rest)');
    // な of a な-adjective (きれいな, すきな); おとな isn't おと.
    final na = word.length == 3 || word.endsWith('き') ? '|(?=な)' : '';
    const adjective = 'かった|くない|くなかった|くて|ければ|すぎ|そう(?=$_break|だ|で|な|に)';
    switch (word) {
      case 'いい':
        return [find('いい', _afterWord), find('よ', 'かった|く(?:ない|なかった|て)|ければ')];
      case 'する':
        return [
          find('す', 'る$_afterVerb|れば'),
          find('し', '$_masu|$_ta|$_nai|よう$_afterVerb|ながら'),
          find('さ', '[せれ](?:る|た|て|ま|な)'),
        ];
      case 'くる':
        return [
          find('く', 'る$_afterVerb|れば'),
          find('き', '$_masu|$_ta'),
          find('こ', '$_nai|よう$_afterVerb|られ|させ'),
        ];
    }
    final stem = word.substring(0, word.length - 1);
    final ending = word.at(-1);
    return [
      find(word, '$_afterWord$na'),
      if (ending == 'い')
        find(
          stem,
          stem.length > 1 ? '$adjective|[くさ]$_afterAdverb' : adjective,
        ),
      if (ending == 'る' && _iOrE.contains(stem.at(-1)))
        find(
          stem,
          '$_masu|$_ta|$_nai|る$_afterVerb|れば|よう$_afterVerb|られ|させ|ながら|すぎ',
        ),
      // いる is far more often 居る than 要る, whose いって is 行って or 言って.
      if (_godan[ending] case final row? when word != 'いる')
        find(stem, _godanForms(ending, word == 'いく' ? 'っ' : row.sound, row)),
    ];
  }

  /// What can follow く or さ of an adjective of three kana: はやくなる.
  static const _afterAdverb = '(?=$_break|な|し|は|が|を|も)';

  static const _masu = 'ま(?:す|した|せん|しょう|して)|た(?:い|かった|くな|くて)';
  static const _ta = 'た(?:ら|り)|た$_afterVerb|て';
  static const _nai = 'な(?:い|かった|くて|ければ|きゃ)';

  static const _iOrE = 'いきしちにひみりぎじぢびぴえけせてねへめれげぜでべぺ';

  /// By a godan verb's last kana: that kana in the あ, い, え and お rows, and
  /// its sound before て and た.
  static const _godan = {
    'う': (a: 'わ', i: 'い', e: 'え', o: 'お', sound: 'っ'),
    'く': (a: 'か', i: 'き', e: 'け', o: 'こ', sound: 'い'),
    'ぐ': (a: 'が', i: 'ぎ', e: 'げ', o: 'ご', sound: 'い'),
    'す': (a: 'さ', i: 'し', e: 'せ', o: 'そ', sound: 'し'),
    'つ': (a: 'た', i: 'ち', e: 'て', o: 'と', sound: 'っ'),
    'ぶ': (a: 'ば', i: 'び', e: 'べ', o: 'ぼ', sound: 'ん'),
    'む': (a: 'ま', i: 'み', e: 'め', o: 'も', sound: 'ん'),
    'る': (a: 'ら', i: 'り', e: 'れ', o: 'ろ', sound: 'っ'),
  };

  /// The endings of a godan verb after its stem. いぬ and other nouns in ぬ
  /// aren't verbs, so しぬ is only found as it is.
  static String _godanForms(
    String ending,
    String sound,
    ({String a, String i, String e, String o, String sound}) row,
  ) {
    final ta = 'ぐぶむ'.contains(ending) ? 'だ(?:ら|り)|だ$_afterVerb|で' : _ta;
    return [
      '$ending$_afterVerb',
      '${row.a}(?:$_nai|[せれ](?:る|た|て|ま|な))',
      '${row.i}(?:$_masu|ながら|すぎ)',
      '${row.e}(?:ば|る$_afterVerb|$_nai|ま(?:す|せん|した))',
      '${row.o}う$_afterVerb',
      '$sound(?:$ta)',
    ].join('|');
  }
}

extension on String {
  /// The character at [index], counted from the end when negative.
  String at(int index) => this[index < 0 ? length + index : index];
}
