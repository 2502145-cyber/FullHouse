import 'package:material_ui/material_ui.dart';

import '../engine/models/card.dart';
import '../state/game_controller.dart';
import '../widgets/card_picker.dart';
import '../widgets/card_widget.dart';
import '../widgets/odds_bar.dart';

/// The main screen: board, your hand, the odds bar and the card picker.
class TableScreen extends StatefulWidget {
  const TableScreen({super.key});

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  // One controller for the life of this screen.
  final GameController _game = GameController();

  @override
  void dispose() {
    _game.dispose();
    super.dispose();
  }

  void _showHistory() {
    // DSA: the history is a LINKED LIST, read from head to tail by toList().
    final events = _game.history.reversed.toList(); // newest first
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: events.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Text('Nothing yet. Pick some cards!'),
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

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge),
      );

  /// A centred row of [slots] card slots, filled from [cards].
  Widget _cardRow(List<PlayingCard> cards, int slots, double width) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < slots; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: CardWidget(
              card: i < cards.length ? cards[i] : null,
              width: width,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Full House'),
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
            constraints: const BoxConstraints(maxWidth: 820),
            // Rebuilds whenever the controller calls notifyListeners().
            child: ListenableBuilder(
              listenable: _game,
              builder: (context, _) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_game.stage,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text('Dealer button: ${_game.dealerName}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 20),
                      _label('BOARD'),
                      _cardRow(_game.board, 5, 56),
                      const SizedBox(height: 16),
                      _label('YOUR HAND'),
                      _cardRow(_game.heroCards, 2, 68),
                      const SizedBox(height: 20),
                      OddsBar(
                        outcome: _game.odds,
                        calculating: _game.isCalculating,
                        hint: _game.stage,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.undo),
                            label: const Text('Undo'),
                            onPressed: _game.canUndo ? _game.undo : null,
                          ),
                          const SizedBox(width: 12),
                          FilledButton.icon(
                            icon: const Icon(Icons.refresh),
                            label: const Text('New hand'),
                            onPressed: _game.newHand,
                          ),
                        ],
                      ),
                      const Divider(height: 32),
                      Text(
                        'Tap cards to add them: your 2 first, then the board.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      CardPicker(
                        isUsed: _game.isUsed,
                        onPick: _game.addCard,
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