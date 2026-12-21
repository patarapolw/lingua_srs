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

  /// A heading such as `## Vocabularies` in the parsed text
  /// ([YamlParserService.nearMissVocabularyHeading]).
  String? _nearMissHeading;

  String? _defaultUnitTitle;

  List<MarkdownImportFile> _directoryFiles = [];

  final Set<String> _selectedDirectoryPaths = {};

  List<String> _directoryErrors = [];

  int _directorySkipped = 0;

  /// The files [_directorySkipped] counts, named so it's clear why they
  /// were left out (a `README.md` is not a lesson).
  List<String> _directorySkippedPaths = [];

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

  /// The typed lesson doesn't say or show its language
  /// ([LessonLanguageUnknownException]): the preview asks for it (#296).
  bool _languageUnknown = false;

  /// The language chosen for typed lessons that don't say or show theirs,
  /// kept while the text is edited.
  String? _chosenLanguage;

  // Members one part calls on another, implemented in their parts.
  bool get _canWriteBack;
  Future<void> _executeImport();
  Widget _noVocabularyBanner(ThemeData theme);
  void _parseCurrentYaml();
  Future<bool> _parseNow();
  Future<void> _pickDirectory();
  Future<void> _pickFiles();
  Widget _unknownLanguageBanner(ThemeData theme);
  Widget _vocabularySectionWarning(ThemeData theme, YamlParseResult preview);
  Future<LessonClashChoice> Function(LessonNameClash) _askAboutClash(
    int fileCount,
  );
}
