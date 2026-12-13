import 'package:material_ui/material_ui.dart';

import '../engine/odds_calculator.dart';
import 'odds_bar.dart';

/// The player view's panel: your best hand, and your odds against the
/// unknown opponents. It reuses the OddsBar from Predictor mode.
class PlayerPanel extends StatelessWidget {
  final OddsOutcome? outcome;
  final bool calculating;
  final String hint; // shown when there are no odds yet
  final String? handName; // null until the flop
  final int opponents;

  const PlayerPanel({
    super.key,
    required this.outcome,
    required this.calculating,
    required this.hint,
    required this.handName,
    required this.opponents,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final who = '$opponents unknown ${opponents == 1 ? 'opponent' : 'opponents'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          handName == null
              ? 'Your best hand: shown once the flop is out'
              : 'Your best hand: $handName',
          textAlign: TextAlign.center,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        OddsBar(outcome: outcome, calculating: calculating, hint: hint),
        const SizedBox(height: 8),
        Text(
          'Your chances against $who. Their cards are hidden, so this is '
          'always a Monte Carlo estimate.',
          textAlign: TextAlign.center,
          style: text.bodySmall,
        ),
      ],
    );
  }
}