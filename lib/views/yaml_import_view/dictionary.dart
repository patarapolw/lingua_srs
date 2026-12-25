part of '../yaml_import_view.dart';

/// What a dictionary did about the words without a meaning of the lessons in
/// one language, or could do once it is downloaded.
class _WordFilling {
  /// The lessons' language, a tag, and that of their meanings, or empty.
  final String language;
  final String meaningLanguage;

  /// Null when the app has none for these languages.
  final TagDictionary? dictionary;

  /// Whether the dictionary is on this device.
  final bool onDevice;

  /// What the dictionary has for each word, by [WordToFill.key], the
  /// likeliest first.
  final Map<String, List<WordFill>> found;

  /// The words, each once.
  final List<WordToFill> words;

  /// Whether [words] are kanji ([WordToFill.isKanji]), which the app has no
  /// dictionary for.
  final bool isKanji;

  const _WordFilling({
    required this.language,
    required this.meaningLanguage,
    required this.words,
    this.dictionary,
    this.onDevice = false,
    this.found = const {},
    this.isKanji = false,
  });

  static String keyOf(YamlParseResult parsed) =>
      '${parsed.lesson.targetLanguage}\u0000${parsed.lesson.meaningLanguage}';

  /// Whether it is about the words, not the kanji, of [parsed].
  bool isFor(YamlParseResult parsed) =>
      !isKanji && keyOf(parsed) == '$language\u0000$meaningLanguage';

  bool has(WordToFill word) => found[word.key]?.isNotEmpty ?? false;
}

