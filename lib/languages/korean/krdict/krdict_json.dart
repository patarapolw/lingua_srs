/// Reads the Korean Basic Dictionary's own export: the JSON files of
/// *사전 전체 내려받기* on krdict.korean.go.kr, a Lexical Markup Framework
/// layout where most values are `{"att": name, "val": value}` pairs, and a
/// list of one is often the item alone. Plain Dart, for
/// `tool/krdict/build.dart`.
library;

import 'krdict_data.dart';
import 'krdict_names.dart';

abstract final class KrdictJson {
  /// The most example sentences kept for a sense: lessons give a word a few,
  /// and the file stays small enough to download.
  static const maxExamples = 3;

  static final _han = RegExp(r'[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]');
  static final _latin = RegExp('[A-Za-z]');

  /// Reads [files], the export's files decoded from JSON, in order. Its
  /// idioms and proverbs follow the word they are listed under, with its
  /// number.
  static (KrdictHeader, List<KrdictEntry>) read(Iterable<Object?> files) {
    var date = '';
    final entries = <KrdictEntry>[];
    final tags = <String, KrdictTag>{};
    final seen = <int>{};
    for (final file in files) {
      final resource = _map(_map(file)['LexicalResource']);
      if (date.isEmpty) {
        final made = _feats(
          _map(resource['GlobalInformation']),
        )['creationDate'];
        // `2026/12/19 12:37:01`
        date = (made?.firstOrNull ?? '').split(' ').first.replaceAll('/', '-');
      }
      for (final entry in _list(_map(resource['Lexicon'])['LexicalEntry'])) {
        final read = _entry(_map(entry), seen, tags);
        if (read != null) entries.add(read);
      }
    }
    if (date.isEmpty) throw const FormatException('No krdict export date.');
    return (
      KrdictHeader(date: date, entries: entries.length, tags: [...tags.values]),
      entries,
    );
  }

  static KrdictEntry? _entry(
    Map<String, Object?> json,
    Set<int> seen,
    Map<String, KrdictTag> tags,
  ) {
    final id = int.tryParse('${json['val']}');
    final word = [
      for (final lemma in _list(json['Lemma']))
        ...?_feats(_map(lemma))['writtenForm'],
    ].firstOrNull?.trim();
    if (id == null || word == null || word.isEmpty) return null;
    final feats = _feats(json);
    String? first(String name) => feats[name]?.firstOrNull?.trim();

    // Kept in the header's tags only if the entry is.
    final own = <String, KrdictTag>{};
    void tag(KrdictTagKind kind, String name, String? english) {
      final code = '${kind.name}:$name';
      own[code] ??= KrdictTag(
        code: code,
        kind: kind,
        label: english == null ? name : '$english ($name)',
      );
    }

    final level = first('vocabularyLevel');
    if (level != null) {
      tag(KrdictTagKind.level, level, KrdictNames.levels[level]);
    }
    final pos = first('partOfSpeech');
    if (pos != null && pos != '품사 없음') {
      tag(KrdictTagKind.partOfSpeech, pos, KrdictNames.partsOfSpeech[pos]);
    }
    for (final meaning in feats['semanticCategory'] ?? const <String>[]) {
      final group = meaning.split(' > ').first.trim();
      tag(KrdictTagKind.meaning, group, KrdictNames.meaningGroups[group]);
      if (group != meaning.trim()) {
        tag(
          KrdictTagKind.meaning,
          meaning.trim(),
          KrdictNames.meanings[meaning.trim()],
        );
      }
    }
    // Spelled so in krdict's export.
    for (final topic in [
      ...?feats['subjectCategiory'],
      ...?feats['subjectCategory'],
    ]) {
      tag(KrdictTagKind.topic, topic.trim(), KrdictNames.topics[topic.trim()]);
    }
    final origin = first('origin') ?? '';
    final hanja = _han.hasMatch(origin) && !_latin.hasMatch(origin);
    if (hanja) {
      own[KrdictTag.sinoKorean] = const KrdictTag(
        code: KrdictTag.sinoKorean,
        kind: KrdictTagKind.origin,
        label: 'Sino-Korean, with Hanja (한자어)',
      );
    } else if (_latin.hasMatch(origin)) {
      own[KrdictTag.loanword] = const KrdictTag(
        code: KrdictTag.loanword,
        kind: KrdictTagKind.origin,
        label: 'loanword (외래어)',
      );
    }
    final unit = first('lexicalUnit');
    if (unit != null) tag(KrdictTagKind.unit, unit, KrdictNames.units[unit]);

    final forms = <String>[];
    for (final form in _list(json['WordForm'])) {
      final formJson = _map(form);
      final formFeats = _feats(formJson);
      if (formFeats['type']?.firstOrNull == '활용') {
        forms.addAll(formFeats['writtenForm'] ?? const []);
      }
      // Shortened forms (준말) of a conjugation: 쳐 for 치어.
      for (final short in _list(formJson['FormRepresentation'])) {
        forms.addAll(_feats(_map(short))['writtenForm'] ?? const []);
      }
    }

    final senses = [
      for (final sense in [
        for (final s in _list(json['Sense'])) _map(s),
      ]..sort((a, b) => _number(a).compareTo(_number(b))))
        _sense(sense),
    ];
    // A form that points to its word (`(쳐다보니, …)→ 쳐다보다`), to look up
    // a conjugation, isn't a word to learn, unless it has a meaning too
    // (`컨셉`, which points to `콘셉트`).
    if (senses.every(
      (sense) => sense.korean.contains('→') && sense.glosses.isEmpty,
    )) {
      return null;
    }
    for (final MapEntry(key: code, value: made) in own.entries) {
      tags[code] ??= made;
    }
    return KrdictEntry(
      id: id,
      phrase: !seen.add(id),
      word: word,
      hanja: hanja ? origin : '',
      rank: KrdictRank.of(level),
      tags: [...own.keys],
      forms: [
        for (final form in {...forms.map((form) => form.trim())})
          if (form.isNotEmpty && form != word) form,
      ],
      senses: senses,
    );
  }

