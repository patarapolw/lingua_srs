part of '../yaml_import_view.dart';

/// Picking files and folders, reading them, and the notes about what was read.
mixin _SourcesArea on _YamlImportViewStateBase {
  @override
  Future<void> _pickFiles([ImportFormat? format]) async {
    final generate = format?.generate;
    if (generate != null) {
      final lessons = await generate(context);
      if (lessons == null || lessons.isEmpty) return;
      // Read like picked files, so they are previewed before any is saved.
      await _importPickedSources(
        [
          for (final lesson in lessons)
            PickedMarkdownSource(
              // With its folder, which tells it from other tags' lessons.
              name: '${lesson.path.map(safePathSegment).join('/')}.md',
              sourceKey:
                  'generated:${format!.name}/${joinHierarchyPath(lesson.path)}',
              bytes: utf8.encode(lesson.contents),
              fromDictionary: true,
            ),
        ],
        label: format!.name,
        checkAll: true,
      );
      return;
    }
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: format != null
            ? 'Select ${format.label}'
            : 'Select Markdown, YAML, or ZIP lesson files, or a Pleco export',
        type: FileType.custom,
        allowedExtensions:
            format?.extensions ?? ['yaml', 'yml', 'txt', 'md', 'zip', 'xml'],
      );
      if (files.isEmpty) return;

      final sources = <PickedMarkdownSource>[];
      for (final file in files) {
        sources.add(
          PickedMarkdownSource(
            name: file.name,
            sourceKey: file.uri.toString(),
            bytes: await file.readAsBytes(),
          ),
        );
      }
      await _importPickedSources(
        sources,
        label: 'Selected files',
        checkAll: format != null,
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _isParsing = false;
          _progressMessage = null;
          _errorMessage = 'Failed to read selected files: $error';
        });
      }
    }
  }

  /// The languages, by source key, of the files of [result] that don't state
  /// theirs, to read them again with: a file imported before keeps its
  /// lesson's, and the others take the screen's ([LanguageSupport.settle]).
  /// Those it doesn't settle are asked about once, all together (#296).
  /// Null when there is nothing to read again.
  Future<Map<String, String>?> _languagesForUnknown(
    MarkdownDirectoryResult result,
  ) async {
    final provider = context.read<AppProvider>();
    final languages = <String, String>{};
    final unasked = <UnknownLanguageFile>[];
    final picked = _pickedLanguage != null;
    String? savedLanguage(Lesson? file) =>
        file == null ? null : provider.savedLanguageForFile(file);
    for (final file in result.scriptLanguage) {
      final language = LanguageSupport.settle(
        file.language,
        savedLanguage(file.file) ?? _importLanguage,
      );
      if (language != null && language != file.language) {
        languages[file.sourceKey] = language;
      }
    }
    for (final file in result.unknownLanguage) {
      final language =
          savedLanguage(file.file) ??
          LanguageSupport.settle(null, _importLanguage, picked: picked);
      if (language != null) {
        languages[file.sourceKey] = language;
      } else {
        unasked.add(file);
      }
    }
    if (unasked.isNotEmpty) {
      final chosen = await askLessonLanguage(context, count: unasked.length);
      if (chosen != null) {
        if (mounted) setState(() => _pickedLanguage = chosen);
        for (final file in unasked) {
          languages[file.sourceKey] = chosen;
        }
      }
    }
    return languages.isEmpty ? null : languages;
  }

  /// What a dictionary has for the words without a meaning of the files of
  /// [result], by source key, to read those files again with. A lesson made
  /// from a dictionary or another app's export is imported as it is (#412).
  /// Null when there is nothing to read again; [_fillings] says what the
  /// dictionaries did.
  Future<Map<String, Map<String, WordFill>>?> _fillFiles(
    MarkdownDirectoryResult result,
  ) async {
    final files = [
      for (final file in result.imports)
        if (!file.fromDictionary && file.preview.wordsToFill.isNotEmpty) file,
    ];
    if (files.isEmpty) return null;
    final fillings = await _fillingsOf([
      for (final file in files) file.preview,
    ]);
    if (!mounted) return null;
    _fillings = fillings;
    return {
      for (final file in files)
        file.sourceKey: _fillsFor(file.preview, fillings),
    };
  }

  /// Reads [sources] and lists their lessons, all checked at first with
  /// [checkAll] and none without: *Import from* checks them all, whatever
  /// its entry is, and picked files none, whatever their format is.
  Future<void> _importPickedSources(
    List<PickedMarkdownSource> sources, {
    required String label,
    required bool checkAll,
  }) async {
    if (sources.isEmpty || !mounted) return;
    _parseTimer?.cancel();
    _parseGeneration++;
    setState(() {
      _isParsing = true;
      _previewResult = null;
      _previewText = null;
      _parsePending = false;
      _directoryFiles = [];
      _fillings = const [];
      _directoryErrors = [];
      _directorySkipped = 0;
      _directorySkippedPaths = [];
      _withoutCantonese = 0;
      _directoryUnchanged = 0;
      _unchangedFiles = [];
      _staleFiles = 0;
      _errorMessage = null;
      _progressMessage = 'Reading selected lesson files...';
      _progressCurrent = 0;
      _progressTotal = sources.length;
    });
    _lessonNameController.clear();
    _yamlController.clear();
    _importSourceLabel = label;
    _readSourcesAgain = () =>
        _importPickedSources(sources, label: label, checkAll: checkAll);
    _tabController.animateTo(1);

    try {
      final importedSources =
          await StorageService.loadImportedMarkdownSources();
      if (!mounted) return;
      final plecoPlaces = PlecoPlaces.of(context.read<AppProvider>().lessons);
      var parseResult = await _parsePickedMarkdownSourcesInBackground(
        sources,
        importedSources,
        exportLanguage: _importLanguage,
        plecoPlaces: plecoPlaces,
      );
      if (!mounted) return;
      final lessonless = _lessonlessFiles(
        context.read<AppProvider>(),
        parseResult,
      );
      if (lessonless.isNotEmpty) {
        parseResult = await _parsePickedMarkdownSourcesInBackground(
          sources,
          importedSources,
          exportLanguage: _importLanguage,
          plecoPlaces: plecoPlaces,
          reimport: lessonless,
        );
      }
      if (!mounted) return;
      final languages = await _languagesForUnknown(parseResult);
      if (languages != null) {
        parseResult = await _parsePickedMarkdownSourcesInBackground(
          sources,
          importedSources,
          exportLanguage: _importLanguage,
          plecoPlaces: plecoPlaces,
          reimport: lessonless,
          languages: languages,
        );
      }
      if (!mounted) return;
      final fills = await _fillFiles(parseResult);
      if (fills != null) {
        parseResult = await _parsePickedMarkdownSourcesInBackground(
          sources,
          importedSources,
          exportLanguage: _importLanguage,
          plecoPlaces: plecoPlaces,
          reimport: lessonless,
          languages: languages ?? const {},
          fills: fills,
        );
      }
      if (!mounted) return;
      matchExportedWords(context.read<AppProvider>(), parseResult.imports);
      _reportUnknownLanguage(parseResult);
      parseResult.imports.sort(
        (first, second) =>
            MarkdownArchiveService.comparePaths(first.path, second.path),
      );

      if (!mounted) return;
      final followed = await context.read<AppProvider>().adoptFilePaths(
        parseResult.unchangedLessons,
      );
      if (!mounted) return;
      setState(() {
        _directoryFiles = parseResult.imports;
        _selectedDirectoryPaths.clear();
        if (checkAll) _checkAllFiles();
        _directoryErrors = parseResult.errors;
        _directorySkipped = parseResult.skipped;
        _directorySkippedPaths = parseResult.skippedPaths;
        _withoutCantonese = parseResult.withoutCantonese;
        _directoryUnchanged = parseResult.unchanged;
        _progressCurrent = sources.length;
        _isParsing = false;
        _progressMessage = null;
        if (parseResult.imports.isEmpty) {
          _errorMessage = parseResult.errors.isEmpty
              ? parseResult.unchanged > 0
                    ? 'No changed Markdown files found. '
                          '${parseResult.unchanged} unchanged files were skipped.'
                          '${_followedNote(followed)}'
                    : _nothingFoundNote(parseResult)
              : describeImportErrors(
                  'No importable files found. ${parseResult.errors.length} '
                  'files could not be parsed:',
                  parseResult.errors,
                );
        }
      });
      if (parseResult.imports.isNotEmpty) _showFollowed(followed);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _progressMessage = null;
        _errorMessage = 'Failed to parse selected files: $error';
      });
      return;
    }
  }

  @override
  Future<void> _pickDirectory() async {
    if (Platform.isMacOS) {
      await _pickMultipleDirectories();
      return;
    }

    try {
      final directoryPath = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select a folder of lesson Markdown files',
      );
      if (directoryPath == null) return;
      await _importFromDirectories([directoryPath], label: 'Markdown folder');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _progressMessage = null;
        _errorMessage = 'Failed to scan directory: $error';
      });
    }
  }

  Future<void> _pickMultipleDirectories() async {
    try {
      final selectedPaths = await FilePicker.pickFileAndDirectoryPaths(
        dialogTitle: 'Select lesson folders and files',
        type: FileType.custom,
        allowedExtensions: ['yaml', 'yml', 'txt', 'md', 'zip', 'xml'],
      );
      if (selectedPaths.isEmpty) return;

      final directoryPaths = <String>[];
      final fileSources = <PickedMarkdownSource>[];
      for (final path in selectedPaths) {
        if (await Directory(path).exists()) {
          directoryPaths.add(path);
        } else if (await File(path).exists()) {
          final file = File(path);
          fileSources.add(
            PickedMarkdownSource(
              name: path.split(RegExp(r'[/\\]')).last,
              sourceKey: file.uri.toString(),
              bytes: await file.readAsBytes(),
            ),
          );
        }
      }

      if (directoryPaths.isEmpty && fileSources.isEmpty) return;
      await _importFromDirectories(
        directoryPaths,
        files: fileSources,
        label: 'Selected folders and files',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _progressMessage = null;
        _errorMessage = 'Failed to select folders: $error';
      });
    }
  }

  Future<void> _importFromDirectories(
    List<String> directoryPaths, {
    List<PickedMarkdownSource> files = const [],
    required String label,
  }) async {
    _parseTimer?.cancel();
    _parseGeneration++;
    setState(() {
      _isParsing = true;
      _previewResult = null;
      _previewText = null;
      _parsePending = false;
      _directoryFiles = [];
      _fillings = const [];
      _directoryErrors = [];
      _directorySkipped = 0;
      _directorySkippedPaths = [];
      _withoutCantonese = 0;
      _directoryUnchanged = 0;
      _unchangedFiles = [];
      _staleFiles = 0;
      _errorMessage = null;
      _progressMessage = 'Scanning Markdown files...';
      _progressCurrent = 0;
      _progressTotal = 0;
    });
    _lessonNameController.clear();
    _yamlController.clear();
    _importSourceLabel = label;
    _readSourcesAgain = () =>
        _importFromDirectories(directoryPaths, files: files, label: label);
    _tabController.animateTo(1);

    final markdownPaths = <String>[];
    final seenPaths = <String>{};
    for (final directoryPath in directoryPaths) {
      for (final path in await markdownFilesUnder(Directory(directoryPath))) {
        if (seenPaths.add(markdownSourceKey(path))) markdownPaths.add(path);
      }
    }
    if (mounted) {
      setState(() {
        _progressTotal = markdownPaths.length + files.length;
        _progressMessage = 'Reading and validating Markdown files...';
      });
    }

    final importedSources = await StorageService.loadImportedMarkdownSources();
    if (mounted) {
      setState(() {
        _progressMessage = 'Parsing Markdown files in the background...';
        _progressCurrent = 0;
        _progressTotal = markdownPaths.length + files.length;
      });
    }
    if (!mounted) return;
    final plecoPlaces = PlecoPlaces.of(context.read<AppProvider>().lessons);
    Future<MarkdownDirectoryResult> read([
      Set<String> reimport = const {},
      Map<String, String> languages = const {},
      Map<String, Map<String, WordFill>> fills = const {},
    ]) async => _combineMarkdownDirectoryResults([
      if (markdownPaths.isNotEmpty)
        await _parseMarkdownDirectoryInBackground(
          markdownPaths,
          directoryPaths,
          importedSources,
          reimport: reimport,
          languages: languages,
          fills: fills,
        ),
      if (files.isNotEmpty)
        await _parsePickedMarkdownSourcesInBackground(
          files,
          importedSources,
          exportLanguage: _importLanguage,
          plecoPlaces: plecoPlaces,
          reimport: reimport,
          languages: languages,
          fills: fills,
        ),
    ]);
    var result = await read();
    if (!mounted) return;
    final lessonless = _lessonlessFiles(context.read<AppProvider>(), result);
    if (lessonless.isNotEmpty) result = await read(lessonless);
    if (!mounted) return;
    final languages = await _languagesForUnknown(result);
    if (languages != null) result = await read(lessonless, languages);
    if (!mounted) return;
    final fills = await _fillFiles(result);
    if (fills != null) {
      result = await read(lessonless, languages ?? const {}, fills);
    }
    if (!mounted) return;
    matchExportedWords(context.read<AppProvider>(), result.imports);
    _reportUnknownLanguage(result);
    result.imports.sort(
      (first, second) =>
          MarkdownArchiveService.comparePaths(first.path, second.path),
    );

    if (!mounted) return;
    final provider = context.read<AppProvider>();
    final followed = await provider.adoptFilePaths(result.unchangedLessons);
    final stale = await writeLessonFiles(
      provider,
      result.unchangedFiles,
      dryRun: true,
    );
    if (!mounted) return;
    setState(() {
      _unchangedFiles = result.unchangedFiles;
      _staleFiles = stale.files;
      _directoryFiles = result.imports;
      _selectedDirectoryPaths.clear();
      _directoryErrors = result.errors;
      _directorySkipped = result.skipped;
      _directorySkippedPaths = result.skippedPaths;
      _withoutCantonese = result.withoutCantonese;
      _directoryUnchanged = result.unchanged;
      _progressCurrent = markdownPaths.length + files.length;
      _isParsing = false;
      _progressMessage = null;
      if (result.imports.isEmpty) {
        _errorMessage = result.errors.isEmpty
            ? result.unchanged > 0
                  ? 'No changed Markdown files found. '
                        '${result.unchanged} unchanged files were skipped.'
                        '${_followedNote(followed)}'
                  : _nothingFoundNote(result)
            : describeImportErrors(
                'No importable files found. ${result.errors.length} '
                'files could not be parsed:',
                result.errors,
              );
      }
    });
    if (result.imports.isNotEmpty) _showFollowed(followed);
  }

  void _showFollowed(int count) {
    if (count == 0 || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_followedNote(count).trim())));
  }

  /// Asks which lesson is primary when an import of [fileCount] files adds
  /// a lesson whose name is taken in its folder, remembering an answer given
  /// for the rest of the import.
  @override
  Future<LessonClashChoice> Function(LessonNameClash) _askAboutClash(
    int fileCount,
  ) {
    LessonClashChoice? forRest;
    var asked = 0;
    return (clash) async {
      final remembered = forRest;
      if (remembered != null) return remembered;
      asked++;
      if (!mounted) return LessonClashChoice.keepBoth;
      final answer = await showLessonClashDialog(
        context,
        clash,
        importing: true,
        remaining: fileCount - asked,
      );
      final choice = answer?.choice ?? LessonClashChoice.keepBoth;
      if (answer?.forRest ?? false) forRest = choice;
      return choice;
    };
  }
}

