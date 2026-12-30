part of '../yaml_import_view.dart';

class MarkdownImportFile {
  final String path;
  final String sourceKey;
  final String sourceHash;
  final YamlParseResult preview;

  /// Where the file is on disk, for one found in a picked folder. Null for
  /// a file from a ZIP or one picked or dropped by itself, which cannot be
  /// written back to.
  final String? filePath;

  /// Study progress its words bring from another app (a Pleco export), to
  /// put on their cards once the file is imported.
  final List<ImportedReview> reviews;

  /// Whether the file was made from another app's export (Pleco's), whose
  /// words have their cards set up for what the export gives them
  /// ([AppProvider.applyImportedReviews]).
  final bool fromExport;

  /// Whether the file is a lesson made from a dictionary, whatever the
  /// dictionary: another app's export ([fromExport]) or one the app made
  /// ([PickedMarkdownSource.fromDictionary]). The import screen names its
  /// words without a meaning ([wordsWithoutMeaning]).
  final bool fromDictionary;

  const MarkdownImportFile({
    required this.path,
    required this.sourceKey,
    required this.sourceHash,
    required this.preview,
    this.filePath,
    this.reviews = const [],
    this.fromExport = false,
    bool fromDictionary = false,
  }) : fromDictionary = fromDictionary || fromExport;

  /// This file with [reviews] in place of its own.
  MarkdownImportFile withReviews(List<ImportedReview> reviews) =>
      MarkdownImportFile(
        path: path,
        sourceKey: sourceKey,
        sourceHash: sourceHash,
        preview: preview,
        filePath: filePath,
        reviews: reviews,
        fromExport: fromExport,
        fromDictionary: fromDictionary,
      );

  /// The words of a dictionary's lesson that came without a meaning: the
  /// dictionary had no definition for them (#412).
  List<VocabItem> get wordsWithoutMeaning => fromDictionary
      ? [
          for (final vocab in preview.lesson.vocabularies)
            if (vocab.translation.trim().isEmpty) vocab,
        ]
      : const [];

  LessonFileRef? get fileRef => filePath == null
      ? null
      : LessonFileRef(
          filePath: filePath!,
          path: path,
          sourceKey: sourceKey,
          sourceHash: sourceHash,
        );
}

/// The `.md` files under [root], at any depth. Hidden folders and files and
/// the folders of [MarkdownArchiveService.ignoredFolders] are not looked
/// into: a `node_modules` next to the lessons holds thousands of files, none
/// of them a lesson. [root] itself is looked into whatever its name.
Future<List<String>> markdownFilesUnder(Directory root) async {
  final paths = <String>[];
  await for (final entity in root.list(followLinks: false)) {
    // Already decoded: decoding again throws on a name such as `이다.md`.
    final name = entity.uri.pathSegments.lastWhere(
      (segment) => segment.isNotEmpty,
      orElse: () => '',
    );
    if (MarkdownArchiveService.isIgnoredName(name)) {
      continue;
    }
    if (entity is Directory) {
      paths.addAll(await markdownFilesUnder(entity));
    } else if (entity is File && entity.path.toLowerCase().endsWith('.md')) {
      paths.add(entity.path);
    }
  }
  paths.sort(MarkdownArchiveService.comparePaths);
  return paths;
}

/// A lesson file in a picked folder, as it was when the folder was scanned.
class LessonFileRef {
  final String filePath;

  /// Its path under the picked folder.
  final String path;
  final String sourceKey;
  final String sourceHash;

  const LessonFileRef({
    required this.filePath,
    required this.path,
    required this.sourceKey,
    required this.sourceHash,
  });
}

/// What [writeLessonFiles] did.
class LessonFileWriteResult {
  /// Files written, or with [writeLessonFiles]' `dryRun`, that would be.
  final int files;

  /// Entries changed in and added to those files.
  final int words;
  final List<String> errors;

  const LessonFileWriteResult({
    required this.files,
    required this.words,
    required this.errors,
  });
}

