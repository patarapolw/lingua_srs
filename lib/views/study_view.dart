import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:math';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:provider/provider.dart';

import '../languages/language_support.dart';
import '../languages/note_formats.dart';
import '../languages/word_sound.dart';
import '../languages/reading_check.dart';
import '../languages/reading_input.dart';
import '../models/review_log_entry.dart';
import '../models/srs_card.dart';
import '../models/vocab_item.dart';
import '../providers/app_provider.dart';
import '../services/search/vocab_pool_search.dart';
import '../services/ai/ai_discussion_search.dart';
import '../services/audio/audio_service.dart';
import '../services/study/review_log.dart';
import '../services/study/srs_service.dart';
import '../services/study/study_queue_order.dart';
import '../widgets/audio/audio_button.dart';
import '../widgets/answer_workspace.dart';
import '../widgets/emphasis_text.dart';
import '../widgets/markdown/markdown_content.dart';
import '../languages/korean/pronunciation_line.dart';
import '../widgets/pronunciation_toggle.dart';
import '../widgets/reading_style_toggle.dart';
import '../widgets/review_notes_editor.dart';
import '../widgets/unsaved_changes_scope.dart';
import '../widgets/vocab_forms.dart';
import '../widgets/word_with_gender.dart';
import 'ai/ai_discussion_dialog.dart';
import 'vocab/vocab_edit_dialog.dart';

part 'study_view/state.dart';
part 'study_view/session.dart';
part 'study_view/rating.dart';
part 'study_view/actions.dart';
part 'study_view/keyboard.dart';
part 'study_view/sentences.dart';
part 'study_view/screen.dart';
part 'study_view/done_screen.dart';
part 'study_view/app_bar.dart';
part 'study_view/card.dart';
part 'study_view/card_back.dart';
part 'study_view/rating_bar.dart';
part 'study_view/session_records.dart';

class StudyView extends StatefulWidget {
  final String? lessonId;

  /// Null for a normal review of due and new cards.
  final CramMode? cramMode;
  final bool recentMistakesOnly;

  /// Cards to preview instead of studying, shuffled ([previewQueue]) each
  /// time the preview starts. As in practice-only cram, ratings never change
  /// a schedule and new cards stay new, but Again still shows the card in
  /// Recent Mistakes.
  final List<StudyCardItem>? previewCards;

  /// What [previewCards] were picked by, such as a part of speech.
  final String? previewLabel;

  /// A review left earlier, reopened as it was left instead of starting a
  /// new session.
  final LeftStudySession? reopened;

  const StudyView({
    super.key,
    this.lessonId,
    this.cramMode,
    this.recentMistakesOnly = false,
    this.previewCards,
    this.previewLabel,
  }) : reopened = null;

  /// Reopens [session], the review left for the lesson list, as it was left,
  /// with its undo history.
  StudyView.reopen(LeftStudySession session, {super.key})
    : lessonId = session.lessonId,
      cramMode = session.cramMode,
      recentMistakesOnly = session.recentMistakesOnly,
      previewCards = session.previewCards,
      previewLabel = session.previewLabel,
      reopened = session;

  @override
  State<StudyView> createState() => _StudyViewState();
}

class _StudyViewState extends _StudyViewStateBase
    with
        _SessionArea,
        _RatingArea,
        _ActionsArea,
        _KeyboardArea,
        _SentencesArea,
        _ScreenArea,
        _DoneScreenArea,
        _AppBarArea,
        _CardArea,
        _CardBackArea,
        _RatingBarArea {
  @override
  bool get _wrappedUp => _wrapUpRecord != null;

  @override
  bool get _isOnDoneScreen => _queue.isEmpty || _currentIndex >= _queue.length;

  @override
  bool get _canCancelWrapUp => _wrapUpRecord?.removed.isNotEmpty ?? false;

  @override
  void initState() {
    super.initState();
    _cramMode = widget.recentMistakesOnly || widget.previewCards != null
        ? null
        : widget.cramMode;
    _audio = context.read<AudioService>();
    _provider = context.read<AppProvider>()
      ..addListener(_forgetSentenceChoices)
      ..addListener(_followMergedCardsLater);
    final reopened = widget.reopened;
    if (reopened != null) {
      _reopen(reopened);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerPreload(_currentIndex);
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadQueue();
    });
  }

  @override
  void dispose() {
    // Safety net for ways out of the review that do not go through
    // PopScope. Deferred: stop() notifies listeners, which must not happen
    // while the widget tree is being torn down.
    final audio = _audio;
    scheduleMicrotask(() => unawaited(audio.stop()));
    // Every way out of the review ends here. A review left with nothing
    // done in it keeps the one left before it for Undo.
    final left = _leftSession();
    if (left != null) {
      _provider.leftReview = left;
    } else if (widget.reopened != null) {
      // Everything in the reopened review was undone: leaving it is no
      // longer an action to undo.
      _provider.forgetLeftReview(widget.reopened!.language);
    }
    _provider
      ..removeListener(_forgetSentenceChoices)
      ..removeListener(_followMergedCardsLater);
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _noteCardOnScreen();
    _noteSentenceOnScreen();
    // Stop audio the moment the review is left, not when the exit animation
    // ends and dispose() runs. This is tied to the route being popped, never
    // to layout, so rotating the device does not cut audio off.
    return PopScope(
      canPop: !_leavingDropsCards,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          unawaited(_audio.stop());
        } else if (UnsavedChangesScope.hasChangesIn(context)) {
          // The review note being edited asks first, and on Discard goes
          // back again, which comes here.
        } else if (_leavingDropsCards) {
          unawaited(_confirmLeave());
        }
      },
      child: _buildScreen(context),
    );
  }
}
