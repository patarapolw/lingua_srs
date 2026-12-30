/// A piece of a reading as it is shown. Plain Dart, apart from how it is
/// drawn (`reading_style.dart`), for the tools that read pinyin without
/// Flutter (`tool/wiktionary/build.dart`).
library;

/// A piece of a reading as it is shown: a syllable with its [tone], or text
/// between syllables, without one.
typedef ReadingPart = ({String text, int? tone});