/// Writes the words of the app's lessons into the vocabulary of [files],
/// the lesson files they were imported from: what was edited or added in
/// the app since. Only a file's frontmatter is rewritten; see
/// [LessonFileUpdate].
///
/// A file has to be in step with its lesson: one that was not changed since
/// it was last imported, or one that was just imported. A file edited since
/// the folder was scanned is left alone.
///
/// With [dryRun] nothing is written: the result says how many files differ.
Future<LessonFileWriteResult> writeLessonFiles(
  AppProvider provider,
  List<LessonFileRef> files, {
  bool dryRun = false,
}) async {
  final errors = <String>[];
  final written = <LessonFileUpdate>[];
  final hashes = <String, String>{};
  for (final ref in files) {
    try {
      final file = File(ref.filePath);
      final contents = await file.readAsString();
      if (sha256.convert(utf8.encode(contents)).toString() != ref.sourceHash) {
        continue;
      }
      final info = YamlParserService.lessonFileInfo(
        contents,
        sourcePath: ref.path,
        defaultUnitTitle: _unitTitleForPath(ref.path),
      );
      if (info == null) continue;
      final update = provider.planFileUpdate(contents, info);
      if (update == null) continue;
      if (!dryRun) {
        await file.writeAsString(update.text, flush: true);
        hashes[ref.sourceKey] = sha256
            .convert(utf8.encode(update.text))
            .toString();
      }
      written.add(update);
    } catch (error) {
      if (!dryRun) errors.add(describeImportError(ref.path, error));
    }
  }
  if (!dryRun && written.isNotEmpty) {
    await provider.adoptFileUpdates(written);
    // The files as written are the ones last imported.
    final sources = await StorageService.loadImportedMarkdownSources();
    await StorageService.saveImportedMarkdownSources({...sources, ...hashes});
  }
  return LessonFileWriteResult(
    files: written.length,
    words: written.fold(
      0,
      (total, update) => total + update.changed + update.added,
    ),
    errors: errors,
  );
}

class PickedMarkdownSource {
  final String name;
  final String sourceKey;
  final List<int> bytes;

  /// Whether its lessons were made from a dictionary, to be imported as
  /// every dictionary's are ([MarkdownImportFile.fromDictionary]). Set by
  /// what makes them; a picked file doesn't say, and a Pleco export is known
  /// by its text.
  final bool fromDictionary;

  const PickedMarkdownSource({
    required this.name,
    required this.sourceKey,
    required this.bytes,
    this.fromDictionary = false,
  });
}

class MarkdownDirectoryResult {
  final List<MarkdownImportFile> imports;
  final List<String> errors;
  final int skipped;
  final int unchanged;

  /// The paths of the [skipped] files: Markdown that is not a lesson
  /// ([YamlParserService.isLessonMarkdown]), such as a `README.md`.
  final List<String> skippedPaths;

  /// How many cards of a Pleco export were left out of Cantonese lessons for
  /// having no Cantonese reading.
  final int withoutCantonese;

  /// The lessons the [unchanged] files are, without vocabulary
  /// ([YamlParserService.lessonFileInfo]), so the lessons saved from them can
  /// take their real file paths ([AppProvider.adoptFilePaths]).
  final List<Lesson> unchangedLessons;

  /// The source keys of [unchangedLessons], in the same order, to name the
  /// ones to read again (`reimport`) when their lesson is no longer saved.
  final List<String> unchangedKeys;

  /// The [unchanged] files that are in a picked folder.
  final List<LessonFileRef> unchangedFiles;

  /// The files whose language nothing in them decides
  /// ([LessonLanguageUnknownException]), not read: the import asks for it
  /// once and reads them again with it as their `languages` (#296).
  final List<UnknownLanguageFile> unknownLanguage;

  /// The files of [imports] that don't state their language, by the one
  /// their script shows: the language picked in the import screen is taken
  /// instead when it shares that script ([LanguageSupport.settle]).
  final List<ScriptLanguageFile> scriptLanguage;

