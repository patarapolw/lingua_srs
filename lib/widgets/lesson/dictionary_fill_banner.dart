/// The import screen's banner about words a lesson lists without a meaning:
/// offers the dictionary that can fill them in, and names the words that
/// will be skipped.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../language_selector.dart';

class DictionaryFillBanner extends StatelessWidget {
  const DictionaryFillBanner({
    super.key,
    required this.dictionary,
    required this.language,
    required this.onDevice,
    required this.filled,
    required this.skipped,
    this.meaningLanguage = '',
    this.isKanji = false,
    this.ambiguous = const [],
    this.size,
    this.downloaded,
    this.error,
    this.onDownload,
    this.onCancel,
  });

  /// The dictionary's name, or null when the app has none for [language] with
  /// meanings in [meaningLanguage] (empty when the lesson names none).
  final String? dictionary;
  final String language;
  final String meaningLanguage;

  /// Whether [skipped] are kanji, which no dictionary fills in.
  final bool isKanji;

  /// Whether the dictionary is on this device.
  final bool onDevice;

  /// How many words the dictionary filled in.
  final int filled;

  /// The filled words with other meanings to name.
  final List<String> ambiguous;

  /// The words the import leaves out.
  final List<String> skipped;

  /// The size of the download, once known, and how much of it is here while
  /// it is downloaded.
  final int? size;
  final int? downloaded;
  final String? error;

  /// Null while it can't be started, or cancelled again.
  final VoidCallback? onDownload;
  final VoidCallback? onCancel;

  static String _megabytes(int bytes) =>
      '${(bytes / 1000000).toStringAsFixed(1)} MB';

  static String _words(int count) => count == 1 ? '1 word' : '$count words';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = dictionary;
    final offered = name != null && !onDevice;
    final warns = skipped.isNotEmpty;
    final color = warns ? scheme.onTertiaryContainer : scheme.onSurfaceVariant;
    final one = skipped.length == 1;
    final count = _words(skipped.length);
    final have = one ? 'has' : 'have';
    final them = one ? 'it' : 'them';
    final they = one ? 'it' : 'they';
    final text = [
      if (filled > 0)
        '${_words(filled)} ${filled == 1 ? 'was' : 'were'} filled in from '
            '$name.',
      if (ambiguous.isNotEmpty)
        'The likeliest meaning was taken for words with several: '
            '${ambiguous.join(', ')}. To choose another, paste the file into '
            'the editor.',
      if (warns)
        if (isKanji)
          '${skipped.length} kanji $have no meaning, and the app has no kanji '
              'dictionary to fill $them in. Unless you write a meaning, $they '
              'will be skipped:'
        else if (name == null)
          '$count $have no meaning, and the app has no dictionary of '
              '${LanguageSelector.nameOf(language)}'
              '${meaningLanguage.isEmpty ? '' : ' with meanings in ${LanguageSelector.nameOf(meaningLanguage)}'} '
              'to fill $them in. Unless you write a meaning, $they will be '
              'skipped:'
        else if (offered)
          '$count $have no meaning. $name can fill $them in. Without it, '
              '${one ? 'the word' : 'they'} will be skipped:'
        else
          '$count ${one ? 'is' : 'are'} not in $name. Unless you write a '
              'meaning, $they will be skipped:',
    ].join(' ');
    return Container(
      key: const ValueKey('dictionary-fill-banner'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warns
            ? scheme.tertiaryContainer
            : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(color: color)),
          if (warns) ...[
            const SizedBox(height: 4),
            // A long list scrolls, so that it doesn't push the words away.
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 96),
              child: SingleChildScrollView(
                child: Text(
                  skipped.join(', '),
                  key: const ValueKey('dictionary-fill-skipped'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          if (error case final message?) ...[
            const SizedBox(height: 8),
            Text(message, style: TextStyle(color: scheme.error)),
          ],
          if (downloaded case final bytes?) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: size == null || bytes == 0 ? null : min(1, bytes / size!),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    size == null || bytes == 0
                        ? 'Connecting…'
                        : bytes < size!
                        ? '${_megabytes(bytes)} of ${_megabytes(size!)}'
                        : 'Reading the dictionary…',
                    style: TextStyle(color: color),
                  ),
                ),
                TextButton(
                  onPressed: onCancel,
                  child: Text(onCancel == null ? 'Cancelling…' : 'Cancel'),
                ),
              ],
            ),
          ] else if (offered && warns) ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: const ValueKey('dictionary-fill-download'),
              onPressed: onDownload,
              icon: const Icon(Icons.download, size: 18),
              label: Text(
                'Download $name${size == null ? '' : ' (${_megabytes(size!)})'}',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
