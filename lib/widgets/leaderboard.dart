import 'package:material_ui/material_ui.dart';

import '../state/leaderboard_row.dart';

/// The dealer view's ranking: position, name, hand, a win/tie bar and the
/// win chance. Pure display: it only draws the rows it is given.
class Leaderboard extends StatelessWidget {
  final String title;
  final List<LeaderboardRow> rows;
  final String emptyHint; // shown when there is nothing to rank yet

  const Leaderboard({
    super.key,
    required this.title,
    required this.rows,
    required this.emptyHint,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(60),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                emptyHint,
                textAlign: TextAlign.center,
                style: text.bodyMedium,
              ),
            )
          else
            for (final row in rows) _RowTile(row: row),
        ],
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  final LeaderboardRow row;
  const _RowTile({required this.row});

  @override
  Widget build(BuildContext context) {
    const bold = TextStyle(fontWeight: FontWeight.bold);
    final small = Theme.of(context).textTheme.bodySmall;
    final o = row.odds;
    final pct = o == null ? '-' : '${(o.equity * 100).toStringAsFixed(1)}%';

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(row.isWinner ? 30 : 12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: row.isWinner ? Colors.amber : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text('#${row.position}', style: bold),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        row.isWinner
                            ? '🏆 ${row.player.name}'
                            : row.player.name,
                        overflow: TextOverflow.ellipsis,
                        style: bold,
                      ),
                    ),
                    if (row.handLabel != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          row.handLabel!,
                          overflow: TextOverflow.ellipsis,
                          style: small,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                _WinBar(
                  win: o?.winProbability ?? 0,
                  tie: o?.tieProbability ?? 0,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: Text(
              pct,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.green.shade300,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A thin bar: green = wins outright, amber = ties.
class _WinBar extends StatelessWidget {
  final double win;
  final double tie;
  const _WinBar({required this.win, required this.tie});

  Widget _segment(double width, Color color) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        width: width,
        height: 6,
        color: color,
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final winW = w * win;
        // Never let the two segments add up to more than the full bar.
        final tieW = w * tie > w - winW ? w - winW : w * tie;
        return ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Container(
            height: 6,
            color: Colors.white12,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _segment(winW, Colors.green.shade600),
                _segment(tieW, Colors.amber.shade600),
              ],
            ),
          ),
        );
      },
    );
  }
}