import '../language_support.dart';
import 'english_sense_forms.dart';

/// English, as the language of a word's meaning: a sense is the same with
/// or without a leading "to", "be" or article.
class EnglishSupport extends LanguageSupport {
  const EnglishSupport() : super.withCode('en');

  static final _fillers = RegExp(r'^(to )?(be )?((a|an|the) )?');

  @override
  String senseCore(String sense) => sense.replaceFirst(_fillers, '');

  /// For a sense with leading words to drop, and for a verb without "to"; any
  /// other is looked for as it is written.
  @override
  List<List<String>> senseForms(String sense, {bool isVerb = false}) {
    final whole = sense.toLowerCase();
    final core = senseCore(whole);
    if (core != whole) return EnglishSenseForms.of(whole, core);
    return isVerb ? EnglishSenseForms.ofVerb(whole) : const [];
  }
}
