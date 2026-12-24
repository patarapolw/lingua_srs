/// Finds the entries of a dictionary that have the tags picked, fast enough
/// to count them at every tap, whatever the dictionary (JMdict, krdict).
library;

import 'dart:typed_data';

/// Where an entry of [rank] goes among those found, lower first, when the
/// sense found is its first or a later one. A static or top-level function,
/// as the index is built in another isolate.
typedef TagOrder = int Function(int rank, {required bool laterSense});

/// The tags of every sense of a dictionary, without its words: small enough
/// to keep while the tag page is open. Tags are known by their place in the
/// dictionary's list of tags, and each is of a kind, by number: tags of one
/// kind add entries, tags of another narrow them down.
class TagIndex {
  /// The most kinds of tag a dictionary can have.
  static const maxKinds = 8;

  /// How many entries have each tag, by its place.
  final List<int> counts;

  /// The kind of each tag, by its place.
  final Uint8List _kinds;

  /// Each entry's rank, for [_order].
  final Uint8List _ranks;
  final TagOrder _order;

  /// The entry each sense is of, in order.
  final Uint32List _senseEntries;

  /// Where each sense's tags start in [_tags], and where the last ends.
  final Uint32List _tagStarts;
  final Uint16List _tags;

  TagIndex._(
    this.counts,
    this._kinds,
    this._ranks,
    this._order,
    this._senseEntries,
    this._tagStarts,
    this._tags,
  );

  /// How many entries the dictionary has.
  int get entries => _ranks.length;

  /// The entries with a sense that has a tag of [picked] of each kind
  /// picked: (food or medicine) and noun. All of one sense, so that the
  /// meaning a lesson gives is the one the tags are about. By their order
  /// ([TagOrder]), then their place in the file; none when nothing is
  /// picked.
  List<int> matching(Set<int> picked) {
    final kindOf = Uint8List(_kinds.length);
    var wanted = 0;
    for (final place in picked) {
      wanted |= kindOf[place] = 1 << _kinds[place];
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
      found.add((_order(_ranks[entry], laterSense: laterSense), entry));
    }
    // By place in the file among equals: `sort` alone doesn't keep it.
    found.sort((a, b) {
      final byOrder = a.$1.compareTo(b.$1);
      return byOrder != 0 ? byOrder : a.$2.compareTo(b.$2);
    });
    return [for (final (_, entry) in found) entry];
  }

  /// How many entries each tag would find, by its place, with the tags of
  /// [picked] of other kinds than its own: what [matching] would find with
  /// it ticked and the rest of its kind unticked. With nothing of another
  /// kind picked, [counts].
  List<int> countsWith(Set<int> picked) {
    final kindOf = Uint8List(_kinds.length);
    final kindBit = Uint8List(_kinds.length);
    var wanted = 0;
    for (var place = 0; place < _kinds.length; place++) {
      kindBit[place] = 1 << _kinds[place];
      if (picked.contains(place)) wanted |= kindOf[place] = kindBit[place];
    }
    if (wanted == 0) return counts;
    final result = List.filled(_kinds.length, 0);
    final lastCounted = List.filled(_kinds.length, -1);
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
}

/// Builds a [TagIndex] an entry at a time, in the order of the file.
class TagIndexBuilder {
  final Uint8List _kinds;
  final List<int> _counts;
  final List<int> _lastCounted;
  final _ranks = BytesBuilder(copy: false);
  final _senseEntries = <int>[];
  final _tagStarts = <int>[0];
  final _tags = <int>[];
  var _entry = 0;

  /// [kinds] gives the kind of each tag, by its place: under
  /// [TagIndex.maxKinds].
  TagIndexBuilder(List<int> kinds)
    : assert(kinds.every((kind) => kind < TagIndex.maxKinds)),
      _kinds = Uint8List.fromList(kinds),
      _counts = List.filled(kinds.length, 0),
      _lastCounted = List.filled(kinds.length, -1);

  /// How many entries were added.
  int get entries => _entry;

  /// Adds the next entry: its [rank] (0 to 255), and the places of the tags
  /// of each of its senses.
  void add(int rank, Iterable<List<int>> senses) {
    _ranks.addByte(rank);
    for (final tags in senses) {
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

  TagIndex build(TagOrder order) => TagIndex._(
    _counts,
    _kinds,
    _ranks.toBytes(),
    order,
    Uint32List.fromList(_senseEntries),
    Uint32List.fromList(_tagStarts),
    Uint16List.fromList(_tags),
  );
}
