/// Finds the words of JMdict that have the tags picked, fast enough to
/// count them at every tap.
library;

import 'dart:typed_data';

import 'jmdict_data.dart';

/// The tags of every sense of JMdict, without the words: small enough to
/// keep while the tag page is open.
class JmdictIndex {
  final JmdictHeader header;

  /// How many words have each tag, by its place in [JmdictHeader.tags].
  final List<int> counts;

  /// Each entry's rank ([JmdictRank]).
  final Uint8List _ranks;

  /// The entry each sense is of, in order.
  final Uint32List _senseEntries;

  /// Where each sense's tags start in [_tags], and where the last ends.
  final Uint32List _tagStarts;
  final Uint16List _tags;

  JmdictIndex._(
    this.header,
    this.counts,
    this._ranks,
    this._senseEntries,
    this._tagStarts,
    this._tags,
  );

  /// The words with a sense that has a tag picked of each kind picked: (food
  /// or medicine) and noun. All of one sense, so that the meaning a lesson
  /// gives is the one the tags are about. By their place in the file, the
  /// most common first; none when nothing is picked.
  List<int> matching(Set<String> codes) {
    final kindOf = Uint8List(header.tags.length);
    var wanted = 0;
    for (final (index, tag) in header.tags.indexed) {
      if (!codes.contains(tag.code)) continue;
      wanted |= kindOf[index] = 1 << tag.kind.index;
    }
    if (wanted == 0) return const [];
    final found = <(int, int)>[];
    var lastFound = -1;
    var lastEntry = -1;
    for (var sense = 0; sense < _senseEntries.length; sense++) {
      final entry = _senseEntries[sense];
      final laterSense = entry == lastEntry;
      lastEntry = entry;
      if (entry == lastFound) continue;
      var has = 0;
      for (var at = _tagStarts[sense]; at < _tagStarts[sense + 1]; at++) {
        has |= kindOf[_tags[at]];
      }
      if (has != wanted) continue;
      lastFound = entry;
      found.add((
        JmdictRank.order(_ranks[entry], laterSense: laterSense),
        entry,
      ));
    }
    // By place in the file among equals: `sort` alone doesn't keep it.
    found.sort((a, b) {
      final byOrder = a.$1.compareTo(b.$1);
      return byOrder != 0 ? byOrder : a.$2.compareTo(b.$2);
    });
    return [for (final (_, entry) in found) entry];
  }

  /// How many words each tag would find, by its place in
  /// [JmdictHeader.tags], with the tags of [codes] of other kinds than its
  /// own: what [matching] would find with it ticked and the rest of its kind
  /// unticked. With nothing of another kind picked, [counts].
  List<int> countsWith(Set<String> codes) {
    final tags = header.tags;
    final kindOf = Uint8List(tags.length);
    final kindBit = Uint8List(tags.length);
    var wanted = 0;
    for (final (index, tag) in tags.indexed) {
      kindBit[index] = 1 << tag.kind.index;
      if (codes.contains(tag.code)) wanted |= kindOf[index] = kindBit[index];
    }
    if (wanted == 0) return counts;
    final result = List.filled(tags.length, 0);
    final lastCounted = List.filled(tags.length, -1);
    for (var sense = 0; sense < _senseEntries.length; sense++) {
      final start = _tagStarts[sense];
      final end = _tagStarts[sense + 1];
      var has = 0;
      for (var at = start; at < end; at++) {
        has |= kindOf[_tags[at]];
      }
      final missing = wanted & ~has;
      // Two kinds or more missing: no tag of this sense makes up for both.
      if (missing & (missing - 1) != 0) continue;
      final entry = _senseEntries[sense];
      for (var at = start; at < end; at++) {
        final tag = _tags[at];
        final bit = kindBit[tag];
        if (missing != 0 && missing != bit) continue;
        if (lastCounted[tag] == entry) continue;
        lastCounted[tag] = entry;
        result[tag]++;
      }
    }
    return result;
  }

  /// The first sense of [entry] that [matching] finds [codes] in.
  static JmdictSense? senseOf(
    JmdictEntry entry,
    Set<String> codes,
    List<JmdictTag> tags,
  ) {
    final byKind = <JmdictTagKind, Set<String>>{};
    for (final tag in tags) {
      if (codes.contains(tag.code)) {
        (byKind[tag.kind] ??= {}).add(tag.code);
      }
    }
    return entry.senses
        .where(
          (sense) =>
              byKind.values.every((picked) => sense.tags.any(picked.contains)),
        )
        .firstOrNull;
  }
}

/// Builds a [JmdictIndex] from the file's lines, the header first.
class JmdictIndexBuilder {
  JmdictHeader? _header;
  late List<int> _counts;
  late List<int> _lastCounted;
  final _ranks = BytesBuilder(copy: false);
  final _senseEntries = <int>[];
  final _tagStarts = <int>[0];
  final _tags = <int>[];
  var _entry = 0;

  void add(String line) {
    if (_header == null) {
      final header = _header = JmdictFormat.header(line);
      _counts = List.filled(header.tags.length, 0);
      _lastCounted = List.filled(header.tags.length, -1);
      return;
    }
    for (final row in JmdictFormat.rows(line)) {
      _ranks.addByte(JmdictFormat.rank(row));
      for (final tags in JmdictFormat.senseTags(row)) {
        _senseEntries.add(_entry);
        for (final tag in tags) {
          _tags.add(tag);
          if (_lastCounted[tag] == _entry) continue;
          _lastCounted[tag] = _entry;
          _counts[tag]++;
        }
        _tagStarts.add(_tags.length);
      }
      _entry++;
    }
  }

  /// Throws a [FormatException] when lines are missing, as from a download
  /// that was cut short.
  JmdictIndex build() {
    final header = _header;
    if (header == null || _entry != header.entries) {
      throw const FormatException('The JMdict file is incomplete.');
    }
    return JmdictIndex._(
      header,
      _counts,
      _ranks.toBytes(),
      Uint32List.fromList(_senseEntries),
      Uint32List.fromList(_tagStarts),
      Uint16List.fromList(_tags),
    );
  }
}