  const MarkdownDirectoryResult({
    required this.imports,
    required this.errors,
    required this.skipped,
    required this.unchanged,
    this.skippedPaths = const [],
    this.withoutCantonese = 0,
    this.unchangedLessons = const [],
    this.unchangedKeys = const [],
    this.unchangedFiles = const [],
    this.unknownLanguage = const [],
    this.scriptLanguage = const [],
  });
}

/// A lesson file whose language nothing in it decides: its [path] as shown,
/// its [sourceKey], and the lesson it is without its vocabulary
/// ([YamlParserService.lessonFileInfo]), to find a lesson saved from it.
typedef UnknownLanguageFile = ({String path, String sourceKey, Lesson? file});

/// A lesson file whose [language] only its script shows, with its
/// [sourceKey] and [file] as in [UnknownLanguageFile].
typedef ScriptLanguageFile = ({
  String language,
  String sourceKey,
  Lesson? file,
});

/// A lesson typed into the import screen, parsed, with what its banners
/// need, so none of it is worked out again when the screen rebuilds.
class _TypedPreview {
  final YamlParseResult result;

  /// The lesson's `## Vocabulary` section read as words, and those words the
  /// lesson's frontmatter lacks (all of them without frontmatter).
  final VocabularySectionReading? section;
  final List<SectionWord> newSectionWords;

  /// A heading such as `## Vocabularies` that starts no section.
  final String? nearMissHeading;

  const _TypedPreview({
    required this.result,
    this.section,
    this.newSectionWords = const [],
    this.nearMissHeading,
  });
}

/// Runs [work] in another isolate, so the UI keeps drawing. The web has no
/// isolates to run it in, so there it runs here.
Future<T> _inBackground<T>(T Function() work) =>
    kIsWeb ? Future.sync(work) : Isolate.run(work);

Future<_TypedPreview> _parseLessonInBackground(
  String text,
  String? title,
  String? unitTitle, {
  bool allowMarkdown = true,
  String? language,
  bool languagePicked = true,
  Map<String, WordFill>? fills,
}) => _inBackground(() {
  final result = YamlParserService.parseLessonYaml(
    text,
    defaultTitle: title,
    defaultUnitTitle: unitTitle,
    allowMarkdown: allowMarkdown,
    language: language,
    languagePicked: languagePicked,
    fills: fills,
  );
  final sectionText = result.vocabularySection;
  final section = sectionText == null
      ? null
      : YamlParserService.parseVocabularySection(
          sectionText,
          targetLanguage: result.lesson.targetLanguage,
          takeBare: _bareWordsOf(result),
        );
  return _TypedPreview(
    result: result,
    section: section,
    newSectionWords: section == null
        ? const []
        : result.wordsFromSection
        ? section.words
        : VocabularySectionMove.newWords(result, section.words),
    nearMissHeading: allowMarkdown
        ? YamlParserService.nearMissVocabularyHeading(text)
        : null,
  );
});

/// Which words without a meaning in the `## Vocabulary` section of [parsed]
/// are read as words when the section is moved into the frontmatter. Those a
/// dictionary filled in; or beside a frontmatter, whose lesson leaves the
/// section out, all of them when their language has a dictionary to look
/// them up in once they are moved. Kanji have none.
bool Function(WordToFill word) _bareWordsOf(YamlParseResult parsed) {
  if (parsed.wordsFromSection) {
    final skipped = {for (final word in parsed.skippedWords) word.key};
    return (word) => !skipped.contains(word.key);
  }
  final language = parsed.lesson.targetLanguage;
  final has = LanguageSupport.of(language).wordDictionary(language) != null;
  return (word) => has && !word.isKanji;
}

Future<MarkdownDirectoryResult> _parseMarkdownDirectoryInBackground(
  List<String> paths,
  List<String> directoryPaths,
  Map<String, String> importedSources, {
  Set<String> reimport = const {},
  Map<String, String> languages = const {},
  Map<String, Map<String, WordFill>> fills = const {},
}) => _inBackground(
  () => parseMarkdownFiles(
    paths,
    directoryPaths,
    importedSources,
    reimport: reimport,
    languages: languages,
    fills: fills,
  ),
);

