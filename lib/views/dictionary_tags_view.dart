/// A dictionary's tag page (JMdict, krdict): downloads the dictionary, and
/// makes lessons of the words that have the tags picked.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../languages/language_support.dart';
import '../providers/app_provider.dart';
import '../services/dictionary/dictionary_file.dart';
import '../services/dictionary/dictionary_store.dart';
import '../services/dictionary/tag_dictionary.dart';
import '../services/lesson/dictionary_lessons.dart';

/// Opened from *Import from* in the import screen, which previews the
/// lessons it returns. What is picked is kept for this visit only; the
/// dictionary stays on the device ([TagDictionary.store]).
class DictionaryTagsView<I extends DictionaryIndex, W> extends StatefulWidget {
  final TagDictionary<I, W> dictionary;

  const DictionaryTagsView({super.key, required this.dictionary});

  /// Shows the page of [dictionary], and returns the lessons made, or null.
  static Future<List<GeneratedLesson>?> open<I extends DictionaryIndex, W>(
    BuildContext context,
    TagDictionary<I, W> dictionary,
  ) => Navigator.of(context).push<List<GeneratedLesson>>(
    MaterialPageRoute(
      builder: (_) => DictionaryTagsView<I, W>(dictionary: dictionary),
    ),
  );

  /// The tags of a kind shown before *Show all*.
  static const shownTags = 8;

  /// Up to as many as a lesson of a Pleco import has, the default.
  static const lessonSizes = [20, 50, DictionaryLessons.partSize];

  @override
  State<DictionaryTagsView<I, W>> createState() =>
      _DictionaryTagsViewState<I, W>();
}

