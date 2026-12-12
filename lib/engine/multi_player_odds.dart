import 'dart:math';

import 'combinations.dart';
import 'deck.dart';
import 'exact_odds.dart';
import 'hand_evaluator.dart';
import 'models/card.dart';
import 'models/player.dart';
import 'odds_calculator.dart'; // for OddsMethod

/// One player's results over all the scenarios that were checked.
class PlayerOdds {
  final Player player;
  final int wins; // won ALONE
  final int ties; // shared the best hand with someone
  final int losses;

  /// Pot share: a sole win counts 1, a tie among k players counts 1/k.
  /// Adding this up over every player gives exactly 1 per scenario.
  final double share;

  const PlayerOdds({
    required this.player,
    required this.wins,
    required this.ties,
    required this.losses,
    required this.share,
  });

  int get total => wins + ties + losses;
  double get winProbability => wins / total;
  double get tieProbability => ties / total;
  double get lossProbability => losses / total;

  /// The "fair share" of the pot: wins plus split ties.
  double get equity => share / total;
}

/// Odds for every player at the table.
class TableOdds {
  final List<PlayerOdds> players; // same order as the players given
  final OddsMethod method;
  final int scenarios; // boards checked (exact) or sampled (Monte Carlo)
  final Duration elapsed;

  const TableOdds({
    required this.players,
    required this.method,
    required this.scenarios,
    required this.elapsed,
  });

  String get methodLabel =>
      method == OddsMethod.exact ? 'Exact' : 'Monte Carlo estimate';
}

/// Keeps score while scenarios are played out.
class _Tally {
  final List<int> wins;
  final List<int> ties;
  final List<int> losses;
  final List<double> share;
  int total = 0;

  _Tally(int players)
      : wins = List<int>.filled(players, 0),
        ties = List<int>.filled(players, 0),
        losses = List<int>.filled(players, 0),
        share = List<double>.filled(players, 0.0);

  /// Record one finished scenario: [hands] holds each player's best hand.
  void record(List<HandResult> hands) {
    // Find the best hand (one pass, O(players)).
    var best = hands[0];
    for (int i = 1; i < hands.length; i++) {
      if (hands[i].compareTo(best) > 0) best = hands[i];
    }
    // How many players share it?
    int sharing = 0;
    for (final h in hands) {
      if (h.compareTo(best) == 0) sharing++;
    }
    for (int i = 0; i < hands.length; i++) {
      if (hands[i].compareTo(best) == 0) {
        if (sharing == 1) {
          wins[i]++;
          share[i] += 1.0;
        } else {
          ties[i]++;
          share[i] += 1.0 / sharing;
        }
      } else {
        losses[i]++;
      }
    }
    total++;
  }
}

/// Win chances for a whole table.
///
/// Two situations:
///  1. calculate(): EVERY hole card is known (dealer/audience view).
///     Only the missing board cards are unknown, so exact enumeration is
///     cheap from the flop onward. Pre-flop uses Monte Carlo.
///  2. simulateAgainstUnknown(): only YOUR cards are known (player view).
///     Opponents' cards are unknown, so we always use Monte Carlo.
class MultiPlayerOdds {
  /// Exact is used only up to this many boards. Heads-up pre-flop has
  /// 1.7 million boards, so it always falls to Monte Carlo.
  static const int defaultExactLimit = 100000;

  final HandEvaluator _evaluator = HandEvaluator();
  final Random _random;

  /// Pass a seeded Random in tests for repeatable estimates.
  MultiPlayerOdds({Random? random}) : _random = random ?? Random();

