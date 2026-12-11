import 'package:flutter/material.dart';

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
                    'Pick the cards you can see and watch your chance of '
                    'winning update live as the flop, turn and river appear.\n\n'
                    'A probability and data structures project, using '
                    'Texas Hold\'em hands as the test case.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Start'),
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