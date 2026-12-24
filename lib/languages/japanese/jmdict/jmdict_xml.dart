/// Reads JMdict's own XML (`JMdict_e_examp`, with English meanings and
/// example sentences) into the entries the app keeps. Plain Dart: `tool/jmdict/build.dart` runs it when
/// the web demo is deployed, so no phone has to read 60 MB of XML.
library;

import 'package:xml/xml.dart' show XmlDefaultEntityMapping;

import 'jmdict_data.dart';

abstract final class JmdictXml {
  static final _entity = RegExp(r'<!ENTITY\s+(\S+)\s+"([^"]*)">');
  static final _created = RegExp(r'JMdict created:\s*(\d{4}-\d\d-\d\d)');
  static final _element = RegExp(r'^<([a-z_]+)(?:\s[^>]*)?>(.*)</\1>$');
  static const _xmlText = XmlDefaultEntityMapping.xml();

  /// The kinds of the elements that tag a sense.
  static const _kinds = {
    'pos': JmdictTagKind.partOfSpeech,
    'field': JmdictTagKind.subject,
    'misc': JmdictTagKind.usage,
    'dial': JmdictTagKind.dialect,
  };

  /// Marks on a way of writing or reading a word that is not one to learn
  /// it in: for searching only, outdated, rare or irregular.
  static const _unusual = {'sK', 'oK', 'rK', 'iK', 'sk', 'ok', 'rk', 'ik'};

  /// The most English meanings kept for a sense.
  static const maxGlosses = 5;

  /// Reads [lines], the file as JMdict writes it: an element a line.
  /// Throws a [FormatException] when there are no entries in it.
  static (JmdictHeader, List<JmdictEntry>) read(Iterable<String> lines) {
    final descriptions = <String, String>{};
    final tags = <String, JmdictTag>{
      for (final tag in const [
        JmdictTag.common,
        JmdictTag.anyVerb,
        JmdictTag.anyAdjective,
      ])
        tag.code: tag,
    };
    final entries = <JmdictEntry>[];
    var date = '';
    _Entry? entry;
    _Form? form;
    _Sense? sense;
    _Example? example;

    for (final raw in lines) {
      final line = raw.trim();
      if (entry == null) {
        if (line == '<entry>') {
          entry = _Entry();
        } else if (_entity.firstMatch(line) case final match?) {
          descriptions[match[1]!] = _xmlText.decode(match[2]!);
        } else if (_created.firstMatch(line) case final match?) {
          date = match[1]!;
        }
        continue;
      }
      switch (line) {
        case '</entry>':
          if (entry.build() case final built?) entries.add(built);
          entry = null;
          continue;
        case '<k_ele>':
          entry.kanji.add(form = _Form());
          continue;
        case '<r_ele>':
          entry.kana.add(form = _Form());
          continue;
        case '<sense>':
          entry.senses.add(sense = _Sense());
          continue;
        case '</sense>':
          // A sense without a part of speech has the one before it.
          if (sense!.partsOfSpeech.isEmpty && entry.senses.length > 1) {
            sense.partsOfSpeech.addAll(
              entry.senses[entry.senses.length - 2].partsOfSpeech,
            );
          }
          continue;
        case '<re_nokanji/>':
          form!.noKanji = true;
          continue;
        case '<example>':
          example = _Example();
          continue;
        case '</example>':
          if (example!.build() case final built?) sense!.examples.add(built);
          example = null;
          continue;
      }
      final match = _element.firstMatch(line);
      if (match == null) continue;
      final name = match[1]!;
      final text = match[2]!;
      switch (name) {
        case 'ent_seq':
          entry.id = int.parse(text);
        case 'keb' || 'reb':
          form!.text = _xmlText.decode(text);
        case 'ke_pri' || 're_pri':
          form!.marks.add(text);
        case 'ke_inf' || 're_inf':
          form!.unusual |= _unusual.contains(_code(text));
        case 're_restr':
          form!.onlyFor.add(_xmlText.decode(text));
        case 'stagk' || 'stagr':
          sense!.onlyFor.add(_xmlText.decode(text));
        case 'pos' || 'field' || 'misc' || 'dial':
          final code = _code(text);
          final kind = _kinds[name]!;
          tags.putIfAbsent(
            code,
            () => JmdictTag(
              code: code,
              kind: kind,
              label: _label(code, descriptions[code] ?? code),
            ),
          );
          (name == 'pos' ? sense!.partsOfSpeech : sense!.others).add(code);
        case 'ex_srce':
          example?.tatoeba = int.tryParse(text);
        case 'ex_text':
          example?.word = _xmlText.decode(text);
        // The Japanese is marked; a translation is English by default.
        case 'ex_sent' when line.contains('xml:lang="jpn"'):
          example?.japanese = _xmlText.decode(text);
        case 'ex_sent':
          example?.english ??= _xmlText.decode(text);
        case 'gloss':
          if (sense!.glosses.length < maxGlosses) {
            sense.glosses.add(_xmlText.decode(text));
          }
      }
    }
    if (entries.isEmpty) {
      throw const FormatException('No JMdict entries found.');
    }
    return (
      JmdictHeader(
        date: date,
        entries: entries.length,
        tags: tags.values.toList(),
      ),
      entries,
    );
  }

