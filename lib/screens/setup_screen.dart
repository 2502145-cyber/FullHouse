import 'package:material_ui/material_ui.dart';

import 'betting_screen.dart';
import 'game_screen.dart';

/// Choose how many players sit at the table.
/// [playForChips] picks which game opens: you against bots, with chips,
/// or the dealer table that just shows everyone's odds.
class SetupScreen extends StatefulWidget {
  final bool playForChips;
  const SetupScreen({super.key, this.playForChips = false});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int _count = 4;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('New table')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Who is at the table?', style: text.headlineSmall),
                  const SizedBox(height: 24),
                  Text('$_count players',
                      style: text.displaySmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  Slider(
                    min: 2,
                    max: 9,
                    divisions: 7,
                    value: _count.toDouble(),
                    label: '$_count',
                    onChanged: (v) => setState(() => _count = v.round()),
                  ),
                  Wrap(
                    spacing: 4,
                    children: [
                      for (int i = 0; i < _count; i++)
                        const Icon(Icons.person, size: 28),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    widget.playForChips
                        ? 'You are Player 1 and the rest are computer '
                            'players. Everyone starts with 1,000 play chips '
                            '(no real money). Fold, check, call or raise, '
                            'and play until one player has all the chips.'
                        : 'Players are seated in order around the table. '
                            'The app is the dealer: it shuffles and deals '
                            'every card, one at a time, just like a real '
                            'game.',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    icon: const Icon(Icons.event_seat),
                    label: const Text('Sit down'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => widget.playForChips
                            ? BettingScreen(playerCount: _count)
                            : GameScreen(playerCount: _count),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}