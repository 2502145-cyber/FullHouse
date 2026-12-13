import 'package:material_ui/material_ui.dart';

import '../engine/models/card.dart';
import 'card_widget.dart';

/// A card that "arrives": it fades in, drops down and grows a little.
/// [delayMs] lets us stagger arrivals so cards come one at a time, in
/// real dealing order.
///
/// It animates once, when it first appears in the widget tree. Give each
/// card a unique Key so a NEW card replays the animation.
class DealtCard extends StatelessWidget {
  final PlayingCard card;
  final double width;
  final int delayMs;

  const DealtCard({
    super.key,
    required this.card,
    required this.width,
    this.delayMs = 0,
  });

  @override
  Widget build(BuildContext context) {
    const baseMs = 350;
    final total = baseMs + delayMs;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      // The first `delayMs` of the time does nothing, then the card moves.
      curve: Interval(delayMs / total, 1.0, curve: Curves.easeOut),
      child: CardWidget(card: card, width: width),
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(
          offset: Offset(0, (1 - t) * -24),
          child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
        ),
      ),
    );
  }
}