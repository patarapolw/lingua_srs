/// The JMdict page: downloads the dictionary, and makes lessons of the
/// words that have the tags picked.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../providers/app_provider.dart';
import '../../language_support.dart';
import 'jmdict_data.dart';
import 'jmdict_index.dart';
import 'jmdict_lessons.dart';
import 'jmdict_store.dart';

/// Opened from *Import from* in the import screen, which previews the
/// lessons it returns. What is picked is kept for this visit only; the
/// dictionary stays on the device ([JmdictStore]).
class JmdictView extends StatefulWidget {
  const JmdictView({super.key});

  /// Shows the page, and returns the lessons made, or null.
  static Future<List<GeneratedLesson>?> open(BuildContext context) =>
      Navigator.of(context).push<List<GeneratedLesson>>(
        MaterialPageRoute(builder: (_) => const JmdictView()),
      );

  /// The tags of a kind shown before *Show all*.
  static const shownTags = 8;

  /// How many lessons to make at most. The most, the default, is all that
  /// a folder can hold; the import preview then asks which to add.
  static const lessonCounts = [1, 5, 10, 20, JmdictLessons.maxLessons];

  /// Up to as many as a lesson of a Pleco import has, the default.
  static const lessonSizes = [20, 50, JmdictLessons.maxWords];

  @override
  State<JmdictView> createState() => _JmdictViewState();
}

class _JmdictViewState extends State<JmdictView> {
  final _store = JmdictStore.instance;
  final _search = TextEditingController();

  JmdictIndex? _index;
  JmdictRelease? _release;
  String? _error;
  String? _notice;

  /// Reading the kept file, or making lessons.
  bool _busy = true;

  /// The bytes downloaded so far, or null when nothing is being downloaded.
  int? _downloaded;
  bool _cancelled = false;

  final _picked = <String>{};
  final _expanded = <JmdictTagKind>{};
  List<int> _matching = const [];
  int _lessons = JmdictLessons.maxLessons;
  int _perLesson = JmdictLessons.maxWords;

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
      _update(() => _index = index);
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
  Future<JmdictRelease?> _findRelease() async {
    try {
      final release = await _store.latest();
      _update(() => _release = release);
      return release;
    } catch (error) {
      _update(() => _error = _describe(error));
      return null;
    }
  }