Future<MarkdownDirectoryResult> _parsePickedMarkdownSourcesInBackground(
  List<PickedMarkdownSource> sources,
  Map<String, String> importedSources, {
  Set<String> reimport = const {},
  Map<String, String> languages = const {},
  Map<String, Map<String, WordFill>> fills = const {},
  String? exportLanguage,
  PlecoPlaces plecoPlaces = PlecoPlaces.none,
}) => PerfLog.time(
  'import.read',
  () => _inBackground(
    () => parsePickedMarkdownSources(
      sources,
      importedSources,
      reimport: reimport,
      languages: languages,
      fills: fills,
      exportLanguage: exportLanguage,
      plecoPlaces: plecoPlaces,
    ),
  ),
  always: true,
  detail: (_) => {'files': sources.length},
);

/// The source keys of the unchanged files of [result] that have no saved
/// lesson any more: their lesson was deleted, here or on another device.
/// Reading the files again with these as `reimport` offers them for import
/// (#185).
Set<String> _lessonlessFiles(
  AppProvider provider,
  MarkdownDirectoryResult result,
) => {
  for (var index = 0; index < result.unchangedKeys.length; index++)
    if (!provider.hasLessonForFile(result.unchangedLessons[index]))
      result.unchangedKeys[index],
};

/// Reads Markdown files, ZIP archives and Pleco flashcard exports, as XML or
/// text ([PlecoFlashcards]), that were picked or dropped. A file
/// that has not changed since it was imported is counted, not offered,
/// unless its source key is in [reimport]. [languages] gives the language,
/// by source key, of files that don't say or show their own, and
/// [exportLanguage] the one the import screen shows, which says the region
/// of another app's export. [plecoPlaces] is where the words of Pleco exports
/// imported before are, so that they stay in their lessons. [fills] gives, by source key, what a dictionary
/// has for a file's words without a meaning
/// ([YamlParserService.parseLessonYaml]).
MarkdownDirectoryResult parsePickedMarkdownSources(
  List<PickedMarkdownSource> sources,
  Map<String, String> importedSources, {
  Set<String> reimport = const {},
  Map<String, String> languages = const {},
  Map<String, Map<String, WordFill>> fills = const {},
  String? exportLanguage,
  PlecoPlaces plecoPlaces = PlecoPlaces.none,
}) {
  final unknownLanguage = <UnknownLanguageFile>[];
  final scriptLanguage = <ScriptLanguageFile>[];
  final imports = <MarkdownImportFile>[];
  final errors = <String>[];
  var skipped = 0;
  final skippedPaths = <String>[];
  var withoutCantonese = 0;
  var unchanged = 0;
  final unchangedLessons = <Lesson>[];
  final unchangedKeys = <String>[];

  void parseMarkdown(
    String path,
    String sourceKey,
    String contents, {
    required String? defaultTitle,
    required bool requireLessonMarkdown,
    String? hierarchyPath,
    String? sourcePath,
    String? legacySourceKey,
    String? unitTitle,
    String hashed = '',
    List<ImportedReview> reviews = const [],
    bool fromExport = false,
    bool fromDictionary = false,
  }) {
    // [sourcePath] says only which file it is: its lesson says its folder.
    final file = sourcePath ?? hierarchyPath ?? path;
    final unit = unitTitle ?? _unitTitleForPath(hierarchyPath ?? path);
    try {
      // [hashed] is what else the file brings, such as study progress: when
      // it changes, the file is offered again.
      final sourceHash = sha256
          .convert(utf8.encode(hashed.isEmpty ? contents : '$contents$hashed'))
          .toString();
      if (!reimport.contains(sourceKey) &&
          (importedSources[sourceKey] == sourceHash ||
              (legacySourceKey != null &&
                  importedSources[legacySourceKey] == sourceHash))) {
        unchanged++;
        final lesson = YamlParserService.lessonFileInfo(
          contents,
          sourcePath: file,
          defaultUnitTitle: unit,
        );
        if (lesson != null) {
          unchangedLessons.add(lesson);
          unchangedKeys.add(sourceKey);
        }
        return;
      }
      if (requireLessonMarkdown &&
          !YamlParserService.isLessonMarkdown(contents)) {
        skipped++;
        skippedPaths.add(path);
        return;
      }
      final preview = YamlParserService.parseLessonYaml(
        contents,
        defaultTitle: defaultTitle,
        defaultUnitTitle: unit,
        sourcePath: file,
        language: languages[sourceKey],
        fills: fills[sourceKey],
      );
      if (preview.languageFromScript) {
        scriptLanguage.add((
          language: preview.lesson.targetLanguage,
          sourceKey: sourceKey,
          file: YamlParserService.lessonFileInfo(
            contents,
            sourcePath: file,
            defaultUnitTitle: unit,
          ),
        ));
      }
      imports.add(
        MarkdownImportFile(
          path: path,
          sourceKey: sourceKey,
          sourceHash: sourceHash,
          preview: preview,
          reviews: reviews,
          fromExport: fromExport,
          fromDictionary: fromDictionary,
        ),
      );
    } on LessonLanguageUnknownException {
      unknownLanguage.add((
        path: path,
        sourceKey: sourceKey,
        file: YamlParserService.lessonFileInfo(
          contents,
          sourcePath: file,
          defaultUnitTitle: unit,
        ),
      ));
    } catch (error) {
      errors.add(describeImportError(path, error));
    }
  }

  void addExport(
    PickedMarkdownSource source,
    List<PlecoLessonFile> files,
    String Function(String path) keyOf,
  ) {
    for (final file in files) {
      parseMarkdown(
        '${source.name}/${file.path}',
        keyOf(file.path),
        file.contents,
        defaultTitle: null,
        requireLessonMarkdown: true,
        hierarchyPath: file.path,
        unitTitle: joinHierarchyPath(file.folders),
        hashed: '${PlecoFlashcards.importVersion}${file.reviewsDigest}',
        reviews: file.reviews,
        fromExport: true,
      );
    }
  }

  for (final source in sources) {
    try {
      if (source.name.toLowerCase().endsWith('.zip')) {
        for (final file in MarkdownArchiveService.readMarkdownFiles(
          source.bytes,
        )) {
          if (file.error != null) {
            errors.add('${source.name}/${file.path}: ${file.error}');
            continue;
          }
          parseMarkdown(
            '${source.name}/${file.path}',
            zipEntrySourceKey(file.path),
            file.contents,
            defaultTitle: null,
            requireLessonMarkdown: true,
            hierarchyPath: file.path,
            // Saved before ZIP entries were keyed by their path alone.
            legacySourceKey: markdownSourceKey(
              '${source.sourceKey}!/${file.path}',
            ),
            fromDictionary: source.fromDictionary,
          );
        }
      } else if (source.name.toLowerCase().endsWith('.xml')) {
        final text = utf8.decode(source.bytes);
        if (!PlecoFlashcards.isExport(text)) {
          throw const FormatException(
            'Only Pleco flashcard exports can be imported from XML.',
          );
        }
        addExport(
          source,
          PlecoFlashcards.read(
            text,
            language: exportLanguage,
            onLeftOut: (count) => withoutCantonese += count,
            places: plecoPlaces,
          ),
          plecoSourceKey,
        );
      } else if (source.name.toLowerCase().endsWith('.txt') &&
          PlecoText.isExport(_decodedText(source.bytes))) {
        addExport(
          source,
          PlecoFlashcards.readText(
            utf8.decode(source.bytes),
            language: exportLanguage,
            onLeftOut: (count) => withoutCantonese += count,
            places: plecoPlaces,
          ),
          plecoTextSourceKey,
        );
      } else {
        final pathParts = source.name.split(RegExp(r'[/\\]'));
        final filename = pathParts.last;
        parseMarkdown(
          filename,
          markdownSourceKey(source.sourceKey),
          utf8.decode(source.bytes),
          defaultTitle: null,
          requireLessonMarkdown: filename.toLowerCase().endsWith('.md'),
          // A dictionary's lessons of other tags have the same names, and
          // only their folders tell them apart.
          sourcePath: source.fromDictionary ? source.name : null,
          fromDictionary: source.fromDictionary,
        );
      }
    } catch (error) {
      errors.add('${source.name}: $error');
    }
  }

  return MarkdownDirectoryResult(
    imports: imports,
    errors: errors,
    skipped: skipped,
    skippedPaths: skippedPaths,
    withoutCantonese: withoutCantonese,
    unchanged: unchanged,
    unchangedLessons: unchangedLessons,
    unchangedKeys: unchangedKeys,
    unknownLanguage: unknownLanguage,
    scriptLanguage: scriptLanguage,
  );
}

