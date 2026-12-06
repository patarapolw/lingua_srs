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
    if (!await _parseNow()) return;
    if (!mounted) return;
    final text = _yamlController.text.trim();
    final preview = _previewResult;
    if (text.isEmpty || preview == null) return;

    setState(() => _isParsing = true);
    try {
      final provider = context.read<AppProvider>();
      if (widget.aiSuggested) {
        LessonAiPrompt.addAiNotes(
          preview,
          isNew: (sentence) => !provider.hasSentenceLike(sentence),
        );
      }
      if (widget.vocabularyOnly) {
        // Not what the lesson's file says: see [VocabItem.source].
        for (final vocab in preview.lesson.vocabularies) {
          vocab.source = null;
        }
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

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported "${importedLesson.displayTitle}" '
              '(${importedLesson.vocabularies.length} items) successfully!',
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

  Future<void> _executeDirectoryImport() async {
    final selectedFiles = _directoryFiles
        .where((file) => _selectedDirectoryPaths.contains(file.sourceKey))
        .toList();
    setState(() {
      _isParsing = true;
      _progressMessage = 'Importing lessons...';
      _progressCurrent = 0;
      _progressTotal = selectedFiles.length;
    });
    final provider = context.read<AppProvider>();
    try {
      final importedLessons = await provider.importParsedLessons(
        selectedFiles.map((file) => file.preview).toList(),
        onClash: _askAboutClash(selectedFiles.length),
        onProgress: (current, total) {
          if (!mounted) return;
          setState(() {
            _progressCurrent = current;
            _progressTotal = total;
          });
        },
      );
      await provider.applyImportedReviews([
        for (final file in selectedFiles) ...file.reviews,
      ], exported: exportedWordIds(selectedFiles));
      final importedCount = importedLessons.length;
      final importedSources =
          await StorageService.loadImportedMarkdownSources();
      for (final file in selectedFiles) {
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
}