  static String _describe(Object error) => error is FormatException
      ? error.message
      : 'Couldn\'t download JMdict. Check your connection and try again. '
            '($error)';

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
      if (had != null && had.header.date == release.date) {
        _update(() => _notice = 'JMdict is up to date.');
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
        // A tag the new version doesn't have can't stay picked.
        final codes = {for (final tag in index.header.tags) tag.code};
        _picked.retainAll(codes);
        _matching = index.matching(_picked);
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
      });
    } catch (error) {
      _update(() => _error = 'Couldn\'t remove JMdict: $error');
      return;
    }
    if (_release == null && mounted) await _findRelease();
  }

  void _toggle(JmdictTag tag) => setState(() {
    if (!_picked.remove(tag.code)) _picked.add(tag.code);
    _notice = null;
    _matching = _index!.matching(_picked);
  });

  List<JmdictTag> get _pickedTags => [
    for (final tag in _index!.header.tags)
      if (_picked.contains(tag.code)) tag,
  ];

  Future<void> _create() async {
    final provider = context.read<AppProvider>();
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      final tags = _index!.header.tags;
      final saved = provider.vocabGroupsIn('ja');
      final path = JmdictLessons.folderPath(_pickedTags);
      final numbers = JmdictLessons.freeNumbers(
        path,
        provider.lessonsIn('ja'),
      ).take(_lessons).toList();
      final limit = numbers.length * _perLesson;
      // Enough that the words already saved can all be passed over: read a
      // few times as many when they share more entries than that.
      var words = <(JmdictEntry, JmdictSense)>[];
      for (var read = limit + saved.length; ; read *= 2) {
        words = await JmdictLessons.newWordsInBackground(
          await _store.entries(_matching.take(read).toList()),
          codes: {..._picked},
          tags: tags,
          saved: saved,
          limit: limit,
        );
        if (words.length == limit || read >= _matching.length) break;
      }
      if (!mounted) return;
      if (words.isEmpty) {
        setState(
          () => _notice = 'Your lessons already have all of these words.',
        );
        return;
      }
      Navigator.of(context).pop(
        JmdictLessons.write(
          words,
          path: path,
          numbers: numbers,
          perLesson: _perLesson,
          tags: tags,
        ),
      );
    } catch (error) {
      _update(() => _error = 'Couldn\'t make the lessons: $error');
    } finally {
      _update(() => _busy = false);
    }
  }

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
      appBar: AppBar(title: const Text('JMdict')),
      bottomNavigationBar: index == null ? null : _bottomBar(context),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _dictionary(context),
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
  Widget _dictionary(BuildContext context) {
    final theme = Theme.of(context);
    final index = _index;
    final release = _release;
    final downloaded = _downloaded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (index == null)
          Text(
            _busy
                ? 'Opening JMdict…'
                : 'A free Japanese–English dictionary. Download it once to '
                      'make lessons from its tags, such as food, polite or '
                      'common words. It stays on this device and works '
                      'offline.',
            style: theme.textTheme.bodyLarge,
          )
        else
          Text(
            '${_plural(index.header.entries, 'word')}, version '
            '${index.header.date}. On this device.',
            key: const ValueKey('jmdict-version'),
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
            key: const ValueKey('jmdict-download'),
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
              key: const ValueKey('jmdict-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        // The licence asks for this wherever the dictionary is used.
        Text.rich(
          TextSpan(
            text: 'JMdict is the property of the ',
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: InkWell(
                  onTap: () => launchUrl(
                    Uri.parse(JmdictStore.licenceUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(
                    'Electronic Dictionary Research and Development Group',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
              const TextSpan(text: ', used under its licence (CC BY-SA 4.0).'),
            ],
          ),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  List<Widget> _tagPicker(BuildContext context, JmdictIndex index) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final byKind = <JmdictTagKind, List<(JmdictTag, int)>>{};
    for (final (place, tag) in index.header.tags.indexed) {
      final count = index.counts[place];
      if (count == 0) continue;
      if (query.isNotEmpty &&
          !tag.label.toLowerCase().contains(query) &&
          tag.code != query) {
        continue;
      }
      (byKind[tag.kind] ??= []).add((tag, count));
    }
    return [
      TextField(
        key: const ValueKey('jmdict-search'),
        controller: _search,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          isDense: true,
          prefixIcon: const Icon(Icons.search),
          hintText: 'Search tags, e.g. food',
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(_search.clear),
                ),
        ),
        onChanged: (_) => setState(() {}),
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
      for (final kind in JmdictTagKind.values)
        if (byKind[kind] case final tags?)
          ..._kindSection(theme, kind, tags, searching: query.isNotEmpty),
    ];
  }

  List<Widget> _kindSection(
    ThemeData theme,
    JmdictTagKind kind,
    List<(JmdictTag, int)> tags, {
    required bool searching,
  }) {
    tags.sort((a, b) => b.$2.compareTo(a.$2));
    final all = searching || _expanded.contains(kind);
    final hidden = tags.length - JmdictView.shownTags;
    return [
      const SizedBox(height: 16),
      Text(kind.label, style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (place, (tag, count)) in tags.indexed)
            // One picked stays in sight when the rest are folded away.
            if (all ||
                place < JmdictView.shownTags ||
                _picked.contains(tag.code))
              FilterChip(
                key: ValueKey('jmdict-tag-${tag.code}'),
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
              key: ValueKey('jmdict-more-${kind.name}'),
              onPressed: () => setState(
                () => all ? _expanded.remove(kind) : _expanded.add(kind),
              ),
              child: Text(all ? 'Show fewer' : 'Show all ${tags.length}'),
            ),
        ],
      ),
    ];
  }

  /// How many words the tags have, how many lessons to make of them, and
  /// the button that makes them.
  Widget _bottomBar(BuildContext context) {
    final theme = Theme.of(context);
    final found = _matching.length;
    final room = found == 0
        ? 0
        : JmdictLessons.freeNumbers(
            JmdictLessons.folderPath(_pickedTags),
            context.watch<AppProvider>().lessonsIn('ja'),
          ).length;
    final needed = (found / _perLesson).ceil();
    final made = min(min(_lessons, room), needed);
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
                            ? 'No word has all of these tags.'
                            : room == 0
                            ? 'These tags already have '
                                  '${JmdictLessons.maxLessons} lessons, the '
                                  'most they can.'
                            // More than a folder holds: no lesson count,
                            // as it would not be of all the words.
                            : needed > JmdictLessons.maxLessons
                            ? _plural(found, 'word')
                            : '${_plural(found, 'word')}: makes '
                                  '${made * _perLesson < found ? 'the first ' : ''}'
                                  '${_plural(made, 'lesson')}'),
                    key: const ValueKey('jmdict-found'),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _number(
                          'Lessons',
                          _lessons,
                          JmdictView.lessonCounts,
                          (value) => _lessons = value,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _number(
                          'Words each',
                          _perLesson,
                          JmdictView.lessonSizes,
                          (value) => _perLesson = value,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('jmdict-create'),
                        onPressed: room == 0 || _working ? null : _create,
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
    key: ValueKey('jmdict-$label'),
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
