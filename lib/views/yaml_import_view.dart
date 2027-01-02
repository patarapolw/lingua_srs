/// File/folder import, editor, validator & preview.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import '../languages/pleco/pleco_flashcards.dart';
import '../languages/pleco/pleco_places.dart';
import '../languages/pleco/pleco_text.dart';
import '../languages/language_support.dart';
import '../models/lesson.dart';
import '../models/vocab_item.dart';
import '../providers/app_provider.dart';
import '../services/search/vocab_pool_search.dart';
import '../services/ai/lesson_ai_prompt.dart';
import '../services/dictionary/dictionary_store.dart';
import '../services/dictionary/tag_dictionary.dart';
import '../services/dictionary/word_fill.dart';
import '../services/lesson/lesson_file_update.dart';
import '../services/lesson/markdown_archive_service.dart';
import '../services/storage/storage_service.dart';
import '../services/study/imported_review.dart';
import '../services/lesson/vocabulary_section_move.dart';
import '../services/perf_log.dart';
import '../services/yaml_parser_service.dart';
import '../widgets/lesson/lesson_writing_help.dart';
import '../widgets/lesson/dictionary_fill_banner.dart';
import '../widgets/lesson/import_language_row.dart';
import '../widgets/lesson/import_preview_list.dart';
import '../widgets/lesson/lesson_clash_dialog.dart';
import '../widgets/lesson/lesson_language_dialog.dart';
import '../widgets/lesson/word_fill_picker.dart';
import '../widgets/markdown/markdown_editor.dart';
import '../widgets/markdown/markdown_text_field.dart';
import '../widgets/unsaved_changes_scope.dart';
import 'ai/ai_error_notice.dart';
import 'ai/ai_settings_dialog.dart';
import 'vocab/vocab_merge_dialogs.dart';

part 'yaml_import_view/state.dart';
part 'yaml_import_view/dictionary.dart';
part 'yaml_import_view/preview.dart';
part 'yaml_import_view/vocabulary.dart';
part 'yaml_import_view/sources.dart';
part 'yaml_import_view/import.dart';
part 'yaml_import_view/screen.dart';
part 'yaml_import_view/files.dart';

class YamlImportView extends StatefulWidget {
  /// Overrides the platform check for folder import in tests.
  @visibleForTesting
  static bool? debugSupportsFolderImport;

  /// Prefills the lesson name. Using an existing lesson's name adds the YAML's
  /// vocabulary to that lesson.
  final String? initialLessonName;
  final String? initialYaml;

  /// Parses [initialYaml] as soon as the screen opens, so its preview (or its
  /// errors) shows before anything is edited. For YAML that is meant to be
  /// imported as it is, such as vocabulary an AI chat suggested.
  final bool previewInitialYaml;

  /// Only adds vocabulary to the lesson named [initialLessonName]: the input
  /// must be plain vocabulary YAML, not Markdown, which would replace the
  /// lesson's text. The lesson name is fixed, and files and folders cannot be
  /// imported.
  final bool vocabularyOnly;

  /// The vocabulary was suggested by an AI: on import, every word and every
  /// new example sentence gets a note saying so
  /// ([LessonAiPrompt.addAiNotes]).
  final bool aiSuggested;

  const YamlImportView({
    super.key,
    this.initialLessonName,
    this.initialYaml,
    this.previewInitialYaml = false,
    this.vocabularyOnly = false,
    this.aiSuggested = false,
  });

  @override
  State<YamlImportView> createState() => _YamlImportViewState();
}

class _YamlImportViewState extends _YamlImportViewStateBase
    with
        _DictionaryArea,
        _PreviewArea,
        _VocabularyArea,
        _SourcesArea,
        _ImportArea,
        _ScreenArea {
  @override
  void initState() {
    super.initState();
    _lessonNameController.text = widget.initialLessonName ?? '';
    _yamlController.text = widget.initialYaml ?? '';
    // Opening the Words tab sees what changed: its dot goes.
    _tabController.addListener(() {
      if (_tabController.index == 1 && _wordsUpdated) {
        setState(() => _wordsUpdated = false);
      }
    });
    if (widget.previewInitialYaml && _yamlController.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _parseCurrentYaml();
      });
    }
  }

  @override
  void dispose() {
    _lessonNameController.dispose();
    _yamlController.dispose();
    _parseTimer?.cancel();
    _tabController.dispose();
    _parseGeneration++;
    _downloadCancelled = true;
    super.dispose();
  }
}