class _DictionaryTagsViewState<I extends DictionaryIndex, W>
    extends State<DictionaryTagsView<I, W>> {
  TagDictionary<I, W> get _dictionary => widget.dictionary;
  late final _store = _dictionary.store;
  final _search = TextEditingController();

  I? _index;
  DictionaryRelease? _release;
  String? _error;
  String? _notice;

  /// Reading the kept file, or making lessons.
  bool _busy = true;

  /// The bytes downloaded so far, or null when nothing is being downloaded.
  int? _downloaded;
  bool _cancelled = false;

  /// The codes of the tags picked: the dictionary's start tag to begin
  /// with ([_pickStart]).
  final _picked = <String>{};

  /// The kinds of tag shown in full, by [DictionaryTag.kindIndex].
  final _expanded = <int>{};

  /// The codes of the tags ticked or unticked during the search typed, which
  /// stay in sight until it is cleared, so that one can be ticked again.
  final _touched = <String>{};
  List<int> _matching = const [];

  /// How many words each tag would find with the tags picked of other
  /// kinds ([DictionaryIndex.countsWith]).
  List<int> _counts = const [];

  /// How many words the tags have without the start tag, when none of them
  /// has it; else 0.
  int _withoutStart = 0;
  int _perLesson = DictionaryLessons.partSize;

  bool get _working => _busy || _downloaded != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cancelled = true;
    _search.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  Future<void> _load() async {
    try {
      final index = await _store.load();
      _update(() {
        _index = index;
        if (index != null) _pickStart(index);
      });
    } catch (_) {
      // Damaged, or of a format an older version kept: download it again.
      _update(
        () => _error =
            'The dictionary on this device can\'t be read. Download it again.',
      );
    }
    _update(() => _busy = false);
    if (_index == null && mounted) await _findRelease();
  }

  /// Asks what can be downloaded, to say its size. Null when it can't tell.
  Future<DictionaryRelease?> _findRelease() async {
    try {
      final release = await _store.latest();
      _update(() => _release = release);
      return release;
    } catch (error) {
      _update(() => _error = _describe(error));
      return null;
    }
  }

  String _describe(Object error) => error is FormatException
      ? error.message
      : 'Couldn\'t download ${_dictionary.name}. Check your connection and '
            'try again. ($error)';

  Future<void> _download() async {
    if (_working) return;
    setState(() {
      _error = _notice = null;
      _downloaded = 0;
      _cancelled = false;
    });
    try {
      final had = _index;
      final release = await _findRelease();
      if (release == null || _cancelled) return;
      if (had != null && had.date == release.date) {
        _update(() => _notice = '${_dictionary.name} is up to date.');
        return;
      }
      final index = await _store.download(
        release,
        onProgress: (bytes) => _update(() => _downloaded = bytes),
        cancelled: () => _cancelled,
      );
      if (index == null) return;
      _update(() {
        _index = index;
        if (had == null) {
          _pickStart(index);
          return;
        }
        // A tag the new version doesn't have can't stay picked.
        _picked.retainAll({for (final tag in index.tags) tag.code});
        _match(index);
      });
    } catch (error) {
      _update(() => _error = _describe(error));
    } finally {
      _update(() => _downloaded = null);
    }
  }

  Future<void> _remove() async {
    setState(() => _error = _notice = null);
    try {
      await _store.remove();
      _update(() {
        _index = null;
        _picked.clear();
        _matching = const [];
        _counts = const [];
      });
    } catch (error) {
      _update(() => _error = 'Couldn\'t remove ${_dictionary.name}: $error');
      return;
    }
    if (_release == null && mounted) await _findRelease();
  }

  void _match(I index) {
    final start = _dictionary.startTag;
    _matching = index.matching(_picked);
    _counts = index.countsWith(_picked);
    _withoutStart = _matching.isEmpty && _picked.contains(start)
        ? index.matching({..._picked}..remove(start)).length
        : 0;
  }

  /// Starts with the dictionary's start tag ticked
  /// ([TagDictionary.startTag]).
  void _pickStart(I index) {
    final start = _dictionary.startTag;
    final place = index.tags.indexWhere((tag) => tag.code == start);
    _picked.clear();
    if (start != null && place >= 0 && index.counts[place] > 0) {
      _picked.add(start);
    }
    _match(index);
  }

  void _toggle(DictionaryTag tag) => setState(() {
    if (_search.text.trim().isNotEmpty) _touched.add(tag.code);
    if (!_picked.remove(tag.code)) _picked.add(tag.code);
    _notice = null;
    _match(_index!);
  });

  List<DictionaryTag> get _pickedTags => [
    for (final tag in _index!.tags)
      if (_picked.contains(tag.code)) tag,
  ];

  List<String> get _path =>
      DictionaryLessons.folderPath(_dictionary.name, _pickedTags);

  Future<void> _create() async {
    final provider = context.read<AppProvider>();
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      final index = _index!;
      final language = _dictionary.language;
      final path = _path;
      // Only the lessons already in the folder can leave too little room.
      final numbers = DictionaryLessons.freeNumbers(
        path,
        provider.lessonsIn(language),
      );
      final words = await _dictionary.newWords(
        index,
        {..._picked},
        _matching,
        provider.vocabGroupsIn(language),
      );
      if (!mounted) return;
      if (words.isEmpty) {
        setState(
          () => _notice = 'Your lessons already have all of these words.',
        );
        return;
      }
      final needed = _lessonsFor(words.length);
      if (needed > numbers.length) {
        setState(
          () => _notice =
              'The new words need ${_plural(needed, 'lesson')}, and there is '
              'room for ${numbers.length} more.',
        );
        return;
      }
      Navigator.of(context).pop(
        _dictionary.write(
          index,
          words,
          path: path,
          numbers: numbers,
          perLesson: _perLesson,
        ),
      );
    } catch (error) {
      _update(() => _error = 'Couldn\'t make the lessons: $error');
    } finally {
      _update(() => _busy = false);
    }
  }

  int _lessonsFor(int words) => (words / _perLesson).ceil();

  String get _key => _dictionary.key;

  static String _count(int count) =>
      '$count'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

  static String _plural(int count, String noun) =>
      '${_count(count)} $noun${count == 1 ? '' : 's'}';

  static String _megabytes(int bytes) =>
      '${(bytes / 1000000).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final index = _index;
    return Scaffold(
      appBar: AppBar(title: Text(_dictionary.name)),
      bottomNavigationBar: index == null ? null : _bottomBar(context),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _downloadSection(context),
                if (index != null) ...[
                  const SizedBox(height: 16),
                  ..._tagPicker(context, index),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The dictionary itself: what it is, and downloading, updating and
  /// removing it.
  Widget _downloadSection(BuildContext context) {
    final theme = Theme.of(context);
    final index = _index;
    final release = _release;
    final downloaded = _downloaded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (index == null)
          Text(
            _busy ? 'Opening ${_dictionary.name}…' : _dictionary.about,
            style: theme.textTheme.bodyLarge,
          )
        else
          Text(
            '${_plural(index.entries, 'word')}, version '
            '${index.date}. On this device.',
            key: ValueKey('$_key-version'),
            style: theme.textTheme.bodyLarge,
          ),
        const SizedBox(height: 8),
        if (downloaded != null) ...[
          LinearProgressIndicator(
            value: release == null || downloaded == 0
                ? null
                : min(1, downloaded / release.bytes),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  release == null || downloaded == 0
                      ? 'Connecting…'
                      : downloaded < release.bytes
                      ? '${_megabytes(downloaded)} of '
                            '${_megabytes(release.bytes)}'
                      : 'Reading the dictionary…',
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _cancelled = true),
                child: Text(_cancelled ? 'Cancelling…' : 'Cancel'),
              ),
            ],
          ),
        ] else if (_busy)
          const LinearProgressIndicator()
        else if (index == null)
          FilledButton.icon(
            key: ValueKey('$_key-download'),
            onPressed: _download,
            icon: const Icon(Icons.download),
            label: Text(
              release == null
                  ? 'Download'
                  : 'Download (${_megabytes(release.bytes)})',
            ),
          )
        else
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.refresh),
                label: const Text('Update'),
              ),
              TextButton.icon(
                onPressed: _remove,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove'),
              ),
            ],
          ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error,
              key: ValueKey('$_key-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        // A licence asks for this wherever the dictionary is used.
        Text.rich(
          TextSpan(
            children: [
              for (final part in _dictionary.credits)
                if (part.url case final url?)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse(url),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Text(
                        part.text,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  )
                else
                  TextSpan(text: part.text),
            ],
          ),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  List<Widget> _tagPicker(BuildContext context, I index) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final byKind = <int, List<(DictionaryTag, int, int)>>{};
    for (final (place, tag) in index.tags.indexed) {
      // Kept in place by its total, while the count shown follows the
      // tags picked of other kinds.
      final total = index.counts[place];
      if (total == 0) continue;
      // A ticked tag stays in sight, so that it can be unticked mid-search,
      // and one unticked then, so that it can be ticked again.
      if (query.isNotEmpty &&
          !_picked.contains(tag.code) &&
          !_touched.contains(tag.code) &&
          !tag.label.toLowerCase().contains(query) &&
          tag.code != query) {
        continue;
      }
      final count = place < _counts.length ? _counts[place] : total;
      (byKind[tag.kindIndex] ??= []).add((tag, total, count));
    }
    return [
      TextField(
        key: ValueKey('$_key-search'),
        controller: _search,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          isDense: true,
          prefixIcon: const Icon(Icons.search),
          hintText: _dictionary.searchHint,
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(() {
                    _search.clear();
                    _touched.clear();
                  }),
                ),
        ),
        onChanged: (text) => setState(() {
          if (text.trim().isEmpty) _touched.clear();
        }),
      ),
      const SizedBox(height: 8),
      Text(
        'Tags of one kind add words; tags of another kind narrow them down.',
        style: theme.textTheme.bodySmall,
      ),
      if (byKind.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 16),
          child: Text('No tag matches.'),
        ),
      for (final (kind, _) in _dictionary.kindLabels.indexed)
        if (byKind[kind] case final tags?)
          ..._kindSection(theme, kind, tags, searching: query.isNotEmpty),
    ];
  }

  List<Widget> _kindSection(
    ThemeData theme,
    int kind,
    List<(DictionaryTag, int, int)> tags, {
    required bool searching,
  }) {
    tags.sort((a, b) => b.$2.compareTo(a.$2));
    final all = searching || _expanded.contains(kind);
    final hidden = tags.length - DictionaryTagsView.shownTags;
    return [
      const SizedBox(height: 16),
      Text(_dictionary.kindLabels[kind], style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (place, (tag, _, count)) in tags.indexed)
            // One picked stays in sight when the rest are folded away.
            if (all ||
                place < DictionaryTagsView.shownTags ||
                _picked.contains(tag.code))
              FilterChip(
                key: ValueKey('$_key-tag-${tag.code}'),
                // A long one wraps on a phone, so its count is never cut.
                label: Text(
                  '${tag.label} · ${_count(count)}',
                  softWrap: true,
                  maxLines: 10,
                ),
                selected: _picked.contains(tag.code),
                onSelected: _working ? null : (_) => _toggle(tag),
              ),
          if (!searching && hidden > 0)
            TextButton(
              key: ValueKey('$_key-more-$kind'),
              onPressed: () => setState(
                () => all ? _expanded.remove(kind) : _expanded.add(kind),
              ),
              child: Text(all ? 'Show fewer' : 'Show all ${tags.length}'),
            ),
        ],
      ),
    ];
  }

  /// How many words the tags have, and how many lessons if they all fit in
  /// a folder, with the button that makes them. Tags with more words make
  /// none: a part of them would pass for the whole.
  Widget _bottomBar(BuildContext context) {
    final theme = Theme.of(context);
    final found = _matching.length;
    final room = found == 0
        ? 0
        : DictionaryLessons.freeNumbers(
            _path,
            context.watch<AppProvider>().lessonsIn(_dictionary.language),
          ).length;
    final lessons = _lessonsFor(found);
    final fits = lessons <= DictionaryLessons.maxLessons;
    return Material(
      elevation: 3,
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _notice ??
                        (_picked.isEmpty
                            ? 'Pick tags to find words.'
                            : found == 0
                            ? _withoutStart > 0
                                  ? _dictionary.withoutStartTag(
                                      _withoutStart == 1
                                          ? 'one'
                                          : _count(_withoutStart),
                                    )
                                  : 'No word has all of these tags.'
                            : room == 0
                            ? 'These tags already have '
                                  '${DictionaryLessons.maxLessons} lessons, the '
                                  'most they can.'
                            : fits
                            ? '${_plural(found, 'word')}, '
                                  '${_plural(lessons, 'lesson')}'
                            : '${_plural(found, 'word')}. Add other kinds of '
                                  'tags to reduce them.'),
                    key: ValueKey('$_key-found'),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _number(
                          'Words per lesson',
                          _perLesson,
                          DictionaryTagsView.lessonSizes,
                          (value) => _perLesson = value,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: ValueKey('$_key-create'),
                        onPressed: room == 0 || !fits || _working
                            ? null
                            : _create,
                        child: const Text('Create'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _number(
    String label,
    int value,
    List<int> choices,
    void Function(int) onPicked,
  ) => DropdownButtonFormField<int>(
    key: ValueKey('$_key-$label'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      isDense: true,
    ),
    items: [
      for (final choice in choices)
        DropdownMenuItem(value: choice, child: Text('$choice')),
    ],
    onChanged: _working ? null : (picked) => setState(() => onPicked(picked!)),
  );
}
