import 'package:material_ui/material_ui.dart';

import 'setup_screen.dart';
import 'table_screen.dart';

/// The welcome page.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('♠ ♥ ♦ ♣', style: TextStyle(fontSize: 40)),
                  const SizedBox(height: 12),
                  Text('Full House',
                      style: text.displayMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  Text('Real-Time Poker Predictor', style: text.titleMedium),
                  const SizedBox(height: 24),
                  Text(
                    'A probability and data structures project, using '
                    'Texas Hold\'em hands as the test case.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    icon: const Icon(Icons.casino),
                    label: const Text('Play against bots (play chips)'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const SetupScreen(playForChips: true),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_seat),
                    label: const Text('Dealer table (watch the odds)'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SetupScreen()),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.touch_app),
                    label: const Text('Predictor mode (real-life cards)'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const TableScreen()),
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