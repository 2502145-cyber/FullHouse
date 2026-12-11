import 'dart:math';

import 'deck.dart';
import 'exact_odds.dart'; // we reuse OddsResult from here
import 'hand_evaluator.dart';
import 'models/card.dart';

/// Estimates win probability by RANDOM SIMULATION instead of trying
/// every scenario.
///
/// DSA: RANDOMIZED ALGORITHM (Monte Carlo method).
///   - Cost = trials x (cost of one trial). It does NOT depend on how many
///     cards are unknown, so pre-flop costs the same as the turn.
///   - The answer is an ESTIMATE. By the law of large numbers it gets
///     closer to the true probability as the trial count N grows.
///   - Error shrinks like 1/sqrt(N): 100x more trials = only 10x more
///     accurate. That is the trade-off we compare against exact odds.
class MonteCarlo {
  final HandEvaluator _evaluator;
  final Random _random;

  /// Pass a seeded Random (e.g. Random(7)) in tests for repeatable runs.
  MonteCarlo({HandEvaluator? evaluator, Random? random})
      : _evaluator = evaluator ?? HandEvaluator(),
        _random = random ?? Random();

  /// Rough 95% margin of error for an estimated probability [p] after
  /// [trials] trials:  1.96 * sqrt(p * (1 - p) / trials).
  /// Example: p = 0.5, 10,000 trials -> about +/- 1.0 percentage point.
  static double marginOfError(double p, int trials) =>
      1.96 * sqrt(p * (1 - p) / trials);

  OddsResult simulate(
    List<PlayingCard> hero,
    List<PlayingCard> board, {
    int trials = 10000,
  }) {
    if (hero.length != 2) {
      throw ArgumentError('Hero needs exactly 2 hole cards');
    }
    if (!{0, 3, 4, 5}.contains(board.length)) {
      throw ArgumentError('Board must have 0, 3, 4 or 5 cards');
    }
    if (trials <= 0) {
      throw ArgumentError('Trials must be positive');
    }

    // DSA: HASH SET for O(1) "is this card known?" checks + duplicate catch.
    final known = <PlayingCard>{...hero, ...board};
    if (known.length != hero.length + board.length) {
      throw ArgumentError('Duplicate cards in input');
    }

    // Unknown cards = full deck minus everything we can see.
    final pool = Deck().cards.where((c) => !known.contains(c)).toList();

    final missing = 5 - board.length; // board cards still to come
    final needed = 2 + missing; // opponent's 2 cards + missing board cards

    int wins = 0, ties = 0, losses = 0;

    for (int t = 0; t < trials; t++) {
      // DSA: PARTIAL FISHER-YATES SHUFFLE (forward version).
      // We only need the first `needed` positions to be random, so we
      // shuffle just those. Position i swaps with a random position from
      // i to the end. Cost per trial: O(needed), at most 7 swaps,
      // instead of O(n) for shuffling the whole pool.
      // The pool is never reset: shuffling an already-shuffled list is
      // still perfectly random.
      for (int i = 0; i < needed; i++) {
        final j = i + _random.nextInt(pool.length - i);
        final temp = pool[i];
        pool[i] = pool[j];
        pool[j] = temp;
      }

      // Deal from the top: first 2 = opponent, next ones = missing board.
      final oppHole = [pool[0], pool[1]];
      final fullBoard = [...board, ...pool.sublist(2, needed)];

      final heroResult = _evaluator.evaluate([...hero, ...fullBoard]);
      final oppResult = _evaluator.evaluate([...oppHole, ...fullBoard]);

      final cmp = heroResult.compareTo(oppResult);
      if (cmp > 0) {
        wins++;
      } else if (cmp < 0) {
        losses++;
      } else {
        ties++;
      }
    }

    return OddsResult(wins: wins, ties: ties, losses: losses);
  }
}