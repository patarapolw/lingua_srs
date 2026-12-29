part of '../yaml_import_view.dart';

/// Lessons without words: adding them by rule or by AI, moving a Vocabulary section, the lesson's language.
mixin _VocabularyArea on _YamlImportViewStateBase {
  /// Gives Markdown with no source of words a `vocabulary:` (and a
  /// `target:`), so it can be imported. With [useAi], an AI first lists the
  /// words the lesson's text teaches, each with a note saying it was
  /// suggested by AI. If that fails, the lesson stays as it was, and the
  /// banner says why and offers to try again.
  Future<void> _addVocabulary({required bool useAi}) async {
    if (_movingSection) return;
    final text = _yamlController.text;
    final messenger = ScaffoldMessenger.of(context);
    final provider = useAi ? context.read<AppProvider>() : null;
    // Text that doesn't say or show its language gets the one chosen for it
    // (#296), asked for here if none was chosen yet.
    String updated;
    try {
      updated = VocabularySectionMove.addVocabularyKey(
        text,
        language: _importLanguage,
        languagePicked: _pickedLanguage != null,
      );
    } on LessonLanguageUnknownException {
      final language = await askLessonLanguage(context);
      if (language == null || !mounted) return;
      setState(() => _pickedLanguage = language);
      updated = VocabularySectionMove.addVocabularyKey(
        text,
        language: language,
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not add a vocabulary: $error')),
      );
      return;
    }
    setState(() {
      _movingSection = true;
      _vocabularyError = null;
    });
    try {
      var message =
          'Added an empty vocabulary: to the lesson, so it can be imported. '
          'Add words later in View Vocabulary.';
      if (provider != null) {
        try {
          final lesson = YamlParserService.parseLessonYaml(updated).lesson;
          final reading = await provider.generateLessonVocabulary(text, lesson);
          final move = VocabularySectionMove.apply(updated, reading);
          updated = move.text;
          message =
              'Added ${move.added == 1 ? '1 word' : '${move.added} words'} '
              'suggested by AI. Check them in the preview before importing.';
        } catch (error) {
          if (mounted) {
            setState(() {
              _vocabularyError = error;
              _vocabularyErrorText = _yamlController.text;
            });
          }
          return;
        }
      }
      if (!mounted) return;
      if (_yamlController.text != text) {
        throw const FormatException('The lesson was edited meanwhile.');
      }
      _yamlController.text = updated;
      _parseCurrentYaml();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not add a vocabulary: $error')),
      );
    } finally {
      if (mounted) setState(() => _movingSection = false);
    }
  }

  /// Asks for the language of a typed lesson that doesn't say or show it.
  Future<void> _chooseLanguage() async {
    final language = await askLessonLanguage(context);
    if (language == null || !mounted) return;
    _setLanguage(language);
  }

  /// Takes [language] for lessons that don't state theirs, and reads what is
  /// typed or picked again with it.
  @override
  void _setLanguage(String language) {
    if (language == _pickedLanguage) return;
    setState(() => _pickedLanguage = language);
    final readAgain = _readSourcesAgain;
    if (readAgain != null) {
      unawaited(readAgain());
    } else {
      _parseCurrentYaml();
    }
  }

  /// Says that the typed lesson doesn't say or show its language, with a
  /// button to choose it (#296).
  @override
  Widget _unknownLanguageBanner(ThemeData theme) => Container(
    key: const ValueKey('unknown-language-banner'),
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: theme.colorScheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "This lesson doesn't say its language, and its words don't show "
          'it. Choose the language, or add target: to the frontmatter '
          '(for example target: es).',
          style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: _chooseLanguage,
          icon: const Icon(Icons.translate, size: 18),
          label: const Text('Choose language'),
        ),
      ],
    ),
  );

  /// Opens the AI settings over the lesson being typed, for a new key.
  Future<void> _enterApiKey() async {
    await AiSettingsDialog.show(context);
    if (!mounted) return;
    setState(() {
      if (context.read<AppProvider>().canUseAi) _vocabularyError = null;
    });
  }

  /// Says that the Markdown has no words for the app to study yet, with
  /// buttons to have an AI list them, or to import the lesson without words.
  @override
  Widget _noVocabularyBanner(ThemeData theme) {
    final canUseAi = context.read<AppProvider?>()?.canUseAi ?? false;
    final error = _yamlController.text == _vocabularyErrorText
        ? _vocabularyError
        : null;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This lesson has no words to study yet: no ## Vocabulary list, '
            'and no vocabulary: in YAML frontmatter. '
            '${canUseAi ? 'An AI can list the words its text teaches, or ' : ''}'
            '${canUseAi ? 'you' : 'You'} can continue without words and '
            'add them later in View Vocabulary.',
            style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              'Could not list the words with AI: $error',
              style: TextStyle(
                color: theme.colorScheme.onTertiaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canUseAi)
                FilledButton.tonalIcon(
                  onPressed: _movingSection
                      ? null
                      : () => _addVocabulary(useAi: true),
                  icon: _movingSection
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          error == null ? Icons.auto_awesome : Icons.refresh,
                          size: 18,
                        ),
                  label: Text(
                    error == null
                        ? 'Generate vocabulary list with AI'
                        : 'Retry',
                  ),
                )
              else if (isRejectedKey(error))
                FilledButton.tonalIcon(
                  onPressed: _movingSection ? null : _enterApiKey,
                  icon: const Icon(Icons.key, size: 18),
                  label: const Text(EnterApiKeyButton.label),
                ),
              OutlinedButton(
                onPressed: _movingSection
                    ? null
                    : () => _addVocabulary(useAi: false),
                child: const Text('Continue without words'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Moves the words of the lesson's `## Vocabulary` section, which import
  /// leaves out, into its frontmatter, read by an AI when [useAi].
  Future<void> _moveVocabularySection({required bool useAi}) async {
    if (_movingSection || !await _parseNow()) return;
    if (!mounted) return;
    final preview = _previewResult;
    final section = preview?.vocabularySection;
    if (preview == null || section == null) return;
    final text = _yamlController.text;
    final messenger = ScaffoldMessenger.of(context);
    final provider = useAi ? context.read<AppProvider>() : null;
    setState(() => _movingSection = true);
    try {
      final reading = provider != null
          ? await provider.readVocabularySection(section, preview.lesson)
          : YamlParserService.parseVocabularySection(
              section,
              targetLanguage: preview.lesson.targetLanguage,
              takeBare: _bareWordsOf(preview),
            );
      final move = VocabularySectionMove.apply(
        text,
        reading,
        language: preview.lesson.targetLanguage,
      );
      if (!mounted) return;
      if (_yamlController.text != text) {
        throw const FormatException('The lesson was edited meanwhile.');
      }
      _yamlController.text = move.text;
      _parseCurrentYaml();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${move.added == 1 ? '1 word' : '${move.added} words'} moved '
            'into the frontmatter'
            '${move.skipped == 0 ? '' : ' (${move.skipped} already there)'}'
            '; the ## Vocabulary section was removed'
            '${reading.notes.trim().isEmpty ? '' : ', and its other text kept '
                      'under ${VocabularySectionMove.notesHeading}'}.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          aiErrorSnackBar(context, 'Could not move the words: ', error),
        );
      }
    } finally {
      if (mounted) setState(() => _movingSection = false);
    }
  }

  /// Says that the `## Vocabulary` section of the lesson in the editor will
  /// be removed on import, with buttons to move its words into the
  /// frontmatter first.
  @override
  Widget _vocabularySectionWarning(ThemeData theme, YamlParseResult preview) {
    // Read with the preview, in the background: not again on every rebuild.
    final parsed = _sectionReading ?? const VocabularySectionReading(words: []);
    final newWords = _sectionNewWords;
    final examples = parsed.words.fold<int>(
      0,
      (sum, word) => sum + word.examples.length,
    );
    final canUseAi = context.read<AppProvider?>()?.canUseAi ?? false;
    String count(int n, String one, String many) => n == 1 ? one : many;
    final details = [
      if (newWords.isNotEmpty)
        count(
          newWords.length,
          '1 word in it is not in the frontmatter.',
          '${newWords.length} words in it are not in the frontmatter.',
        )
      else if (parsed.words.isNotEmpty)
        'Its words are all in the frontmatter already.',
      if (newWords.isNotEmpty && examples > 0)
        count(
          examples,
          'Its words have 1 example sentence.',
          'Its words have $examples example sentences.',
        ),
      if (parsed.notes.isNotEmpty)
        'Its other text will be kept under '
            '${VocabularySectionMove.notesHeading}.',
      if (parsed.unread.isNotEmpty)
        count(
          parsed.unread.length,
          '1 line could not be read as a word${canUseAi ? '; an AI can read it' : ''}.',
          '${parsed.unread.length} lines could not be read as words'
              '${canUseAi ? '; an AI can read them' : ''}.',
        ),
    ];
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            preview.wordsFromSection
                ? 'This Markdown has no frontmatter, so its words are read '
                      'from its ## Vocabulary section, which is left out of '
                      'the lesson\'s text. The language is taken to be '
                      '${preview.lesson.targetLanguage}; move the words into '
                      'a frontmatter to change it with target:, or to edit '
                      'them as YAML. ${details.join(' ')}'
                : 'The ## Vocabulary section will be removed on import. The '
                      'app reads a lesson\'s words from its frontmatter, and '
                      'lists them under View Vocabulary. ${details.join(' ')}',
            style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: _movingSection
                    ? null
                    : () => _moveVocabularySection(useAi: false),
                child: Text(
                  newWords.isEmpty
                      ? 'Remove section'
                      : 'Move words to frontmatter',
                ),
              ),
              if (canUseAi)
                OutlinedButton.icon(
                  onPressed: _movingSection
                      ? null
                      : () => _moveVocabularySection(useAi: true),
                  icon: _movingSection
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Move with AI'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
