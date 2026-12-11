import 'dart:math';

import 'exact_odds.dart';
import 'models/card.dart';
import 'monte_carlo.dart';

/// Which method produced the answer.
enum OddsMethod { exact, monteCarlo }

/// The answer plus how it was produced, so the UI can show
/// "Exact" or "Monte Carlo (10,000 trials)" next to the odds bar.
class OddsOutcome {
  final OddsResult result;
  final OddsMethod method;
  final Duration elapsed;

  const OddsOutcome({
    required this.result,
    required this.method,
    required this.elapsed,
  });

  String get methodLabel =>
      method == OddsMethod.exact ? 'Exact' : 'Monte Carlo estimate';
}

/// One entry point for odds. It picks the best method automatically.
///
/// DSA: COMPLEXITY-BASED ALGORITHM SELECTION.
/// We can predict how much work exact enumeration needs BEFORE running it
/// (ExactOdds.scenarioCount, a combinatorics formula). If the scenario
/// count is small, exact is cheap AND perfectly accurate, so we use it.
/// If it is huge, we switch to Monte Carlo, whose cost is fixed by the
/// trial count. This is the Big-O trade-off turned into code.
class OddsCalculator {
  /// Exact is used only up to this many scenarios.
  /// 100,000 sits between the turn (45,540 scenarios, ~145 ms in our own
  /// benchmark) and the flop (1,070,190, far too slow for a live app).
  static const int defaultExactLimit = 100000;

  final ExactOdds _exact;
  final MonteCarlo _monteCarlo;

  /// Pass a seeded Random in tests for repeatable Monte Carlo results.
  OddsCalculator({Random? random})
      : _exact = ExactOdds(),
        _monteCarlo = MonteCarlo(random: random);

  OddsOutcome calculate(
    List<PlayingCard> hero,
    List<PlayingCard> board, {
    int trials = 10000,
    int exactLimit = defaultExactLimit,
  }) {
    final timer = Stopwatch()..start();

    // Step 1: predict the cost of exact enumeration.
    final scenarios = ExactOdds.scenarioCount(board.length);

    // Step 2: choose. (We also never exceed ExactOdds' own safety cap.)
    final useExact =
        scenarios <= exactLimit && scenarios <= ExactOdds.maxScenarios;

    final result = useExact
        ? _exact.calculate(hero, board)
        : _monteCarlo.simulate(hero, board, trials: trials);

    timer.stop();
    return OddsOutcome(
      result: result,
      method: useExact ? OddsMethod.exact : OddsMethod.monteCarlo,
      elapsed: timer.elapsed,
    );
  }
}