import 'package:material_ui/material_ui.dart';

import '../engine/models/card.dart';

/// Draws one playing card, or an empty slot when [card] is null.
/// Pure display: it knows nothing about poker, only how to look.
class CardWidget extends StatelessWidget {
  final PlayingCard? card;
  final double width;
  final bool dimmed; // greyed out (used cards in the picker)
  final VoidCallback? onTap;

  const CardWidget({
    super.key,
    this.card,
    this.width = 56,
    this.dimmed = false,
    this.onTap,
  });

  double get height => width * 1.4;

  @override
  Widget build(BuildContext context) {
    final c = card;

    // Empty slot: just an outline.
    if (c == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.12),
          border: Border.all(color: Colors.white24, width: 2),
          color: Colors.black.withAlpha(40),
        ),
      );
    }

    final isRed = c.suit == Suit.hearts || c.suit == Suit.diamonds;
    final color = isRed ? const Color(0xFFC62828) : const Color(0xFF212121);

    final face = Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(width * 0.12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(70),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                c.rankLabel,
                style: TextStyle(
                  fontSize: width * 0.42,
                  fontWeight: FontWeight.bold,
                  color: color,
                  height: 1.0,
                ),
              ),
              Text(
                c.suit.symbol,
                style: TextStyle(
                  fontSize: width * 0.38,
                  color: color,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: Opacity(opacity: dimmed ? 0.25 : 1.0, child: face),
    );
  }
}