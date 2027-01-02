part of '../yaml_import_view.dart';

/// Building the import screen.
mixin _ScreenArea on _YamlImportViewStateBase {
  @override
  Widget build(BuildContext context) {
    // Typed or pasted text is lost on leaving: ask first, unless it is still
    // the text the screen opened with (#280).
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _yamlController,
      builder: (context, value, child) => UnsavedChangesScope(
        hasChanges: value.text.trim() != (widget.initialYaml ?? '').trim(),
        message: 'The text you typed or pasted hasn\'t been imported.',
        child: child!,
      ),
      child: _screen(context),
    );
  }

  Widget _screen(BuildContext context) {
    final theme = Theme.of(context);
    final compactBar = MediaQuery.sizeOf(context).width < 700;
    // Other formats the import language has (a Pleco export for Mandarin):
    // named only then, to keep the screen quiet.
    final formats = LanguageSupport.of(_importLanguage)
        .importFormats(_importLanguage ?? '');
    final vocabularyOnly = widget.vocabularyOnly;
    final dictionary = LanguageSupport.of(_importLanguage)
        .wordDictionary(_importLanguage ?? '');
    final example = LanguageSupport.of(_importLanguage)
        .lessonExample(_importLanguage ?? '');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          vocabularyOnly
              ? 'Add Vocabulary'
              : compactBar
              ? 'Import'
              : 'Import Lessons',
        ),
        actions: [
          // Files and folders are whole lessons, not vocabulary to add.
          if (vocabularyOnly)
            const SizedBox.shrink()
          else if (compactBar) ...[
            IconButton(
              icon: const Icon(Icons.file_open_outlined),
              tooltip: _pickFilesTooltip,
              onPressed: _isParsing ? null : () => _pickFiles(),
            ),
            // Folders are for VitePress-compatible lesson folders, which
            // only exist on desktop.
            if (_supportsFolderImport)
              IconButton(
                icon: const Icon(Icons.folder_open_outlined),
                tooltip: Platform.isMacOS ? 'Select Folders' : 'Select Folder',
                onPressed: _isParsing ? null : _pickDirectory,
              ),
          ] else ...[
            Tooltip(
              message: _pickFilesTooltip,
              child: TextButton.icon(
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Files'),
                onPressed: _isParsing ? null : () => _pickFiles(),
              ),
            ),
            if (_supportsFolderImport)
              TextButton.icon(
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(Platform.isMacOS ? 'Folders' : 'Folder'),
                onPressed: _isParsing ? null : _pickDirectory,
              ),
          ],
          const SizedBox(width: 8),
          FilledButton.icon(
            icon: _isParsing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check),
            label: Text(
              vocabularyOnly
                  ? (compactBar ? 'Add' : 'Add Vocabulary')
                  : _directoryFiles.isEmpty && _writeBack && _staleFiles > 0
                  ? (compactBar
                        ? 'Update $_staleFiles'
                        : 'Update $_staleFiles Files')
                  : _directoryFiles.isEmpty
                  ? (compactBar ? 'Save' : 'Import Markdown')
                  : (compactBar
                        ? 'Save ${_selectedDirectoryPaths.length}'
                        : 'Import ${_selectedDirectoryPaths.length} Lessons'),
            ),
            onPressed:
                (_previewResult != null ||
                        _selectedDirectoryPaths.isNotEmpty ||
                        (_writeBack && _staleFiles > 0)) &&
                    !_isParsing &&
                    !_downloading
                ? _executeImport
                : null,
          ),
          SizedBox(width: compactBar ? 8 : 16),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 700;
          final hint = vocabularyOnly
              ? 'vocabulary:\n'
                    '  nouns:  # Replace with a part of speech\n'
                    '    - target: "Word"\n'
                    '      meaning: "Meaning"\n'
                    '      examples:\n'
                    '        - target: "Sentence with **word**"\n'
                    '          meaning: "Translated sentence with **meaning**"'
              : dictionary == null
              ? example.markdown
              : example.markdownWithBareWord(dictionary.name);
          final editor = Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_progressMessage != null) ...[
                  Text(_progressMessage!),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: _progressTotal == 0
                        ? null
                        : _progressCurrent / _progressTotal,
                  ),
                  const SizedBox(height: 12),
                ],
                // Vocabulary added to a lesson is in the lesson's language.
                if (!vocabularyOnly) ...[
                  ImportLanguageRow(
                    language: _importLanguage,
                    learned:
                        context.read<AppProvider?>()?.languages ?? const [],
                    formats: formats,
                    enabled: !_isParsing && !_movingSection,
                    onLanguage: _setLanguage,
                    onFormat: _pickFiles,
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  'Lesson name',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _lessonNameController,
                  enabled: !_isParsing && _directoryFiles.isEmpty,
                  readOnly: vocabularyOnly,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: 'e.g. Unit 2::Lesson 1',
                    helperText: vocabularyOnly
                        ? 'The words are added to this lesson; its other '
                              'words, its text and SRS progress are kept.'
                        : 'Use :: to separate hierarchy levels. Enter an '
                              'existing lesson\'s name to add vocabulary '
                              'to it; existing words and SRS progress are '
                              'kept.',
                    helperMaxLines: 3,
                  ),
                  onChanged: (_) => _parseCurrentYaml(),
                ),
                const SizedBox(height: 12),
                Expanded(
                  // Pasted HTML (a web page, Google Docs) becomes
                  // Markdown, as in the lesson editor. The text is laid
                  // out by a WebView, which keeps taller CJK glyphs
                  // inside the box (#207).
                  child: MarkdownEditor(
                    controller: _yamlController,
                    language: _previewResult?.lesson.targetLanguage,
                    enabled: !_isParsing && _directoryFiles.isEmpty,
                    hintText: hint,
                    allowPreview: !vocabularyOnly,
                    // On the switch's row, so the heading, its help and
                    // the switch take two rows rather than three.
                    label: Text(
                      vocabularyOnly
                          ? 'Vocabulary YAML (no Markdown)'
                          : 'Markdown',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    description: vocabularyOnly && !widget.aiSuggested
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!vocabularyOnly)
                                LessonWritingHelp(
                                  editor: _yamlController,
                                  text:
                                      'List words under a ## Vocabulary '
                                      'heading, as below. '
                                      '${dictionary == null || narrow ? '' : 'A word alone is enough: ${dictionary.name} can fill in the rest. '}'
                                      'YAML frontmatter '
                                      'with vocabulary:, or plain YAML, '
                                      'works too.',
                                ),
                              if (!vocabularyOnly && formats.isNotEmpty)
                                Text(
                                  'Or use Import from, above, for '
                                  '${{for (final format in formats) format.app}.join(' or ')}.',
                                  key: const ValueKey('import-app-export'),
                                  style: theme.textTheme.bodySmall,
                                ),
                              if (!vocabularyOnly && widget.aiSuggested)
                                const SizedBox(height: 4),
                              if (widget.aiSuggested)
                                Text(
                                  'Suggested by AI. Each word, and each '
                                  'example sentence not in your Sentence '
                                  'Pool yet, gets a note saying so when '
                                  'added.',
                                  style: theme.textTheme.bodySmall,
                                ),
                            ],
                          ),
                    previewMarkdown: YamlParserService.withoutFrontmatter,
                    onChanged: (_) => _parseCurrentYaml(),
                    fallback: MarkdownTextField(
                      controller: _yamlController,
                      maxLines: null,
                      expands: true,
                      enabled: !_isParsing && _directoryFiles.isEmpty,
                      textAlignVertical: TextAlignVertical.top,
                      keyboardType: TextInputType.multiline,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        height: 1.45,
                        leadingDistribution: TextLeadingDistribution.even,
                      ),
                      // No forced strut height: fallback glyphs (CJK) are
                      // taller than the strut and would be pushed up over
                      // the top border on desktop.
                      strutStyle: const StrutStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        height: 1.45,
                        leadingDistribution: TextLeadingDistribution.even,
                      ),
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        alignLabelWithHint: true,
                        hintText: hint,
                        hintStyle: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.65,
                          ),
                          fontFamily: 'monospace',
                          fontSize: 14,
                          height: 1.45,
                        ),
                        contentPadding: EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onChanged: (_) => _parseCurrentYaml(),
                    ),
                  ),
                ),
              ],
            ),
          );

          Widget fileTile(context, index) {
            final file = _directoryFiles[index];
            final skipped = file.preview.skippedWords.length;
            final lesson = file.preview.lesson;
            return Card(
              margin: const EdgeInsets.symmetric(vertical: 4),
              child: ListTile(
                dense: true,
                leading: Checkbox(
                  value: _selectedDirectoryPaths.contains(file.sourceKey),
                  onChanged: (checked) => setState(() {
                    if (checked == true) {
                      _selectedDirectoryPaths.add(file.sourceKey);
                    } else {
                      _selectedDirectoryPaths.remove(file.sourceKey);
                    }
                  }),
                ),
                title: Text(lesson.displayTitle),
                subtitle: Text(
                  // Its language, which the Language
                  // field can decide.
                  '${lesson.targetLanguage.toUpperCase()} · '
                  '${lesson.effectiveUnitTitle ?? file.path} · '
                  '${lesson.vocabularies.length} vocabulary items'
                  '${switch (file.wordsWithoutMeaning.length) {
                    0 => '',
                    final count => ' · $count without a meaning',
                  }}'
                  '${skipped == 0 ? '' : ' · $skipped skipped'}'
                  '${file.preview.wordsFromSection
                      ? ' · no frontmatter: words read from ## Vocabulary'
                      : file.preview.vocabularySection == null
                      ? ''
                      : ' · ## Vocabulary section will be removed; '
                            'paste the file into the editor to move its words to the frontmatter'}',
                ),
              ),
            );
          }

          // A typed lesson's words scroll as one page, with its summary
          // and banners. Picked files, errors and an empty editor keep the
          // column below.
          final preview = _directoryFiles.isEmpty && _previewResult != null
              ? ImportPreviewList(
                  preview: _previewResult!,
                  savedWords: _savedWords,
                  withoutCloze: _withoutCloze,
                  fillPlaceOf: _fillPlaceOf,
                  onChangeMeaning: _changeMeaning,
                  leading: [
                    // A phone's tab already names it.
                    if (!narrow) ...[
                      Text(
                        'Validation & Preview',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!vocabularyOnly)
                      if (_nearMissHeading case final heading?)
                        _nearMissBanner(theme, heading),
                    if (_errorMessage case final message?) ...[
                      _errorBox(theme, message),
                      const SizedBox(height: 12),
                    ],
                    ..._fillBanners(canChange: true),
                    if (_previewResult!.vocabularySection != null)
                      _vocabularySectionWarning(theme, _previewResult!),
                  ],
                )
              : _pageOf(
                  // On a phone, what is said about the files can take the
                  // whole screen: they scroll with it.
                  tile: narrow && _directoryFiles.isNotEmpty ? fileTile : null,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Validation & Preview',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (!vocabularyOnly && _directoryFiles.isEmpty)
                        if (_nearMissHeading case final heading?)
                          _nearMissBanner(theme, heading),

                      if (_needsVocabulary && _directoryFiles.isEmpty)
                        _noVocabularyBanner(theme),
                      if (_languageUnknown && _directoryFiles.isEmpty)
                        _unknownLanguageBanner(theme),

                      if (_errorMessage case final message?)
                        _errorBox(theme, message),

                      if (_canWriteBack)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _writeBack,
                          onChanged: _isParsing
                              ? null
                              : (checked) => setState(
                                  () => _writeBack = checked ?? false,
                                ),
                          title: const Text(
                            'Write words from the app back to the files',
                          ),
                          subtitle: Text(
                            '${_staleFiles == 0
                                ? ''
                                : _staleFiles == 1
                                ? '1 unchanged file no longer matches the '
                                      'words in the app. '
                                : '$_staleFiles unchanged files no longer '
                                      'match the words in the app. '}'
                            'Words and examples edited or added in the app '
                            'are written to the vocabulary in each '
                            'file\'s frontmatter, for imported files after '
                            'they are merged. Lesson text is not touched.',
                          ),
                        ),

                      if (_directoryFiles.isNotEmpty) ...[
                        ..._fillBanners(canChange: false),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_directoryFiles.length} lessons found; '
                                '${_selectedDirectoryPaths.length} selected.',
                              ),
                            ),
                            TextButton(
                              onPressed: _isParsing || _allFilesChecked
                                  ? null
                                  : () => setState(_checkAllFiles),
                              child: const Text('Check all'),
                            ),
                            TextButton(
                              onPressed:
                                  _isParsing || _selectedDirectoryPaths.isEmpty
                                  ? null
                                  : () =>
                                        setState(_selectedDirectoryPaths.clear),
                              child: const Text('Uncheck all'),
                            ),
                          ],
                        ),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$_importSourceLabel ready',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${_directoryFiles.length} lessons found; '
                                  '${_selectedDirectoryPaths.length} selected, '
                                  '$_directorySkipped files skipped and '
                                  '$_directoryUnchanged unchanged.',
                                ),
                                if (_directorySkippedPaths.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _skippedNote(_directorySkippedPaths).trim(),
                                    style: TextStyle(
                                      color: theme.colorScheme.tertiary,
                                    ),
                                  ),
                                ],
                                if (_withoutCantonese > 0) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    withoutCantoneseNote(_withoutCantonese),
                                    style: TextStyle(
                                      color: theme.colorScheme.tertiary,
                                    ),
                                  ),
                                ],
                                if (misplacedKanjiReadingsNote(_directoryFiles)
                                    case final note?) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    note,
                                    style: TextStyle(
                                      color: theme.colorScheme.tertiary,
                                    ),
                                  ),
                                ],
                                if (wordsWithoutMeaningNote(_directoryFiles)
                                    case final note?) ...[
                                  const SizedBox(height: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 120,
                                    ),
                                    child: SingleChildScrollView(
                                      child: SelectableText(
                                        note,
                                        style: TextStyle(
                                          color: theme.colorScheme.tertiary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                const Text(
                                  'Matching lessons and vocabulary will be updated '
                                  'in place. Existing vocabulary SRS progress will '
                                  'be preserved; unmatched vocabulary will be kept.',
                                ),
                                if (_directoryErrors.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    '${_directoryErrors.length} files could not be '
                                    'parsed and will not be imported.',
                                    style: TextStyle(
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 200,
                                    ),
                                    child: SingleChildScrollView(
                                      child: SelectableText(
                                        describeImportErrors(
                                          '',
                                          _directoryErrors,
                                        ).trim(),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme.colorScheme.error,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Lessons Preview:',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (!narrow)
                          Expanded(
                            child: ListView.builder(
                              itemCount: _directoryFiles.length,
                              itemBuilder: fileTile,
                            ),
                          ),
                      ] else if (_previewResult != null) ...[
                        if (_previewResult!.vocabularySection != null)
                          _vocabularySectionWarning(theme, _previewResult!),
                        Card(
                          elevation: 0,
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.5),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _previewResult!.lesson.displayTitle,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (_previewResult!.lesson.effectiveUnitTitle !=
                                    null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _previewResult!.lesson.effectiveUnitTitle!,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    Chip(
                                      // The lesson's language, and that of its
                                      // meanings when it names one (#352).
                                      key: const ValueKey('preview-languages'),
                                      avatar: const Icon(
                                        Icons.language,
                                        size: 16,
                                      ),
                                      label: Text(
                                        _previewResult!.lesson.directionLabel(
                                          toNative: true,
                                        ),
                                      ),
                                    ),
                                    Chip(
                                      avatar: const Icon(Icons.style, size: 16),
                                      label: Text(
                                        '${_previewResult!.lesson.vocabularies.length} Vocabs',
                                      ),
                                    ),
                                    Chip(
                                      avatar: const Icon(
                                        Icons.format_quote,
                                        size: 16,
                                      ),
                                      label: Text(
                                        '${_previewResult!.sentences.length} Pooled Sentences',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Vocabulary Items Preview:',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView.builder(
                            itemCount:
                                _previewResult!.lesson.vocabularies.length,
                            itemBuilder: (context, idx) {
                              final v =
                                  _previewResult!.lesson.vocabularies[idx];
                              return Card(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                child: ListTile(
                                  dense: true,
                                  title: Text(
                                    v.targetWord,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  subtitle: Text(v.translation),
                                  trailing: Chip(
                                    label: Text(
                                      VocabPoolSearch.posLabel(
                                        v.pos,
                                        language: _previewResult!
                                            .lesson
                                            .targetLanguage,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ] else if (_errorMessage == null &&
                          !_languageUnknown &&
                          !_needsVocabulary)
                        const Expanded(
                          child: Center(
                            child: Text('Enter Markdown to see preview'),
                          ),
                        ),
                    ],
                  ),
                );

          if (narrow) {
            return Column(
              children: [
                TabBar(
                  controller: _tabController,
                  // Not "Preview": the editor's Edit | Preview switch shows
                  // the lesson's text rendered, while this tab shows the
                  // words read from it.
                  tabs: [
                    const Tab(text: 'Editor'),
                    Tab(
                      // A dot beside the name, with as much room kept on
                      // its other side, so the name stays centred.
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(width: 12),
                          const Text('Words'),
                          const SizedBox(width: 4),
                          Visibility(
                            key: const ValueKey('import-words-updated'),
                            visible: _wordsUpdated,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.error,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [editor, preview],
                  ),
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 6, child: editor),
              const VerticalDivider(width: 1),
              Expanded(flex: 5, child: preview),
            ],
          );
        },
      ),
    );
  }

  /// [column] filling the page, or with [tile], scrolling with the picked
  /// files' tiles under it.
  Widget _pageOf(
    Widget column, {
    required Widget Function(BuildContext context, int index)? tile,
  }) => tile == null
      ? Padding(padding: const EdgeInsets.all(16), child: column)
      : CustomScrollView(
          key: const ValueKey('import-files-page'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(child: column),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList.builder(
                itemCount: _directoryFiles.length,
                itemBuilder: tile,
              ),
            ),
          ],
        );

  /// Says that [heading], such as `## Vocabularies`, is not read as a
  /// Vocabulary section.
  Widget _nearMissBanner(ThemeData theme, String heading) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: theme.colorScheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      'The heading "$heading" is read as lesson '
      'text, not as a list of words: only '
      '## Vocabulary starts a Vocabulary section. '
      'Rename it to ## Vocabulary for its words to '
      'be read.',
      style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
    ),
  );

  /// The parse or import error [message], scrolling when long.
  Widget _errorBox(ThemeData theme, String message) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: theme.colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(8),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: SingleChildScrollView(
        child: SelectableText(
          message,
          style: TextStyle(color: theme.colorScheme.onErrorContainer),
        ),
      ),
    ),
  );

  bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  /// Folder import is for VitePress-compatible folders, so desktop only.
  bool get _supportsFolderImport =>
      YamlImportView.debugSupportsFolderImport ?? _isDesktop;
}

/// What the file button picks, for its tooltip. Pleco is named whatever
/// language is shown, so that someone with no Chinese lessons yet can find
/// it too; *Import from* lists it only for Chinese.
const _pickFilesTooltip =
    'Import Markdown, YAML, or ZIP files, or a Pleco export (Chinese)';