  static int _number(Map<String, Object?> sense) =>
      int.tryParse('${sense['val']}') ?? 0;

  static KrdictSense _sense(Map<String, Object?> json) {
    final feats = _feats(json);
    var english = '';
    final glosses = <String>[];
    for (final equivalent in _list(json['Equivalent'])) {
      final eq = _feats(_map(equivalent));
      if (eq['language']?.firstOrNull != '영어') continue;
      for (final lemma in eq['lemma'] ?? const <String>[]) {
        glosses.addAll(
          lemma
              .split(';')
              .map((gloss) => gloss.trim())
              .where((g) => g.isNotEmpty),
        );
      }
      english = eq['definition']?.firstOrNull?.trim() ?? '';
    }
    // Sentences first, then lines of dialogue, then phrases: a cloze card
    // shows a sentence best.
    const order = ['문장', '대화', '구'];
    final byType = <String, List<String>>{};
    for (final example in _list(json['SenseExample'])) {
      final ex = _feats(_map(example));
      final type = ex['type']?.firstOrNull ?? '';
      for (final text in ex['example'] ?? const <String>[]) {
        if (text.trim().isNotEmpty) (byType[type] ??= []).add(text.trim());
      }
    }
    return KrdictSense(
      korean: feats['definition']?.firstOrNull?.trim() ?? '',
      english: english,
      glosses: [
        ...{...glosses},
      ],
      examples: [for (final type in order) ...?byType[type]]
          .take(maxExamples)
          .toList(),
    );
  }

  /// The `{"att", "val"}` pairs of [json]'s `feat`, by name, each with every
  /// value it has.
  static Map<String, List<String>> _feats(Map<String, Object?> json) {
    final feats = <String, List<String>>{};
    for (final feat in _list(json['feat'])) {
      final pair = _map(feat);
      if (pair case {'att': final String name, 'val': final String value}) {
        (feats[name] ??= []).add(_text(value));
      }
    }
    return feats;
  }

  /// [value] without the HTML entities and links to other entries that
  /// krdict's text has: `&quot;` for `"`, `<word_no>601450</word_no>콘텐츠_`
  /// for `콘텐츠`.
  static String _text(String value) => value
      .replaceAllMapped(_link, (link) => link[1]!)
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  static final _link = RegExp(r'<word_no>\d*</word_no>([^_<]*)_?');

  static Map<String, Object?> _map(Object? json) =>
      json is Map ? json.cast<String, Object?>() : const {};

  /// A list, or the item alone as a list of one.
  static List<Object?> _list(Object? json) => switch (json) {
    null => const [],
    final List<Object?> list => list,
    final item => [item],
  };
}