/// Lists the files of [result] whose language is still unknown, because
/// asking for it was cancelled, with the files that could not be read.
void _reportUnknownLanguage(MarkdownDirectoryResult result) {
  result.errors.addAll([
    for (final file in result.unknownLanguage)
      describeImportError(file.path, const LessonLanguageUnknownException()),
  ]);
}

/// Says that [count] lessons took the file paths of unchanged files
/// ([AppProvider.adoptFilePaths]), or nothing.
String _followedNote(int count) => count == 0
    ? ''
    : ' ${count == 1 ? '1 lesson' : '$count lessons'} imported before '
          'file paths were kept now ${count == 1 ? 'follows its' : 'follow their'} '
          'file.';

/// Why [result] has no lesson to import, when nothing failed.
String _nothingFoundNote(MarkdownDirectoryResult result) =>
    result.withoutCantonese > 0
    ? 'No cards to import. ${withoutCantoneseNote(result.withoutCantonese)}'
    : 'No lesson Markdown files were found.'
          '${_skippedNote(result.skippedPaths)}';

/// Says that [count] cards of a Pleco export were left out of Cantonese
/// lessons, and what to do about it.
String withoutCantoneseNote(int count) =>
    '${count == 1 ? '1 card has' : '$count cards have'} no Cantonese reading, '
    'so ${count == 1 ? 'it was' : 'they were'} left out. To import '
    '${count == 1 ? 'it' : 'them'} as Mandarin, change Language.';

/// Names the files that were not lessons, at most [shown] of them, and
/// says what makes a Markdown file a lesson. Empty when there are none.
String _skippedNote(List<String> paths, {int shown = 5}) {
  if (paths.isEmpty) return '';
  final names = paths.take(shown).join(', ');
  final more = paths.length > shown ? ' and ${paths.length - shown} more' : '';
  return ' Not lessons, so skipped: $names$more. A Markdown file is a '
      'lesson when its frontmatter has vocabulary:, or when it has no '
      'frontmatter and has a ## Vocabulary section.';
}