  /// JMdict's names of its grammar terms in romaji, `(futsuumeishi)`.
  static final _romaji = RegExp(
    r' \((?:futsuumeishi|keiyoushi|keiyodoshi|fukushi|rentaishi|kandoushi|'
    r'sonkeigo|teineigo|kenjougo)\)',
  );

  /// JMdict's description of a tag, without the romaji. Its *noun (common)*
  /// is an ordinary noun, not a common word: just a noun here.
  static String _label(String code, String description) =>
      _names[code] ?? description.replaceAll(_romaji, '');

  /// Names learners know, for JMdict's longer ones.
  static const _names = {
    'n': 'noun',
    'vs': 'noun used with する',
    'adj-i': 'い-adjective',
    'adj-na': 'な-adjective',
    'adj-no': 'noun used with の',
    'uk': 'usually written in kana',
  };

  /// `&v5k;` as `v5k`.
  static String _code(String text) => text.startsWith('&') && text.endsWith(';')
      ? text.substring(1, text.length - 1)
      : text;
}

class _Form {
  String text = '';
  final marks = <String>[];

  /// The words in kanji a reading is only for, or empty.
  final onlyFor = <String>[];
  bool noKanji = false;
  bool unusual = false;
}

class _Sense {
  final partsOfSpeech = <String>[];
  final others = <String>[];

  /// The ways of writing or reading the word it is only for, or empty.
  final onlyFor = <String>[];
  final glosses = <String>[];
  final examples = <JmdictExample>[];
}

class _Example {
  int? tatoeba;
  String word = '';
  String japanese = '';
  String? english;

  /// The example, or null when a lesson couldn't use it: with no number to
  /// credit it by, no translation, or a sentence without its word.
  JmdictExample? build() {
    final number = tatoeba;
    final translation = english;
    if (number == null || translation == null || word.isEmpty) return null;
    if (!japanese.contains(word)) return null;
    return JmdictExample(
      tatoeba: number,
      word: word,
      japanese: japanese,
      english: translation,
    );
  }
}

class _Entry {
  int id = 0;
  final kanji = <_Form>[];
  final kana = <_Form>[];
  final senses = <_Sense>[];

  /// The entry in its first usual way of writing and reading, with the
  /// senses it has written so, or null when it has none.
  JmdictEntry? build() {
    final word = kanji.where((form) => !form.unusual).firstOrNull;
    final readings = kana.where(
      (form) =>
          word == null ||
          !form.noKanji &&
              (form.onlyFor.isEmpty || form.onlyFor.contains(word.text)),
    );
    final reading =
        readings.where((form) => !form.unusual).firstOrNull ??
        readings.firstOrNull;
    if (reading == null) return null;
    // The marks of the forms chosen: a rare spelling's say nothing of them.
    final rank = JmdictRank.of({...?word?.marks, ...reading.marks});
    final common = rank < JmdictRank.uncommon;
    final forms = {?word?.text, reading.text};
    final kept = [
      for (final sense in senses)
        if (sense.glosses.isNotEmpty &&
            (sense.onlyFor.isEmpty || sense.onlyFor.any(forms.contains)))
          JmdictSense(
            tags: {
              if (common) JmdictTag.common.code,
              if (sense.partsOfSpeech.any(JmdictTag.isVerb))
                JmdictTag.anyVerb.code,
              if (sense.partsOfSpeech.any(JmdictTag.isAdjective))
                JmdictTag.anyAdjective.code,
              ...sense.partsOfSpeech,
              ...sense.others,
            }.toList(),
            glosses: sense.glosses,
            examples: sense.examples,
          ),
    ];
    if (kept.isEmpty) return null;
    return JmdictEntry(
      id: id,
      kanji: word?.text ?? '',
      kana: reading.text,
      rank: rank,
      senses: kept,
    );
  }
}