/// Reads the Markdown files at [paths], found under [directoryPaths]. A file
/// that has not changed since it was imported is counted, not offered,
/// unless its source key is in [reimport]. [languages] gives the language,
/// by source key, of files that don't say or show their own, and [fills] what
/// a dictionary has for their words, as in [parsePickedMarkdownSources].
MarkdownDirectoryResult parseMarkdownFiles(
  List<String> paths,
  List<String> directoryPaths,
  Map<String, String> importedSources, {
  Set<String> reimport = const {},
  Map<String, String> languages = const {},
  Map<String, Map<String, WordFill>> fills = const {},
}) {
  final unknownLanguage = <UnknownLanguageFile>[];
  final scriptLanguage = <ScriptLanguageFile>[];
  final imports = <MarkdownImportFile>[];
  final errors = <String>[];
  var skipped = 0;
  final skippedPaths = <String>[];
  var unchanged = 0;
  final unchangedLessons = <Lesson>[];
  final unchangedFiles = <LessonFileRef>[];
  final unchangedKeys = <String>[];
  final normalizedDirectories =
      directoryPaths.map((path) => path.replaceAll('\\', '/')).toList()
        ..sort((first, second) => first.length.compareTo(second.length));

  for (final path in paths) {
    final normalizedPath = path.replaceAll('\\', '/');
    final comparisonPath = Platform.isWindows
        ? normalizedPath.toLowerCase()
        : normalizedPath;
    final matchingRoot = normalizedDirectories.firstWhere((directory) {
      final comparisonDirectory = Platform.isWindows
          ? directory.toLowerCase()
          : directory;
      return comparisonPath.startsWith(
        comparisonDirectory.endsWith('/')
            ? comparisonDirectory
            : '$comparisonDirectory/',
      );
    }, orElse: () => normalizedDirectories.first);
    final relativePath = normalizedPath
        .substring(matchingRoot.length)
        .replaceFirst(RegExp(r'^/+'), '');
    var contents = '';
    try {
      contents = File(path).readAsStringSync();
      final sourceHash = sha256.convert(utf8.encode(contents)).toString();
      if (!reimport.contains(markdownSourceKey(path)) &&
          importedSources[markdownSourceKey(path)] == sourceHash) {
        unchanged++;
        final lesson = YamlParserService.lessonFileInfo(
          contents,
          sourcePath: relativePath,
          defaultUnitTitle: _unitTitleForPath(relativePath),
        );
        if (lesson != null) {
          unchangedLessons.add(lesson);
          unchangedKeys.add(markdownSourceKey(path));
          unchangedFiles.add(
            LessonFileRef(
              filePath: path,
              path: relativePath,
              sourceKey: markdownSourceKey(path),
              sourceHash: sourceHash,
            ),
          );
        }
        continue;
      }
      if (!YamlParserService.isLessonMarkdown(contents)) {
        skipped++;
        skippedPaths.add(relativePath);
        continue;
      }
      final preview = YamlParserService.parseLessonYaml(
        contents,
        defaultUnitTitle: _unitTitleForPath(relativePath),
        sourcePath: relativePath,
        language: languages[markdownSourceKey(path)],
        fills: fills[markdownSourceKey(path)],
      );
      if (preview.languageFromScript) {
        scriptLanguage.add((
          language: preview.lesson.targetLanguage,
          sourceKey: markdownSourceKey(path),
          file: YamlParserService.lessonFileInfo(
            contents,
            sourcePath: relativePath,
            defaultUnitTitle: _unitTitleForPath(relativePath),
          ),
        ));
      }
      imports.add(
        MarkdownImportFile(
          path: relativePath,
          sourceKey: markdownSourceKey(path),
          sourceHash: sourceHash,
          preview: preview,
          filePath: path,
        ),
      );
    } on LessonLanguageUnknownException {
      unknownLanguage.add((
        path: relativePath,
        sourceKey: markdownSourceKey(path),
        file: YamlParserService.lessonFileInfo(
          contents,
          sourcePath: relativePath,
          defaultUnitTitle: _unitTitleForPath(relativePath),
        ),
      ));
    } catch (error) {
      errors.add(describeImportError(relativePath, error));
    }
  }
  return MarkdownDirectoryResult(
    imports: imports,
    errors: errors,
    skipped: skipped,
    skippedPaths: skippedPaths,
    unchanged: unchanged,
    unchangedLessons: unchangedLessons,
    unchangedKeys: unchangedKeys,
    unchangedFiles: unchangedFiles,
    unknownLanguage: unknownLanguage,
    scriptLanguage: scriptLanguage,
  );
}

