import 'package:material_ui/material_ui.dart';

import '../engine/odds_calculator.dart';

/// The live odds bar: green = win, amber = tie, red = lose.
/// It only displays the OddsOutcome it is given.
class OddsBar extends StatelessWidget {
  final OddsOutcome? outcome;
  final bool calculating;
  final String hint; // shown when there are no odds yet

  const OddsBar({
    super.key,
    required this.outcome,
    required this.calculating,
    required this.hint,
  });

  String _pct(double p) => '${(p * 100).toStringAsFixed(1)}%';

  Widget _segment(double width, Color color) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        width: width,
        height: 28,
        color: color,
      );

  @override
  Widget build(BuildContext context) {
    final o = outcome;

    // No odds yet: show a hint (and a spinner if we're working on it).
    if (o == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.black.withAlpha(60),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (calculating) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
            ],
            Flexible(
              child: Text(
                calculating ? 'Calculating...' : hint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
      );
    }

    final r = o.result;
    final detail = o.method == OddsMethod.exact
        ? '${r.total} scenarios checked'
        : '${r.total} random trials';

    // Old odds stay on screen but dimmed while new ones are computed.
    return Opacity(
      opacity: calculating ? 0.5 : 1.0,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black.withAlpha(60),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Row(
                    children: [
                      _segment(w * r.winProbability, Colors.green.shade600),
                      _segment(w * r.tieProbability, Colors.amber.shade600),
                      _segment(w * r.lossProbability, Colors.red.shade600),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Win ${_pct(r.winProbability)}',
                    style: TextStyle(
                        color: Colors.green.shade300,
                        fontWeight: FontWeight.bold)),
                Text('Tie ${_pct(r.tieProbability)}',
                    style: TextStyle(color: Colors.amber.shade300)),
                Text('Lose ${_pct(r.lossProbability)}',
                    style: TextStyle(color: Colors.red.shade300)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${o.methodLabel}  ·  $detail  ·  ${o.elapsed.inMilliseconds} ms',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}