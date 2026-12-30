/// Reads the Cantonese words of English Wiktionary's Chinese entries, as
/// Kaikki has them (https://kaikki.org/dictionary/Chinese/). Plain Dart, for
/// `tool/wiktionary/build.dart`.
library;

import '../../../services/dictionary/wiktionary/wiktionary_data.dart';
import '../../../services/dictionary/wiktionary/wiktionary_reader.dart';
import '../../mandarin/wiktionary/mandarin_word_use.dart';
import '../../mandarin/wiktionary/wiktionary_json.dart';
import '../../mandarin/wiktionary/wiktionary_names.dart';
import 'cantonese_word_use.dart';

/// The words with a Jyutping reading, those Cantonese shares with Mandarin
/// too: read as Mandarin's are, except for what is Cantonese.
class CantoneseWiktionaryJson extends MandarinWiktionaryJson {
  /// The levels are the old HSK's, which is Mandarin's.
  @override
  List<String> get levels => const [];

  @override
  MandarinWordUse newWordUse() => CantoneseWordUse();

  /// Tells what is Cantonese's own from the words shared with Mandarin, over
  /// ten times as many. Otherwise lessons go by subject, part of speech and
  /// examples, as the other languages' do.
  @override
  Iterable<(WiktionaryTagKind, String, String)> usageOf(KaikkiSense sense) => [
    if (sense.tags.contains('Cantonese'))
      (WiktionaryTagKind.region, 'Cantonese', 'marked Cantonese'),
  ];

  @override
  String get readingSystem => 'Jyutping';

  @override
  (String, String) readings(Map<String, Object?> json) {
    final listed = <String>[];
    for (final sound in WiktionaryReader.maps(json['sounds'])) {
      final tags = WiktionaryReader.strings(sound['tags']);
      if (!tags.contains('Cantonese') || !tags.contains('Jyutping')) continue;
      final reading = readingOf('${sound['zh_pron'] ?? ''}');
      if (_jyutping.hasMatch(reading)) listed.add(reading);
    }
    return (listed.isEmpty ? '' : readingUsed(json, listed), '');
  }

  static final _jyutping = RegExp(r'^[a-z]+[1-6](?:[ .]*[a-z]+[1-6])*$');

  @override
  bool isOurs(Set<String> tags) =>
      tags.contains('Cantonese') ||
      !tags.any(WiktionaryNames.otherVarieties.contains) &&
          !tags.any(WiktionaryNames.mandarin.contains);

  @override
  String labelledOf(Map<String, Object?> json) =>
      WiktionaryReader.labelledGloss(json);

  /// Only sentences read in Jyutping: the others are Mandarin's.
  @override
  bool isOurExample(Set<String> tags, String text, String romanization) =>
      tags.contains('Jyutping') &&
      // One marked so is read in pinyin.
      _syllable.hasMatch(readingOf(romanization)) &&
      tags.difference(const {
        'Traditional-Chinese',
        'Simplified-Chinese',
        'Jyutping',
        'Cantonese',
        'Guangzhou-Cantonese',
      }).isEmpty;

  /// Jyutping with its tones as digits, as lessons write it: `sai1` for
  /// `sai¹`. A tone that changes (`mei⁵⁻¹`) is given as it is said, `mei1`.
  @override
  String readingOf(String romanization) =>
      _digits(romanization).replaceAllMapped(_changed, (match) => match[2]!);

  /// `mei5` for `mei⁵⁻¹`.
  @override
  String unchangedReading(String romanization) =>
      _digits(romanization).replaceAllMapped(_changed, (match) => match[1]!);

  static String _digits(String romanization) {
    var text = romanization;
    for (final (digit, raised) in '⁰¹²³⁴⁵⁶⁷⁸⁹'.split('').indexed) {
      text = text.replaceAll(raised, '$digit');
    }
    return text.trim();
  }

  static final _syllable = RegExp('[a-z][1-6]');
  static final _changed = RegExp('([1-6])[⁻-]([1-6])');
}
