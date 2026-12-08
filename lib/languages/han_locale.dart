import 'dart:ui' show Locale;

/// The locale that tells a platform which shapes to draw Han characters
/// in (#474). Japanese, Simplified Chinese, Traditional Chinese (Taiwan and
/// Hong Kong) and Korean share most Han characters in Unicode, but each
/// writes many of them its own way (直, 骨, 角, 写), and the font a
/// platform picks for one depends on the text's locale.
abstract final class HanLocale {
  static const japanese = Locale.fromSubtags(
    languageCode: 'ja',
    countryCode: 'JP',
  );
  static const simplifiedChinese = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hans',
    countryCode: 'CN',
  );
  static const traditionalChinese = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
    countryCode: 'TW',
  );
  static const hongKongChinese = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
    countryCode: 'HK',
  );
  static const korean = Locale.fromSubtags(
    languageCode: 'ko',
    countryCode: 'KR',
  );

  /// The locale of [language], a lesson's language tag or a language
  /// switch's key (`ja`, `zh-CN`, `zh-tw`, `yue`), when it is written with
  /// Han characters; null for any other language:
  /// - `ja`: Japanese;
  /// - `zh`, `cmn` (and `zh-CN`, `zh-SG`, `zh-Hans`): Simplified Chinese;
  /// - `zh-TW`, `zh-Hant`: Traditional Chinese as in Taiwan;
  /// - `zh-HK`, `zh-MO`, `yue`: Traditional Chinese as in Hong Kong;
  /// - `ko`: Korean, whose Hanja follow the Korean shapes.
  static Locale? of(String? language) {
    if (language == null) return null;
    final [code, ...rest] = language
        .trim()
        .toLowerCase()
        .replaceAll('_', '-')
        .split('-');
    final subtags = rest.toSet();
    switch (code) {
      case 'ja':
        return japanese;
      case 'ko':
        return korean;
      case 'yue':
        return hongKongChinese;
      case 'zh' || 'cmn':
        if (subtags.contains('hk') || subtags.contains('mo')) {
          return hongKongChinese;
        }
        if (subtags.contains('tw') || subtags.contains('hant')) {
          return traditionalChinese;
        }
        return simplifiedChinese;
    }
    return null;
  }

  /// The Noto font on Google Fonts with [locale]'s shapes: Noto Sans JP,
  /// SC, TC, HK or KR. Null for a locale not of [of].
  static String? notoFontOf(Locale? locale) => switch (locale?.countryCode) {
    'JP' => 'Noto Sans JP',
    'CN' => 'Noto Sans SC',
    'TW' => 'Noto Sans TC',
    'HK' => 'Noto Sans HK',
    'KR' => 'Noto Sans KR',
    _ => null,
  };

  /// Whether [codePoint] is drawn differently by the fonts of different
  /// [of] locales: Han characters, kana, and the CJK punctuation and
  /// full-width forms, which sit apart in each. Not Hangul: only a Korean
  /// font has it, so it is drawn with Korean shapes whatever the locale,
  /// and loading it for a large Korean library would fetch most of a font.
  static bool isLanguageSpecific(int codePoint) =>
      (codePoint >= 0x2E80 &&
          codePoint < 0x3130) || // radicals, CJK punctuation, kana
      (codePoint >= 0x3190 && codePoint < 0xA000) || // kanbun, CJK, ideographs
      (codePoint >= 0xF900 && codePoint < 0xFB00) || // compatibility ideographs
      (codePoint >= 0xFE30 && codePoint < 0xFE50) || // CJK compatibility forms
      (codePoint >= 0xFF00 && codePoint < 0xFFF0) || // half- and full-width
      (codePoint >= 0x20000 && codePoint < 0x40000); // CJK extensions
}
