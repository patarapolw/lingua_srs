part of '../yaml_import_view.dart';

/// Importing the previewed text or the picked files, and writing words back.
mixin _ImportArea on _YamlImportViewStateBase {
  /// Whether there is a folder to write the app's words back to.
  @override
  bool get _canWriteBack =>
      _staleFiles > 0 || _directoryFiles.any((file) => file.filePath != null);

  @override
  Future<void> _executeImport() async {
    if (_directoryFiles.isNotEmpty || (_writeBack && _staleFiles > 0)) {
      await _executeDirectoryImport();
      return;
    }

    // A preview of older text: parse the text as it is first, and import
    // that, or show why it can't be.
    final parsed = await _parseNow();
    if (!mounted) return;
    // On a phone, words not looked at yet are shown first, and a second
    // tap imports them; a lesson that doesn't parse shows why there.
    if (_showUnreadWords(parsed: parsed) || !parsed) return;
    final text = _yamlController.text.trim();
    final preview = _previewResult;
    if (text.isEmpty || preview == null) return;

    setState(() => _isParsing = true);
    try {
      final provider = context.read<AppProvider>();
      if (widget.aiSuggested) {
        LessonAiPrompt.addAiNotes(
          preview,
          isNew: (sentence) => !provider.hasSentenceLike(
            sentence,
            language: preview.lesson.languageKey,
          ),
        );
      }
      if (widget.vocabularyOnly) {
        // Not what the lesson's file says: see [VocabItem.source].
        for (final vocab in preview.lesson.vocabularies) {
          vocab.source = null;
        }
      }
      final merges = await _askAboutDuplicates([preview]);
      if (merges == null) {
        if (mounted) setState(() => _isParsing = false);
        return;
      }
      final importedLesson = (await provider.importParsedLessons(
        [preview],
        // Adding vocabulary names the lesson to add to, so a lesson with that
        // name is that lesson, even when it came from a file (whose virtual
        // path the typed name does not have): nothing to ask.
        onClash: widget.vocabularyOnly
            ? (_) async => LessonClashChoice.keepIncoming
            : _askAboutClash(1),
      )).single;
      final merged = await provider.mergeAfterImport(merges);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported "${importedLesson.displayTitle}" '
              '(${importedLesson.vocabularies.length} items) successfully!'
              '${_mergedText(merged)}',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Import failed: $e';
          _isParsing = false;
        });
      }
    }
  }

  /// On a phone, opens the Words tab when it shows something not looked
  /// at yet ([_wordsUpdated]), instead of importing: true when it did. With
  /// [parsed] true, a snack bar says to tap the button again to import.
  bool _showUnreadWords({required bool parsed}) {
    if (!_wordsUpdated ||
        _tabController.index == 1 ||
        MediaQuery.sizeOf(context).width >= 700) {
      return false;
    }
    _tabController.animateTo(1);
    if (parsed) {
      final button = widget.vocabularyOnly ? 'Add' : 'Save';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Check the words, then tap $button again to import.'),
        ),
      );
    }
    return true;
  }

  /// Whether words of [preview] were skipped for want of a dictionary that
  /// can be downloaded.
  bool _needsDictionary(YamlParseResult preview) =>
      preview.skippedWords.any((word) => !word.isKanji) &&
      _fillings.any(
        (filling) =>
            filling.isFor(preview) &&
            filling.dictionary != null &&
            !filling.onDevice,
      );

  Future<void> _executeDirectoryImport() async {
    final selectedFiles = _directoryFiles
        .where((file) => _selectedDirectoryPaths.contains(file.sourceKey))
        .toList();
    setState(() {
      _isParsing = true;
      _progressMessage = 'Looking for duplicates...';
      _progressCurrent = 0;
      _progressTotal = 0;
    });
    final merges = await _askAboutDuplicates(
      [for (final file in selectedFiles) file.preview],
      reviews: [for (final file in selectedFiles) ...file.reviews],
    );
    if (!mounted) return;
    if (merges == null) {
      setState(() {
        _isParsing = false;
        _progressMessage = null;
      });
      return;
    }
    setState(() {
      _isParsing = true;
      _progressMessage = 'Importing lessons...';
      _progressCurrent = 0;
      _progressTotal = selectedFiles.length;
    });
    final provider = context.read<AppProvider>();
    try {
      final importedLessons = await provider.importLessonFiles(
        selectedFiles.map((file) => file.preview).toList(),
        reviews: [for (final file in selectedFiles) ...file.reviews],
        exported: exportedWordIds(selectedFiles),
        onClash: _askAboutClash(selectedFiles.length),
        onProgress: (current, total) {
          if (!mounted) return;
          setState(() {
            _progressCurrent = current;
            _progressTotal = total;
          });
        },
      );
      final importedCount = importedLessons.length;
      final merged = await provider.mergeAfterImport(merges);
      final importedSources =
          await StorageService.loadImportedMarkdownSources();
      for (final file in selectedFiles) {
        // Offered again once the dictionary its skipped words need is here.
        if (_needsDictionary(file.preview)) continue;
        importedSources[file.sourceKey] = file.sourceHash;
      }
      await StorageService.saveImportedMarkdownSources(importedSources);
      // The files just imported are in step with their lessons now, as the
      // unchanged ones are: both can take the app's words.
      final written = _writeBack
          ? await writeLessonFiles(provider, [
              ..._unchangedFiles,
              for (final file in selectedFiles) ?file.fileRef,
            ])
          : null;
      if (!mounted) return;
      setState(() {
        _progressCurrent = importedCount;
        _progressMessage = null;
      });
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      if (written != null && written.errors.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Some files were not updated'),
            content: SingleChildScrollView(
              child: SelectableText(
                describeImportErrors(
                  'The app\'s words could not be written to '
                  '${written.errors.length} files, which were left as '
                  'they are:',
                  written.errors,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported $importedCount lessons; skipped $_directorySkipped '
            'files that are not lessons, $_directoryUnchanged '
            'unchanged Markdown files; '
            '${_directoryErrors.length} invalid files excluded. '
            'Existing SRS progress was preserved.'
            '${_mergedText(merged)}'
            '${written == null ? '' : ' Wrote ${written.words} words to '
                      '${written.files} files.'}',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _progressMessage = null;
        _errorMessage = 'Directory import failed: $error';
      });
    }
  }

  /// Asks which words to import are the same word as one saved, or as
  /// another imported, before anything is saved (#501). The merges to make
  /// once [parsed] is imported: none when nothing looks alike, or null to
  /// go back without importing.
  Future<List<({String survivorId, List<String> absorbedIds})>?>
  _askAboutDuplicates(
    List<YamlParseResult> parsed, {
    Iterable<ImportedReview> reviews = const [],
  }) async {
    final pairs = await context.read<AppProvider>().duplicatesBeforeImport(
      parsed,
      reviews: reviews,
    );
    if (!mounted) return null;
    return askImportDuplicates(context, pairs);
  }
}

/// What the import's snack bar adds for [merged] merges.
String _mergedText(int merged) => switch (merged) {
  0 => '',
  1 => ' Merged 1 word with its duplicate.',
  _ => ' Merged $merged words with their duplicates.',
};
