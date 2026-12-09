import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/app_provider.dart';
import '../../widgets/ai/ai_question_chip.dart';

/// A question in the list of all questions, with the id it is kept under when
/// the learner typed it before (null for any other).
typedef OfferedQuestion = ({String question, String? typedId});

/// Lists every question that fits an AI chat, the ones the chips leave out
/// included, and returns the one the learner picks, or null (#482).
///
/// [questions] gives the list from the app's state, so that it is built again
/// when a typed question is removed from it.
Future<OfferedQuestion?> showAllQuestions(
  BuildContext context, {
  required List<OfferedQuestion> Function(AppProvider provider) questions,
}) {
  return showModalBottomSheet<OfferedQuestion>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => AllQuestionsSheet(questions: questions),
  );
}

/// The sheet [showAllQuestions] opens.
class AllQuestionsSheet extends StatelessWidget {
  const AllQuestionsSheet({super.key, required this.questions});

  final List<OfferedQuestion> Function(AppProvider provider) questions;

  /// The sheet's title.
  static const title = 'All questions';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<AppProvider>();
    final offered = questions(provider);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                for (final question in offered)
                  ListTile(
                    title: Text(question.question),
                    onTap: () => Navigator.of(context).pop(question),
                    trailing: question.typedId == null
                        ? null
                        : IconButton(
                            tooltip: AiQuestionChip.removeTooltip,
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                provider.removeTypedQuestion(question.typedId!),
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
