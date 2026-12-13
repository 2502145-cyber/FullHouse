import 'package:material_ui/material_ui.dart';

import '../engine/odds_calculator.dart';
import '../engine/texas_holdem_game.dart';
import '../state/table_controller.dart';
import '../widgets/leaderboard.dart';
import '../widgets/player_panel.dart';
import '../widgets/poker_table.dart';

/// The table: seated players, the board, and one button that moves the
/// game along at the real pace. A switch flips between two perspectives.
class GameScreen extends StatefulWidget {
  final int playerCount;
  const GameScreen({super.key, required this.playerCount});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final TableController _table = TableController(widget.playerCount);

  @override
  void dispose() {
    _table.dispose();
    super.dispose();
  }

  void _showHistory() {
    // DSA: the history is a LINKED LIST, read head to tail by toList().
    final events = _table.game.history.reversed.toList(); // newest first
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: events.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Text('Nothing yet. Press Deal!'),
              )
            : ListView.builder(
                itemCount: events.length,
                itemBuilder: (_, i) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.circle, size: 8),
                  title: Text(events[i].description),
                ),
              ),
      ),
    );
  }

  String? _resultText(TableController t) {
    final game = t.game;
    if (game.phase != GamePhase.showdown) return null;
    final hand = game.showdown!.hand.rank.label;
    final winners = game.winners;

    if (t.view == TableView.player) {
      if (winners.length == 1) {
        return t.isHero(winners.first)
            ? 'You win with $hand'
            : '${winners.first.name} wins with $hand';
      }
      final names = winners.map((p) => t.isHero(p) ? 'You' : p.name).join(' & ');
      return 'Split pot: $names ($hand)';
    }

    final names = winners.map((p) => p.name).join(' & ');
    return winners.length == 1
        ? '$names wins with $hand'
        : 'Split pot: $names ($hand)';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Full House · ${widget.playerCount} players'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Hand history',
            onPressed: _showHistory,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            // Rebuilds whenever the controller calls notifyListeners().
            child: ListenableBuilder(
              listenable: _table,
              builder: (context, _) {
                final game = _table.game;
                final odds = _table.odds;
                final playerView = _table.view == TableView.player;
                final result = _resultText(_table);

                final oddsLine = odds == null
                    ? (_table.isCalculating
                        ? 'Calculating odds...'
                        : 'Press Deal to start')
                    : '${odds.methodLabel}  ·  ${odds.scenarios} '
                        '${odds.method == OddsMethod.exact ? 'boards checked' : 'random boards simulated'}'
                        '  ·  ${odds.elapsed.inMilliseconds} ms';

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      // ---- the perspective switch ----
                      SegmentedButton<TableView>(
                        segments: [
                          for (final v in TableView.values)
                            ButtonSegment<TableView>(
                              value: v,
                              label: Text(v.label),
                              icon: Icon(v == TableView.dealer
                                  ? Icons.visibility
                                  : Icons.person),
                            ),
                        ],
                        selected: {_table.view},
                        onSelectionChanged: (s) => _table.setView(s.first),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        playerView
                            ? 'You are Player 1, the bottom seat. Opponents '
                                'stay hidden until the showdown.'
                            : 'Every hand is face-up. Win chances are '
                                'calculated for all players.',
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 8),

                      // ---- the table ----
                      PokerTable(
                        players: game.players,
                        dealer: game.dealer,
                        board: game.board,
                        handNumber: _table.handNumber,
                        phaseLabel: game.phase.label,
                        winners: game.winners,
                        equityOf: _table.seatEquity,
                        showCards: _table.showCards,
                      ),
                      const SizedBox(height: 12),

                      if (result != null)
                        Text(
                          result,
                          textAlign: TextAlign.center,
                          style: text.titleLarge?.copyWith(
                            color: Colors.amber,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      if (!playerView) ...[
                        const SizedBox(height: 4),
                        Opacity(
                          opacity: _table.isCalculating ? 0.5 : 1.0,
                          child: Text(oddsLine, style: text.bodySmall),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // ---- the one button, above the panels so it
                      // never scrolls out of reach on a phone ----
                      FilledButton.icon(
                        icon: Icon(game.canStartHand
                            ? Icons.style
                            : Icons.arrow_forward),
                        label: Text(_table.actionLabel),
                        onPressed: _table.primaryAction,
                      ),
                      const SizedBox(height: 16),

                      // ---- the view-specific panel ----
                      if (playerView)
                        PlayerPanel(
                          outcome: _table.heroOutcome,
                          calculating: _table.isCalculating,
                          hint: game.phase == GamePhase.showdown
                              ? 'Showdown: every hand is revealed'
                              : 'Press Deal to start',
                          handName: _table.heroHand?.rank.label,
                          opponents: _table.opponentCount,
                        )
                      else
                        Leaderboard(
                          title: _table.leaderboardTitle,
                          rows: _table.leaderboard,
                          emptyHint: _table.isCalculating
                              ? 'Calculating...'
                              : 'Press Deal to see the ranking',
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}