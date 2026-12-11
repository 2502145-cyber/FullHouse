import 'deck.dart';
import 'hand_evaluator.dart';
import 'models/card.dart';

/// The answer: how many scenarios the hero won, tied, and lost.
/// Probabilities are just counts divided by the total.
class OddsResult {
  final int wins;
  final int ties;
  final int losses;

  const OddsResult({
    required this.wins,
    required this.ties,
    required this.losses,
  });

  int get total => wins + ties + losses;
  double get winProbability => wins / total;
  double get tieProbability => ties / total;
  double get lossProbability => losses / total;

  /// "Equity": a tie counts as half a win (you split the pot).
  double get equity => (wins + ties / 2) / total;

  @override
  String toString() =>
      'Win ${(winProbability * 100).toStringAsFixed(2)}%  '
      'Tie ${(tieProbability * 100).toStringAsFixed(2)}%  '
      'Lose ${(lossProbability * 100).toStringAsFixed(2)}%  '
      '($total scenarios)';
}

/// Exact win probability against ONE unknown opponent.
///
/// It tries EVERY possible scenario, so the answer is exact (not an
/// estimate). The price is time: the number of scenarios explodes when
/// few cards are known (see scenarioCount).
class ExactOdds {
  /// Above this many scenarios we refuse and recommend Monte Carlo.
  static const int maxScenarios = 5000000;

  final HandEvaluator _evaluator;

  ExactOdds({HandEvaluator? evaluator})
      : _evaluator = evaluator ?? HandEvaluator();

  /// DSA: COMBINATORICS. "n choose k" = how many ways to pick k items
  /// out of n when order does NOT matter.   C(n,k) = n! / (k! (n-k)!)
  /// Computed step by step so the numbers never get huge.
  /// Example: choose(52, 5) = 2,598,960, the number of 5-card hands.
  static int choose(int n, int k) {
    if (k < 0 || k > n) return 0;
    int result = 1;
    for (int i = 1; i <= k; i++) {
      // After each step `result` equals C(n-k+i, i), always a whole number.
      result = result * (n - k + i) ~/ i;
    }
    return result;
  }

  /// How many scenarios exact enumeration must check for a given board size
  /// (0 = pre-flop, 3 = flop, 4 = turn, 5 = river).
  ///
  /// DSA: COMBINATORICS + COMPLEXITY. This is the table from our proposal:
  ///   scenarios = C(unknown, missing board cards) x C(rest, 2 opp cards)
  static int scenarioCount(int boardSize) {
    final unknown = 52 - 2 - boardSize; // cards we cannot see
    final missing = 5 - boardSize; // board cards still to come
    return choose(unknown, missing) * choose(unknown - missing, 2);
  }

  /// DSA: RECURSION + BACKTRACKING. Builds every combination of [need]
  /// cards from [pool] and calls [onDone] once for each complete one.
  ///
  /// How it works:
  ///  1. BASE CASE: if we have picked enough cards, report the combination.
  ///  2. Otherwise try each remaining card in turn:
  ///       CHOOSE it  -> add to [chosen]
  ///       EXPLORE    -> recurse to pick the rest
  ///       UNCHOOSE   -> remove it again (this is the BACKTRACK step)
  ///     so the next loop pass starts from a clean slate.
  ///
  /// Why `start`? Each recursive call only looks at cards AFTER the one
  /// just picked. That gives each group exactly once, so {K, Q} is never
  /// also counted as {Q, K}. The count is therefore exactly C(n, k).
  ///
  /// The recursion is at most [need] levels deep (never more than 5).
  void _combinations(
    List<PlayingCard> pool,
    int start,
    int need,
    List<PlayingCard> chosen,
    void Function() onDone,
  ) {
    // BASE CASE: we have a complete combination.
    if (chosen.length == need) {
      onDone();
      return;
    }
    final stillNeeded = need - chosen.length;
    for (int i = start; i < pool.length; i++) {
      // Pruning: stop early if there aren't enough cards left to finish.
      if (pool.length - i < stillNeeded) break;

      chosen.add(pool[i]); // CHOOSE
      _combinations(pool, i + 1, need, chosen, onDone); // EXPLORE
      chosen.removeLast(); // UNCHOOSE (backtrack)
    }
  }

  /// Exact odds for [hero] (2 hole cards) given the [board] so far
  /// (3, 4 or 5 cards, or 0 if the scenario count is small enough).
  OddsResult calculate(List<PlayingCard> hero, List<PlayingCard> board) {
    if (hero.length != 2) {
      throw ArgumentError('Hero needs exactly 2 hole cards');
    }
    if (board.length != 0 && board.length < 3 || board.length > 5) {
      throw ArgumentError('Board must have 0, 3, 4 or 5 cards');
    }

    // DSA: HASH SET. Known cards go in a set so "have we seen this card?"
    // is an O(1) lookup. It also catches duplicate cards in the input.
    final known = <PlayingCard>{...hero, ...board};
    if (known.length != hero.length + board.length) {
      throw ArgumentError('Duplicate cards in input');
    }

    // The refusal: this is the Big-O argument made real.
    final scenarios = scenarioCount(board.length);
    if (scenarios > maxScenarios) {
      throw ArgumentError(
        'Too many scenarios ($scenarios). Use Monte Carlo for this stage.',
      );
    }

    // The unknown cards = full deck minus everything we can see.
    final pool = Deck().cards.where((c) => !known.contains(c)).toList();

    final missing = 5 - board.length;
    int wins = 0, ties = 0, losses = 0;

    // LEVEL 1: choose the missing board cards (zero cards on the river).
    final extra = <PlayingCard>[];
    _combinations(pool, 0, missing, extra, () {
      final fullBoard = [...board, ...extra];

      // The hero's hand depends only on the board, so we score it ONCE
      // per board, not once per opponent. This halves the evaluator calls.
      final heroResult = _evaluator.evaluate([...hero, ...fullBoard]);

      // The opponent can't hold a card that is now on the board.
      final oppPool = pool.where((c) => !extra.contains(c)).toList();

      // LEVEL 2: choose the opponent's 2 hole cards (recursion again).
      final oppHole = <PlayingCard>[];
      _combinations(oppPool, 0, 2, oppHole, () {
        final oppResult = _evaluator.evaluate([...oppHole, ...fullBoard]);
        final cmp = heroResult.compareTo(oppResult);
        if (cmp > 0) {
          wins++;
        } else if (cmp < 0) {
          losses++;
        } else {
          ties++;
        }
      });
    });

    return OddsResult(wins: wins, ties: ties, losses: losses);
  }
}