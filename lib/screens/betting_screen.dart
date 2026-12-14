import 'package:material_ui/material_ui.dart';

import '../state/betting_controller.dart';
import '../state/table_controller.dart' show TableView;
import '../widgets/action_bar.dart';
import '../widgets/poker_table.dart';

/// Play for chips against computer players. Switch to the dealer view to
/// see every hand, every win chance and every bot's reasoning.
class BettingScreen extends StatefulWidget {
  final int playerCount;
  const BettingScreen({super.key, required this.playerCount});

  @override
  State<BettingScreen> createState() => _BettingScreenState();
}

class _BettingScreenState extends State<BettingScreen> {
  late final BettingController _c = BettingController(widget.playerCount);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _showHistory() {
    // DSA: the history is a LINKED LIST, read head to tail by toList().
    final events = _c.table.game.history.reversed.toList(); // newest first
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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Full House · ${widget.playerCount} players · chips'),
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
            child: ListenableBuilder(
              listenable: _c,
              builder: (context, _) {
                final game = _c.table.game;
                final playerView = _c.view == TableView.player;
                final result = _c.resultText;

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
                        selected: {_c.view},
                        onSelectionChanged: (s) => _c.setView(s.first),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        playerView
                            ? 'You are the bottom seat. The others are '
                                'computer players, and their cards stay '
                                'hidden.'
                            : 'Dealer view: every hand is face-up, with '
                                'win chances and what the bots are thinking.',
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 8),

                      // ---- the table ----
                      PokerTable(
                        players: _c.players,
                        dealer: game.dealer,
                        board: game.board,
                        handNumber: game.handsPlayed,
                        phaseLabel: _c.phase.label,
                        winners: _c.winners,
                        equityOf: _c.seatEquity,
                        showCards: _c.showCards,
                        pot: _c.pot,
                        actor: _c.table.actor,
                        chipsOf: _c.table.chipsOf,
                        streetBetOf: _c.table.streetBetOf,
                        isFolded: game.isFolded,
                        nameOf: _c.nameOf,
                        statusOf: _c.statusOf,
                      ),
                      const SizedBox(height: 12),

                      // ---- what is happening ----
                      Text(
                        _c.status,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: result != null ? Colors.amber : null,
                        ),
                      ),
                      if (_c.error != null)
                        Text(
                          _c.error!,
                          textAlign: TextAlign.center,
                          style: text.bodySmall?.copyWith(color: Colors.red.shade200),
                        ),
                      if (_c.humanIsOut && !_c.table.isTableOver)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'You are out of chips. You can keep watching '
                            'the bots, or leave.',
                            textAlign: TextAlign.center,
                            style: text.bodySmall,
                          ),
                        ),
                      const SizedBox(height: 12),

                      // ---- your controls ----
                      _controls(context),
                      const SizedBox(height: 16),

                      // ---- the bots' reasoning (dealer view only) ----
                      if (!playerView) _thoughtsPanel(context),

                      const SizedBox(height: 12),
                      Text(
                        'Play chips only. No real money is involved: this '
                        'is a probability and decision-making simulation.',
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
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

  Widget _controls(BuildContext context) {
    if (_c.table.isTableOver) {
      return FilledButton.icon(
        icon: const Icon(Icons.home),
        label: const Text('Back to menu'),
        onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
      );
    }
    if (_c.humanToAct) {
      final me = _c.human;
      return ActionBar(
        options: _c.humanOptions!,
        pot: _c.pot,
        currentBet: _c.table.currentBet,
        streetBet: _c.table.streetBetOf(me),
        chips: _c.table.chipsOf(me),
        onAction: _c.act,
      );
    }
    if (_c.canDeal) {
      return FilledButton.icon(
        icon: const Icon(Icons.style),
        label: Text(_c.dealLabel),
        onPressed: _c.nextHand,
      );
    }
    return const SizedBox.shrink(); // the bots are playing
  }

  Widget _thoughtsPanel(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final items = _c.thoughts.take(8).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(60),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What the bots are thinking',
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text('Each bot explains its move here.', style: text.bodySmall)
          else
            for (final t in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.who} (${t.style}): ${t.action}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Win chance ${(t.equity * 100).toStringAsFixed(0)}%  ·  '
                      '${t.why}',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}