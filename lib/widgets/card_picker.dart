import 'package:material_ui/material_ui.dart';

import '../engine/models/card.dart';
import 'card_widget.dart';

/// All 52 cards, grouped by suit. Cards already in play are greyed out.
class CardPicker extends StatelessWidget {
  /// DSA: this is answered by the controller's HASH SET, so each of the
  /// 52 checks per redraw is O(1).
  final bool Function(PlayingCard) isUsed;
  final void Function(PlayingCard) onPick;

  const CardPicker({super.key, required this.isUsed, required this.onPick});

  static const _suitOrder = [
    Suit.spades,
    Suit.hearts,
    Suit.diamonds,
    Suit.clubs,
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 6.0;
        // Wide screens: 13 cards per row. Narrow screens: 7 per row.
        final cols = constraints.maxWidth >= 640 ? 13 : 7;
        final cardWidth =
            ((constraints.maxWidth - gap * (cols - 1)) / cols)
                .floorToDouble()
                .clamp(30.0, 54.0)
                .toDouble();

        return Column(
          children: [
            for (final suit in _suitOrder)
              Padding(
                padding: const EdgeInsets.only(bottom: gap * 2),
                child: Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  alignment: WrapAlignment.center,
                  children: [
                    for (int rank = 2; rank <= 14; rank++)
                      _cell(PlayingCard(rank, suit), cardWidth),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _cell(PlayingCard card, double width) {
    final used = isUsed(card);
    return CardWidget(
      card: card,
      width: width,
      dimmed: used,
      onTap: used ? null : () => onPick(card),
    );
  }
}