/// Filling in the words without a meaning from a dictionary, and downloading
/// it.
mixin _DictionaryArea on _YamlImportViewStateBase {
  /// What the dictionary has for the words looked up so far, by dictionary,
  /// language and word, so that typing on doesn't look them up again.
  final _lookedUp = <String, List<WordFill>>{};

  /// The id of the meaning picked for a word ([_changeMeaning]), by language
  /// and word. Per screen, not saved: once imported, the saved word tells
  /// which it is.
  final _pickedFills = <String, String>{};

  /// What can be downloaded, by the dictionary's file, once known:
  /// Wiktionary has one for each language.
  final _releases = <String, DictionaryRelease>{};

  /// The file of the dictionary being downloaded, or whose download failed.
  String? _downloadKey;
  String? _dictionaryError;

  static String _scoped(String scope, String language, String word) =>
      '$scope\u0000$language\u0000$word';

  /// Looks up the words without a meaning of [parsed], those of a language
  /// together, as a look-up reads the whole dictionary.
  @override
  Future<List<_WordFilling>> _fillingsOf(
    Iterable<YamlParseResult> parsed,
  ) async {
    final groups = <String, List<YamlParseResult>>{};
    for (final result in parsed) {
      if (result.wordsToFill.isEmpty) continue;
      (groups[_WordFilling.keyOf(result)] ??= []).add(result);
    }
    return [
      for (final results in groups.values)
        for (final isKanji in const [false, true])
          if ({
                for (final result in results)
                  for (final word in result.wordsToFill)
                    if (word.isKanji == isKanji) word.key: word,
              }.values.toList()
              case final words when words.isNotEmpty)
            isKanji
                ? _WordFilling(
                    language: results.first.lesson.targetLanguage,
                    meaningLanguage: results.first.lesson.meaningLanguage,
                    words: words,
                    isKanji: true,
                  )
                : await _fillingOf(results.first.lesson, words),
    ];
  }

  Future<_WordFilling> _fillingOf(Lesson lesson, List<WordToFill> words) async {
    final language = lesson.targetLanguage;
    final meaningLanguage = lesson.meaningLanguage;
    final dictionary = LanguageSupport.of(language).wordDictionary(language);
    if (dictionary == null ||
        (lesson.hasMeaningLanguage &&
            Lesson.languageCodeOf(meaningLanguage) !=
                dictionary.meaningLanguage)) {
      return _WordFilling(
        language: language,
        meaningLanguage: meaningLanguage,
        words: words,
      );
    }
    String keyOf(WordToFill word) =>
        _scoped(dictionary.store.file, language, word.key);
    final unknown = [
      for (final word in words)
        if (!_lookedUp.containsKey(keyOf(word))) word,
    ];
    var onDevice = true;
    if (unknown.isNotEmpty) {
      Map<String, List<WordFill>>? found;
      try {
        found = await dictionary.lookUp(unknown);
      } catch (_) {
        // Damaged, or of a format an older version kept: it is offered for
        // download again.
      }
      onDevice = found != null;
      for (final word in unknown) {
        if (found?[word.key] case final fills?) _lookedUp[keyOf(word)] = fills;
      }
    }
    if (!onDevice && !_releases.containsKey(dictionary.store.file)) {
      unawaited(_findRelease(dictionary));
    }
    return _WordFilling(
      language: language,
      meaningLanguage: meaningLanguage,
      words: words,
      dictionary: dictionary,
      onDevice: onDevice,
      found: {for (final word in words) word.key: ?_lookedUp[keyOf(word)]},
    );
  }

  /// The meaning each word of [parsed] is filled in with, by
  /// [WordToFill.key]: the one picked, else the one the word has in the
  /// saved lesson [parsed] updates, else the likeliest.
  @override
  Map<String, WordFill> _fillsFor(
    YamlParseResult parsed,
    List<_WordFilling> fillings,
  ) {
    final filling = fillings.where((each) => each.isFor(parsed)).firstOrNull;
    if (filling == null) return const {};
    final saved =
        context.read<AppProvider?>()?.savedWordIdsFor(parsed.lesson) ??
        const <String>{};
    return {
      for (final word in parsed.wordsToFill)
        if (filling.found[word.key] case final fills? when fills.isNotEmpty)
          word.key:
              fills
                  .where((fill) => fill.id == _pickedIn(filling, word.key))
                  .firstOrNull ??
              fills.where((fill) => saved.contains(fill.id)).firstOrNull ??
              fills.first,
    };
  }

  String? _pickedIn(_WordFilling filling, String word) =>
      _pickedFills[_scoped('', filling.language, word)];

  /// The dictionary's meanings for [vocab], a word of the preview that it
  /// filled in, with the filling and the word's key.
  (_WordFilling, String, List<WordFill>)? _fillsOf(VocabItem vocab) {
    final key = _previewResult?.filledWords[vocab.id];
    if (key == null) return null;
    for (final filling in _fillings) {
      if (filling.found[key] case final fills?) return (filling, key, fills);
    }
    return null;
  }

  @override
  (int, int)? _fillPlaceOf(VocabItem vocab) {
    final (_, _, fills) = _fillsOf(vocab) ?? (null, null, const <WordFill>[]);
    final place = fills.indexWhere((fill) => fill.id == vocab.id);
    return place < 0 ? null : (place + 1, fills.length);
  }

  @override
  Future<void> _changeMeaning(VocabItem vocab) async {
    final of = _fillsOf(vocab);
    if (of == null) return;
    final (filling, key, fills) = of;
    final picked = await showWordFillPicker(
      context,
      word: vocab.targetWord,
      fills: fills,
      current: vocab.id,
    );
    if (picked == null || picked == vocab.id || !mounted) return;
    _pickedFills[_scoped('', filling.language, key)] = picked;
    _parseCurrentYaml();
  }

  /// Asks what can be downloaded, to say its size on the button, which works
  /// without it.
  Future<DictionaryRelease?> _findRelease(TagDictionary dictionary) async {
    try {
      final release = await dictionary.store.latest();
      if (mounted) setState(() => _releases[dictionary.store.file] = release);
      return release;
    } catch (_) {
      return null;
    }
  }

  Future<void> _downloadDictionary(TagDictionary dictionary) async {
    if (_downloading) return;
    setState(() {
      _downloadKey = dictionary.store.file;
      _dictionaryError = null;
      _downloaded = 0;
      _downloadCancelled = false;
    });
    var done = false;
    try {
      // Asked again: a new version may have come out since.
      final release = await dictionary.store.latest();
      if (!mounted || _downloadCancelled) return;
      setState(() => _releases[dictionary.store.file] = release);
      done =
          await dictionary.store.download(
            release,
            onProgress: (bytes) {
              if (mounted) setState(() => _downloaded = bytes);
            },
            cancelled: () => _downloadCancelled,
          ) !=
          null;
    } catch (error) {
      if (mounted) {
        setState(
          () => _dictionaryError = error is FormatException
              ? error.message
              : 'Couldn\'t download ${dictionary.name}. Check your '
                    'connection and try again. ($error)',
        );
      }
    } finally {
      if (mounted) setState(() => _downloaded = null);
    }
    if (!done || !mounted) return;
    final readAgain = _readSourcesAgain;
    if (readAgain == null) {
      _parseCurrentYaml();
      return;
    }
    final selected = {..._selectedDirectoryPaths};
    await readAgain();
    if (!mounted) return;
    setState(
      () => _selectedDirectoryPaths
        ..clear()
        ..addAll([
          for (final file in _directoryFiles)
            if (selected.contains(file.sourceKey)) file.sourceKey,
        ]),
    );
  }

  /// What the dictionaries did, one banner per language. With [canChange],
  /// each word's meaning can be changed in the list below; picked files show
  /// no words, so there the words with other meanings are named.
  @override
  List<Widget> _fillBanners({required bool canChange}) => [
    for (final filling in _fillings)
      DictionaryFillBanner(
        dictionary: filling.dictionary?.name,
        language: filling.language,
        meaningLanguage: filling.meaningLanguage,
        isKanji: filling.isKanji,
        onDevice: filling.onDevice,
        filled: filling.words.where(filling.has).length,
        ambiguous: [
          if (!canChange)
            for (final word in filling.words)
              if ((filling.found[word.key]?.length ?? 0) > 1) word.word,
        ],
        skipped: [
          for (final word in filling.words)
            if (!filling.has(word))
              [
                word.word,
                if (word.reading.isNotEmpty) '(${word.reading})',
              ].join(' '),
        ],
        size: _releases[filling.dictionary?.store.file]?.bytes,
        downloaded: _downloadKey == filling.dictionary?.store.file
            ? _downloaded
            : null,
        error: _downloadKey == filling.dictionary?.store.file
            ? _dictionaryError
            : null,
        onDownload: _downloading || _isParsing
            ? null
            : () => _downloadDictionary(filling.dictionary!),
        onCancel: _downloadCancelled
            ? null
            : () => setState(() => _downloadCancelled = true),
      ),
  ];
}
