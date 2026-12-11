import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/exact_odds.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/monte_carlo.dart';

/// Same helper as before: 'As Kh' -> [A♠, K♥].
List<PlayingCard> cards(String text) {
  const ranks = {
    '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, '7': 7, '8': 8, '9': 9,
    'T': 10, 'J': 11, 'Q': 12, 'K': 13, 'A': 14,
  };
  const suits = {
    'c': Suit.clubs, 'd': Suit.diamonds, 'h': Suit.hearts, 's': Suit.spades,
  };
  return text
      .split(' ')
      .map((t) => PlayingCard(ranks[t[0]]!, suits[t[1]]!))
      .toList();
}

void main() {
  test('holding the royal flush wins every trial', () {
    final mc = MonteCarlo(random: Random(1));
    final r = mc.simulate(cards('Ah Kh'), cards('Qh Jh Th 2c 3d'), trials: 500);
    expect(r.wins, 500);
  });

  test('when the board is the best hand, every trial is a tie', () {
    final mc = MonteCarlo(random: Random(1));
    final r = mc.simulate(cards('2c 3d'), cards('Ah Kh Qh Jh Th'), trials: 500);
    expect(r.ties, 500);
  });

  test('results always add up to the number of trials', () {
    final mc = MonteCarlo(random: Random(2));
    final r = mc.simulate(cards('Ah Kh'), cards('Qh Jh 2c'), trials: 3000);
    expect(r.total, 3000);
  });

  test('same seed gives the same estimate', () {
    final a = MonteCarlo(random: Random(5))
        .simulate(cards('Ah Kh'), cards('Qh Jh 2c'), trials: 2000);
    final b = MonteCarlo(random: Random(5))
        .simulate(cards('Ah Kh'), cards('Qh Jh 2c'), trials: 2000);
    expect(a.wins, b.wins);
    expect(a.ties, b.ties);
  });

  test('estimate on the turn is close to the exact answer', () {
    final hero = cards('Ah Kh');
    final board = cards('Qh Jh 2c 9d');

    final exact = ExactOdds().calculate(hero, board);
    final estimate = MonteCarlo(random: Random(42))
        .simulate(hero, board, trials: 20000);

    expect(estimate.winProbability,
        closeTo(exact.winProbability, 0.02)); // within 2 percentage points
  });

  test('pre-flop works (exact refuses this stage): pocket aces', () {
    final r = MonteCarlo(random: Random(3))
        .simulate(cards('Ah Ad'), [], trials: 20000);
    // Pocket aces win about 85% against one random hand.
    expect(r.winProbability, inInclusiveRange(0.82, 0.88));
  });

  test('bad input is rejected', () {
    final mc = MonteCarlo();
    expect(() => mc.simulate(cards('Ah Kh'), cards('Ah Jh 2c')),
        throwsArgumentError);
    expect(() => mc.simulate(cards('Ah Kh'), [], trials: 0),
        throwsArgumentError);
  });

  // THE EXPERIMENT: accuracy and speed, exact vs Monte Carlo.
  test('benchmark: accuracy and time on the turn', () {
    final hero = cards('Ah Kh');
    final board = cards('Qh Jh 2c 9d');

    final exactTimer = Stopwatch()..start();
    final exact = ExactOdds().calculate(hero, board);
    exactTimer.stop();

    // ignore: avoid_print
    print('EXACT   win=${(exact.winProbability * 100).toStringAsFixed(3)}%'
        '  time=${exactTimer.elapsedMilliseconds} ms'
        '  (${exact.total} scenarios)');

    for (final n in [100, 1000, 10000, 100000]) {
      final timer = Stopwatch()..start();
      final r = MonteCarlo(random: Random(42)).simulate(hero, board, trials: n);
      timer.stop();

      final err = (r.winProbability - exact.winProbability).abs() * 100;
      final margin = MonteCarlo.marginOfError(r.winProbability, n) * 100;
      // ignore: avoid_print
      print('MC N=$n'.padRight(14) +
          'win=${(r.winProbability * 100).toStringAsFixed(3)}%'
              '  error=${err.toStringAsFixed(3)} pts'
              '  (95% margin +/-${margin.toStringAsFixed(2)})'
              '  time=${timer.elapsedMilliseconds} ms');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}