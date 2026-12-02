import '../language_support.dart';

/// English, as the language of a word's meaning: a sense is the same with
/// or without a leading "to", "be" or article.
class EnglishSupport extends LanguageSupport {
  const EnglishSupport() : super.withCode('en');

  static final _fillers = RegExp(r'^(to )?(be )?((a|an|the) )?');

  @override
  String senseCore(String sense) => sense.replaceFirst(_fillers, '');
}
