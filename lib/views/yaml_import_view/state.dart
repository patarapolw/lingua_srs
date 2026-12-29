part of '../yaml_import_view.dart';

/// The state of the import screen its parts share. Each part
/// (`yaml_import_view/<part>.dart`) is a mixin on this class; members one
/// part calls on another are declared here, abstract.
abstract class _YamlImportViewStateBase extends State<YamlImportView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 2,
    vsync: this,
  );

  final TextEditingController _lessonNameController = TextEditingController();

  final TextEditingController _yamlController = TextEditingController();

  String? _errorMessage;

  YamlParseResult? _previewResult;

  /// The text [_previewResult] was parsed from, trimmed. While the editor's
  /// text differs, a parse is due ([_parsePending]) and the preview is the
  /// last one, kept on screen rather than cleared at every keystroke.
  String? _previewText;

  bool _parsePending = false;

  /// The Words tab shows something new since it was last open: a parse
  /// filled or updated it while the Editor tab was shown. A dot on the tab
  /// says so on a phone, where the two are tabs (per screen, not saved).
  bool _wordsUpdated = false;

  /// What the preview's `## Vocabulary` section reads as, and its words the
  /// frontmatter lacks, worked out with the preview rather than on every
  /// rebuild.
  VocabularySectionReading? _sectionReading;

  List<SectionWord> _sectionNewWords = const [];

  /// The saved words [_previewResult]'s words are linked to, by their ids
  /// ([AppProvider.savedWordsAmong]), worked out with the preview: the
  /// Words tab marks the others as new.
  Map<String, VocabItem> _savedWords = const {};

  /// The new words of [_previewResult] that come in with their cloze card
  /// off ([AppProvider.newWordsWithoutCloze]), worked out with the preview.
  Set<String> _withoutCloze = const {};

  /// A heading such as `## Vocabularies` in the parsed text
  /// ([YamlParserService.nearMissVocabularyHeading]).
  String? _nearMissHeading;

  String? _defaultUnitTitle;

  List<MarkdownImportFile> _directoryFiles = [];

  final Set<String> _selectedDirectoryPaths = {};

  bool get _allFilesChecked => _directoryFiles.every(
    (file) => _selectedDirectoryPaths.contains(file.sourceKey),
  );

  void _checkAllFiles() => _selectedDirectoryPaths.addAll(
    _directoryFiles.map((file) => file.sourceKey),
  );

  List<String> _directoryErrors = [];

  int _directorySkipped = 0;

  /// The files [_directorySkipped] counts, named so it's clear why they
  /// were left out (a `README.md` is not a lesson).
  List<String> _directorySkippedPaths = [];

  /// How many cards were left out for having no Cantonese reading
  /// ([MarkdownDirectoryResult.withoutCantonese]).
  int _withoutCantonese = 0;

  int _directoryUnchanged = 0;

  /// Unchanged files of the scanned folder, and how many of them no longer
  /// say what the app does about their words.
  List<LessonFileRef> _unchangedFiles = [];

  int _staleFiles = 0;

  /// Whether importing also writes the app's words back to the files.
  bool _writeBack = false;

  String? _importSourceLabel;

  bool _isParsing = false;

  String? _progressMessage;

  int _progressCurrent = 0;

  int _progressTotal = 0;

  Timer? _parseTimer;

  int _parseGeneration = 0;

  /// Whether the words of the `## Vocabulary` section are being moved into
  /// the frontmatter.
  bool _movingSection = false;

  /// The text is Markdown with no source of words: no `vocabulary:` and no
  /// `## Vocabulary` section ([YamlParserService.needsVocabulary]). Its
  /// banner offers to add one instead of showing a YAML error.
  bool _needsVocabulary = false;

  /// Why the AI could not list the words of [_vocabularyErrorText], the
  /// lesson as it was then, for the banner to say while the text is still that.
  Object? _vocabularyError;
  String? _vocabularyErrorText;

  /// The typed lesson doesn't say or show its language
  /// ([LessonLanguageUnknownException]): the preview asks for it (#296).
  bool _languageUnknown = false;

  /// The language picked in the screen's Language field, a tag (`zh-TW`),
  /// for lessons that don't state theirs. Null until one is picked: the
  /// field then shows the app's language ([_importLanguage]). Per screen,
  /// not saved, and the app's own language stays as it is.
  String? _pickedLanguage;

  /// Reads the picked files or folders again, for when another language is
  /// picked. Null while the editor's text is what would be imported.
  Future<void> Function()? _readSourcesAgain;

  /// The language of lessons that don't state theirs: the one picked, else
  /// the app's. Null when there are no lessons yet and none was picked.
  String? get _importLanguage {
    final picked = _pickedLanguage;
    if (picked != null) return picked;
    final shown = context.read<AppProvider?>()?.activeLanguage;
    return shown == null
        ? null
        : LessonLanguageDialog.languageTag(shown) ?? shown;
  }

  /// What a dictionary did, or could do, about the words without a meaning
  /// of the lessons previewed: one for each language they are in.
  List<_WordFilling> _fillings = const [];

  /// Whether a dictionary is being downloaded: importing waits for it, as it
  /// would leave out the words the download is for.
  bool get _downloading => _downloaded != null;

  /// The bytes downloaded so far, or null when nothing is.
  int? _downloaded;

  bool _downloadCancelled = false;

  // Members one part calls on another, implemented in their parts.
  Future<List<_WordFilling>> _fillingsOf(Iterable<YamlParseResult> parsed);
  Map<String, WordFill> _fillsFor(
    YamlParseResult parsed,
    List<_WordFilling> fillings,
  );
  List<Widget> _fillBanners({required bool canChange});
  (int, int)? _fillPlaceOf(VocabItem vocab);
  Future<void> _changeMeaning(VocabItem vocab);
  bool get _canWriteBack;
  Future<void> _executeImport();
  Widget _noVocabularyBanner(ThemeData theme);
  void _parseCurrentYaml();
  Future<bool> _parseNow();
  Future<void> _pickDirectory();
  Future<void> _pickFiles([ImportFormat? format]);
  void _setLanguage(String language);
  Widget _unknownLanguageBanner(ThemeData theme);
  Widget _vocabularySectionWarning(ThemeData theme, YamlParseResult preview);
  Future<LessonClashChoice> Function(LessonNameClash) _askAboutClash(
    int fileCount,
  );
}