MarkdownDirectoryResult _combineMarkdownDirectoryResults(
  List<MarkdownDirectoryResult> results,
) => MarkdownDirectoryResult(
  imports: results.expand((result) => result.imports).toList(),
  errors: results.expand((result) => result.errors).toList(),
  skipped: results.fold(0, (total, result) => total + result.skipped),
  skippedPaths: [for (final result in results) ...result.skippedPaths],
  withoutCantonese: results.fold(
    0,
    (total, result) => total + result.withoutCantonese,
  ),
  unchanged: results.fold(0, (total, result) => total + result.unchanged),
  unchangedLessons: [for (final result in results) ...result.unchangedLessons],
  unchangedKeys: [for (final result in results) ...result.unchangedKeys],
  unchangedFiles: [for (final result in results) ...result.unchangedFiles],
  unknownLanguage: [for (final result in results) ...result.unknownLanguage],
  scriptLanguage: [for (final result in results) ...result.scriptLanguage],
);

/// The key a ZIP entry's fingerprint is saved under, to skip it when it is
/// imported again unchanged: its path inside the ZIP alone. The ZIP's own
/// location is no use, since a picker can copy it somewhere new every time
/// (Android does) and a downloaded copy can be renamed (`course (1).zip`).
/// Two ZIPs with an entry at the same path share a key, which is safe: an
/// entry is only skipped when its contents are the same, and the same path
/// is the same lesson.
String zipEntrySourceKey(String path) => 'zip:${path.replaceAll('\\', '/')}';

