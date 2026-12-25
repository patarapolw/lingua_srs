part of '../yaml_import_view.dart';

/// Parsing the text in the editor into the preview, in the background.
mixin _PreviewArea on _YamlImportViewStateBase {
  @override
  void _parseCurrentYaml() {
    _parseTimer?.cancel();
    _readSourcesAgain = null;
    final generation = ++_parseGeneration;
    final text = _yamlController.text.trim();
    // Typing over a scanned folder's results clears them: show that now.
    final hadFiles = _directoryFiles.isNotEmpty || _staleFiles > 0;
    if (_directoryFiles.isNotEmpty) {
      _directoryFiles = [];
      _importSourceLabel = null;
      _selectedDirectoryPaths.clear();
      _directoryErrors = [];
      _directorySkipped = 0;
      _directorySkippedPaths = [];
      _withoutCantonese = 0;
      _directoryUnchanged = 0;
    }
    _unchangedFiles = [];
    _staleFiles = 0;
    if (text.isEmpty) {
      setState(() {
        _errorMessage = null;
        _needsVocabulary = false;
        _languageUnknown = false;
        _previewResult = null;
        _previewText = null;
        _parsePending = false;
        _sectionReading = null;
        _sectionNewWords = const [];
        _nearMissHeading = null;
        _progressMessage = null;
        _fillings = const [];
      });
      return;
    }

    final nameParts = _lessonNameParts(_lessonNameController.text);
    final unitTitle = nameParts.unitTitle ?? _defaultUnitTitle;
    // While someone types, the last preview stays as it is until the text
    // has been still for a moment. Nothing on screen changes per keystroke:
    // Import stays enabled, and parses the text first if it is out of date
    // ([_parseNow]). Cleared folder results are the one thing to show now.
    _parsePending = true;
    if (hadFiles) setState(() => _fillings = const []);
    _parseTimer = Timer(
      const Duration(milliseconds: 300),
      () => _runParse(generation, text, nameParts.title, unitTitle),
    );
  }

  /// Parses [text] in the background and shows the result, unless a newer
  /// parse ([generation]) has started meanwhile.
  Future<void> _runParse(
    int generation,
    String text,
    String? title,
    String? unitTitle,
  ) async {
    try {
      Future<_TypedPreview> parse([Map<String, WordFill>? fills]) =>
          _parseLessonInBackground(
            text,
            title,
            unitTitle,
            allowMarkdown: !widget.vocabularyOnly,
            language: _importLanguage,
            languagePicked: _pickedLanguage != null,
            fills: fills,
          );
      var parsed = await parse();
      if (!mounted || generation != _parseGeneration) return;
      var fillings = const <_WordFilling>[];
      if (parsed.result.wordsToFill.isNotEmpty) {
        fillings = await _fillingsOf([parsed.result]);
        if (!mounted || generation != _parseGeneration) return;
        parsed = await parse(_fillsFor(parsed.result, fillings));
        if (!mounted || generation != _parseGeneration) return;
      }
      final provider = context.read<AppProvider?>();
      final savedWords =
          provider?.savedWordsAmong(parsed.result.lesson.vocabularies) ??
          const <String, VocabItem>{};
      final withoutCloze =
          provider?.newWordsWithoutCloze(
            parsed.result,
            saved: {...savedWords.keys},
          ) ??
          const <String>{};
      setState(() {
        _markWordsUpdated();
        _fillings = fillings;
        _savedWords = savedWords;
        _withoutCloze = withoutCloze;
        _errorMessage = null;
        _needsVocabulary = false;
        _languageUnknown = false;
        _previewResult = parsed.result;
        _previewText = text;
        _parsePending = false;
        _sectionReading = parsed.section;
        _sectionNewWords = parsed.newSectionWords;
        _nearMissHeading = parsed.nearMissHeading;
        _progressMessage = null;
      });
    } catch (error) {
      if (!mounted || generation != _parseGeneration) return;
      // Markdown with no words is not a YAML mistake: offer to add a
      // vocabulary instead of the parser's error.
      final needsVocabulary =
          !widget.vocabularyOnly && YamlParserService.needsVocabulary(text);
      final languageUnknown =
          !needsVocabulary && error is LessonLanguageUnknownException;
      setState(() {
        _markWordsUpdated();
        _fillings = const [];
        _needsVocabulary = needsVocabulary;
        _languageUnknown = languageUnknown;
        _errorMessage = needsVocabulary || languageUnknown
            ? null
            : widget.vocabularyOnly
            ? 'YAML Parse Error: $error'
            : 'YAML / Markdown Parse Error: $error';
        _previewResult = null;
        _previewText = null;
        _parsePending = false;
        _sectionReading = null;
        _sectionNewWords = const [];
        _nearMissHeading = YamlParserService.nearMissVocabularyHeading(text);
        _progressMessage = null;
      });
    }
  }

  /// Notes that the Words tab changed, unless it is the tab shown, or
  /// the window is wide enough to show the words beside the editor.
  void _markWordsUpdated() {
    if (_tabController.index != 1 && MediaQuery.sizeOf(context).width < 700) {
      _wordsUpdated = true;
    }
  }

  /// Parses the editor's text now, instead of when typing pauses, so an
  /// action on the preview uses the text as it is. True when the preview is
  /// then the current text's; false when it failed to parse, whose error is
  /// shown instead.
  @override
  Future<bool> _parseNow() async {
    if (_previewIsCurrent) return true;
    _parseTimer?.cancel();
    final generation = ++_parseGeneration;
    final text = _yamlController.text.trim();
    if (text.isEmpty) return false;
    final nameParts = _lessonNameParts(_lessonNameController.text);
    await _runParse(
      generation,
      text,
      nameParts.title,
      nameParts.unitTitle ?? _defaultUnitTitle,
    );
    return mounted && _previewIsCurrent;
  }

  /// Whether [_previewResult] is the parse of the editor's current text.
  bool get _previewIsCurrent =>
      !_parsePending &&
      _previewResult != null &&
      _previewText == _yamlController.text.trim();
}

({String? title, String? unitTitle}) _lessonNameParts(String value) {
  final parts = splitHierarchyPath(value);
  if (parts.isEmpty) return (title: null, unitTitle: null);
  if (parts.length == 1) return (title: parts.single, unitTitle: null);
  return (
    title: parts.last,
    unitTitle: joinHierarchyPath(parts.take(parts.length - 1)),
  );
}
