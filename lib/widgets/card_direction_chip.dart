/// A chip for one direction of a word's cards, saying whether it is studied
/// and when it is due; tapping it shows, hides or unsuspends the card. Used
/// by a lesson's word list and the Vocab Pool.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/srs_card.dart';
import '../models/vocab_item.dart';
import '../providers/app_provider.dart';
import '../services/study/srs_service.dart';

/// Short state shown on a card chip: Hidden, New, Due, or its interval.
String cardStatusLabel(SrsCard card) {
  if (!card.isEnabled) return 'Hidden';
  if (card.isSuspended) return 'Suspended';
  if (card.isNewCard) return 'New';
  if (card.isDue) return 'Due';
  // Again and Hard come back within 24 h; their interval in days is hidden.
  if (card.isShortInterval) {
    return SrsService.formatDuration(card.dueDate.difference(DateTime.now()));
  }
  return '${card.interval}d';
}

/// [card]'s recent Agains ([SrsCard.recentAgains]) as the word editor and
/// the leech list show them, out of the reviews they count: `Again 3 of last
/// 8`, or `Again 1 of last 2` for a card with only 2 reviews so far.
String recentAgainsLabel(SrsCard card) =>
    'Again ${card.recentAgains} of last ${card.recentHistory.length}';

/// Shows, hides, or unsuspends one direction of [vocab]. A shown card that
/// is suspended is unsuspended by a tap; a hidden card is shown first, as it
/// would be without the suspension.
class CardDirectionChip extends StatelessWidget {
  const CardDirectionChip({
    super.key,
    required this.vocab,
    required this.direction,
    required this.name,
  });

  final VocabItem vocab;
  final CardDirection direction;

  /// The direction as the chip names it, such as `KO ➔ EN`.
  final String name;

  @override
  Widget build(BuildContext context) {
    // A reading card the word has none of yet shows as hidden; the first
    // tap makes it (#470).
    final card = vocab.cardOf(direction);
    final enabled = card?.isEnabled ?? false;
    final unsuspendable = card != null && card.isEnabled && card.isSuspended;
    return FilterChip(
      key: ValueKey('card-chip-${vocab.id}-${direction.name}'),
      avatar: Icon(
        !enabled
            ? Icons.visibility_off
            : card!.isSuspended
            ? Icons.pause_circle_outline
            : Icons.visibility,
        size: 16,
      ),
      tooltip: unsuspendable ? 'Suspended: tap to unsuspend' : null,
      label: Text('$name (${card == null ? 'Hidden' : cardStatusLabel(card)})'),
      selected: card?.isActive ?? false,
      onSelected: (_) {
        final provider = context.read<AppProvider>();
        if (unsuspendable) {
          provider.setCardSuspended(card, false);
        } else {
          provider.toggleCardDirection(vocab, direction);
        }
      },
    );
  }
}
