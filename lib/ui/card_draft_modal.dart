import 'package:material_ui/material_ui.dart';

import '../domain/draft/draft_card.dart';
import '../engine/aegis_hive_game.dart';

/// Modal level-up overlay presenting 3 draft cards and free Reroll action.
class CardDraftModal extends StatelessWidget {
  /// Creates a [CardDraftModal].
  const CardDraftModal({
    super.key,
    required this.cards,
    required this.playerLevel,
    required this.rerollsRemaining,
    this.infiniteRerolls = false,
    required this.onSelectCard,
    required this.onReroll,
  });

  /// Three draft options (Slot 1 guaranteed to counter active mutations).
  final List<DraftCard> cards;

  /// Current player level reached.
  final int playerLevel;

  /// Remaining free rerolls.
  final int rerollsRemaining;

  /// Whether free rerolls are unlimited (God Mode).
  final bool infiniteRerolls;

  /// Callback invoked with card index `0..2`.
  final ValueChanged<int> onSelectCard;

  /// Callback invoked when tapping Reroll.
  final VoidCallback onReroll;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xCC040712),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 12.0,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360.0),
              child: Container(
                padding: const EdgeInsets.all(14.0),
                decoration: BoxDecoration(
                  color: const Color(0xF00A1328),
                  borderRadius: BorderRadius.circular(18.0),
                  border: Border.all(
                    color: const Color(0x8838BDF8),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'LEVEL ${playerLevel + 1} — CHOOSE UPGRADE',
                      style: const TextStyle(
                        color: Color(0xFFE6F1FF),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 10.0),
                    for (var i = 0; i < cards.length; i++) ...[
                      _DraftCardTile(
                        card: cards[i],
                        onTap: () => onSelectCard(i),
                      ),
                      if (i < cards.length - 1) const SizedBox(height: 7.0),
                    ],
                    const SizedBox(height: 10.0),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: (infiniteRerolls || rerollsRemaining > 0)
                            ? onReroll
                            : null,
                        icon: const Icon(Icons.refresh_rounded, size: 18.0),
                        label: Text(
                          infiniteRerolls
                              ? 'REROLL (∞)'
                              : 'REROLL ($rerollsRemaining)',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF9EE8FF),
                          side: BorderSide(
                            color: (infiniteRerolls || rerollsRemaining > 0)
                                ? const Color(0xAA38BDF8)
                                : const Color(0x33475569),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10.0),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DraftCardTile extends StatelessWidget {
  const _DraftCardTile({required this.card, required this.onTap});

  final DraftCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final elementColor = AegisHiveGame.colorForElement(card.element);
    final borderColor = card.isGoldFusion
        ? const Color(0xFFFFD166)
        : (card.isCounterSlot ? const Color(0xFF34D399) : elementColor);
    final bgColor = card.isGoldFusion
        ? const Color(0xFF281F0B)
        : const Color(0xFF101D3A);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(12.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.0),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.0),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6.0,
                runSpacing: 4.0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (card.isCounterSlot)
                    _TagChip(
                      label: card.counterReason ?? 'COUNTER PICK',
                      color: const Color(0xFF34D399),
                    ),
                  if (card.isGoldFusion)
                    const _TagChip(
                      label: 'FUSION CARD',
                      color: Color(0xFFFFD166),
                    ),
                  _TagChip(
                    label: card.element.displayName.toUpperCase(),
                    color: elementColor,
                  ),
                ],
              ),
              const SizedBox(height: 6.0),
              Text(
                card.title,
                style: TextStyle(
                  color: card.isGoldFusion
                      ? const Color(0xFFFFE58F)
                      : const Color(0xFFE6F1FF),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4.0),
              Text(
                card.subtitle,
                style: const TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 12.0,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: color.withValues(alpha: 0.75)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