/// The key a lesson made from a Pleco export is remembered by, like
/// [zipEntrySourceKey]: its path (`Pleco/HSK 3.0 (2026)/Level 1.md`), so a
/// later export of the same cards is skipped where nothing changed.
String plecoSourceKey(String path) => 'pleco:$path';

/// [plecoSourceKey] for a Pleco text export, whose lessons are the same but
/// for what the format leaves out: kept apart, so that importing one format
/// doesn't offer the other again.
String plecoTextSourceKey(String path) => 'pleco-text:$path';

/// The key a folder file's import is remembered by: its path with `/`
/// between folders, and lowercase on Windows, where names ignore case.
String markdownSourceKey(String path) {
  final normalizedPath = path.replaceAll('\\', '/');
  return !kIsWeb && Platform.isWindows
      ? normalizedPath.toLowerCase()
      : normalizedPath;
}

String? _unitTitleForPath(String relativePath) {
  final pathParts = relativePath.split('/');
  if (pathParts.length < 2) return null;
  return joinHierarchyPath(
    pathParts.take(pathParts.length - 1).map((part) {
      final unitMatch = RegExp(
        r'^unit[-_ ](\d+)$',
        caseSensitive: false,
      ).firstMatch(part);
      if (unitMatch != null) return 'Unit ${unitMatch.group(1)}';
      final words = part
          .replaceAll(RegExp(r'[-_]'), ' ')
          .split(' ')
          .where((word) => word.isNotEmpty)
          .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
      return words.join(' ');
    }),
  );
}