  // ------------------------------------------------------------------
  // 1. DEALER / AUDIENCE VIEW: all hole cards known
  // ------------------------------------------------------------------
  TableOdds calculate(
    List<Player> players,
    List<PlayingCard> board, {
    int trials = 20000,
    int exactLimit = defaultExactLimit,
  }) {
    if (players.length < 2) throw ArgumentError('Need at least 2 players');
    for (final p in players) {
      if (p.holeCards.length != 2) {
        throw ArgumentError('${p.name} must have exactly 2 hole cards');
      }
    }
    _checkBoard(board);

    // DSA: HASH SET. O(1) "already known?" checks, and it catches any
    // card that appears twice.
    final known = <PlayingCard>{
      for (final p in players) ...p.holeCards,
      ...board,
    };
    if (known.length != players.length * 2 + board.length) {
      throw ArgumentError('Duplicate cards in input');
    }

    // Only the cards nobody can see are still in play.
    final pool = Deck().cards.where((c) => !known.contains(c)).toList();
    final missing = 5 - board.length;

    // DSA: COMBINATORICS. Hands are known, so the ONLY unknown is which
    // `missing` cards come next: C(unknown, missing) boards. Compare with
    // the single-hero version, which also had to guess the opponent's
    // cards and so was far bigger.
    final scenarios = ExactOdds.choose(pool.length, missing);
    final useExact = scenarios <= exactLimit;

    final tally = _Tally(players.length);
    final timer = Stopwatch()..start();

    if (useExact) {
      // DSA: RECURSION + BACKTRACKING. Try every possible board.
      forEachCombination(pool, missing, (extra) {
        _scoreBoard(players, [...board, ...extra], tally);
      });
    } else {
      // DSA: RANDOMIZED ALGORITHM. Sample random boards instead.
      for (int t = 0; t < trials; t++) {
        _partialShuffle(pool, missing);
        _scoreBoard(players, [...board, ...pool.sublist(0, missing)], tally);
      }
    }
    timer.stop();

    return TableOdds(
      players: [
        for (int i = 0; i < players.length; i++)
          PlayerOdds(
            player: players[i],
            wins: tally.wins[i],
            ties: tally.ties[i],
            losses: tally.losses[i],
            share: tally.share[i],
          ),
      ],
      method: useExact ? OddsMethod.exact : OddsMethod.monteCarlo,
      scenarios: tally.total,
      elapsed: timer.elapsed,
    );
  }

  // ------------------------------------------------------------------
  // 2. PLAYER VIEW: only my cards known, N unknown opponents
  // ------------------------------------------------------------------
  PlayerOdds simulateAgainstUnknown(
    Player hero,
    List<PlayingCard> board, {
    required int opponents,
    int trials = 10000,
  }) {
    if (hero.holeCards.length != 2) {
      throw ArgumentError('Hero needs exactly 2 hole cards');
    }
    if (opponents < 1 || opponents > 8) {
      throw ArgumentError('Opponents must be 1 to 8');
    }
    if (trials <= 0) throw ArgumentError('Trials must be positive');
    _checkBoard(board);

    final known = <PlayingCard>{...hero.holeCards, ...board};
    if (known.length != 2 + board.length) {
      throw ArgumentError('Duplicate cards in input');
    }

    final pool = Deck().cards.where((c) => !known.contains(c)).toList();
    final missing = 5 - board.length;

    // Each trial needs 2 cards per opponent plus the missing board cards.
    final need = 2 * opponents + missing;

    final tally = _Tally(opponents + 1); // index 0 is the hero

    for (int t = 0; t < trials; t++) {
      // DSA: PARTIAL FISHER-YATES, shuffle only the top `need` positions.
      _partialShuffle(pool, need);

      final fullBoard = [...board, ...pool.sublist(2 * opponents, need)];
      final hands = <HandResult>[
        _evaluator.evaluate([...hero.holeCards, ...fullBoard]),
        for (int k = 0; k < opponents; k++)
          _evaluator.evaluate([pool[2 * k], pool[2 * k + 1], ...fullBoard]),
      ];
      tally.record(hands);
    }

    return PlayerOdds(
      player: hero,
      wins: tally.wins[0],
      ties: tally.ties[0],
      losses: tally.losses[0],
      share: tally.share[0],
    );
  }

  // ----- inside -----

  void _checkBoard(List<PlayingCard> board) {
    if (!const {0, 3, 4, 5}.contains(board.length)) {
      throw ArgumentError('Board must have 0, 3, 4 or 5 cards');
    }
  }

  /// Make the first [count] positions of [pool] random.
  /// DSA: partial Fisher-Yates. O(count) instead of O(pool).
  void _partialShuffle(List<PlayingCard> pool, int count) {
    for (int i = 0; i < count; i++) {
      final j = i + _random.nextInt(pool.length - i);
      final temp = pool[i];
      pool[i] = pool[j];
      pool[j] = temp;
    }
  }

  void _scoreBoard(
    List<Player> players,
    List<PlayingCard> fullBoard,
    _Tally tally,
  ) {
    final hands = [
      for (final p in players)
        _evaluator.evaluate([...p.holeCards, ...fullBoard]),
    ];
    tally.record(hands);
  }
}