/// How many sentences of one file are quoted in its error line.
const _sentencesShownPerFile = 5;

/// The marker [describeImportErrors] looks for to add the how-to-fix hint.
const _noEmphasisMarker = 'no **emphasis**';

/// One line (or, for example sentences without `**`, a few) saying why the
/// file at [path] could not be imported. [path] is what the person knows the
/// file by: a name inside a zip (`lessons.zip/unit1/a.md`) or the path under
/// the chosen folder.
String describeImportError(String path, Object error) {
  if (error is MissingEmphasisException) {
    final count = error.sentences.length;
    return [
      '$path: $count example '
          '${count == 1 ? 'sentence has' : 'sentences have'} '
          '$_noEmphasisMarker',
      for (final missing in error.sentences.take(_sentencesShownPerFile))
        '    ${missing.word}: ${missing.sentence}',
      if (count > _sentencesShownPerFile)
        '    …and ${count - _sentencesShownPerFile} more',
    ].join('\n');
  }
  return '$path: $error';
}

/// Every error of an import under [headline], once, with how to fix example
/// sentences that lack `**`.
String describeImportErrors(String headline, List<String> errors) {
  final hint = errors.any((error) => error.contains(_noEmphasisMarker))
      ? '\nWrap the word being studied in ** **, for example: '
            '저는 **배**를 먹어요.'
      : '';
  return '$headline\n${errors.join('\n')}$hint';
}

/// What the import screen says about the words of [files] that came from a
/// dictionary without a meaning ([MarkdownImportFile.wordsWithoutMeaning]),
/// each named once, with its reading: they are imported for the meaning to
/// be filled in later (#412). Null when there are none.
String? wordsWithoutMeaningNote(Iterable<MarkdownImportFile> files) {
  final words = <String, VocabItem>{};
  for (final file in files) {
    for (final vocab in file.wordsWithoutMeaning) {
      words.putIfAbsent(vocab.id, () => vocab);
    }
  }
  if (words.isEmpty) return null;
  final names = [
    for (final vocab in words.values)
      [vocab.targetWord, if (vocab.reading.isNotEmpty) vocab.reading].join(' '),
  ].join(', ');
  final count = words.length == 1 ? '1 word has' : '${words.length} words have';
  return '$count no meaning in the dictionary: $names. They are imported '
      'without one, for you to fill in later.';
}

/// [misplacedKanjiReadingsWarning] for the words of all of [files].
String? misplacedKanjiReadingsNote(Iterable<MarkdownImportFile> files) =>
    misplacedKanjiReadingsWarning([
      for (final file in files) ...file.preview.lesson.vocabularies,
    ]);

/// The ids of the words of [files] made from another app's export
/// ([MarkdownImportFile.fromExport]), whose cards the import sets up for
/// what the export gives them ([AppProvider.applyImportedReviews]).
List<String> exportedWordIds(Iterable<MarkdownImportFile> files) => [
  for (final file in files)
    if (file.fromExport)
      for (final vocab in file.preview.lesson.vocabularies) vocab.id,
];

/// Gives the words of [imports] that came from another app's export the ids
/// they were saved with, from its other format
/// ([AppProvider.matchExportedWords]), and their reviews with them.
void matchExportedWords(
  AppProvider provider,
  List<MarkdownImportFile> imports,
) {
  final ids = provider.matchExportedWords([
    for (final file in imports)
      if (file.fromExport) file.preview,
  ]);
  if (ids.isEmpty) return;
  for (final (index, file) in imports.indexed) {
    if (file.reviews.isEmpty) continue;
    imports[index] = file.withReviews([
      for (final review in file.reviews)
        if (ids[review.vocabId] case final id?) review.forWord(id) else review,
    ]);
  }
}

/// The text of [bytes], a `.txt` file, or a [FormatException] that says what
/// to do when it isn't UTF-8: Pleco exports other encodings too.
String _decodedText(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const FormatException(
      'The file is not UTF-8 text. Save or export it again as UTF-8 (in '
      'Pleco, under Text encoding).',
    );
  }
}
