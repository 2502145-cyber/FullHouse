import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/exact_odds.dart'; // OddsResult
import '../engine/hand_evaluator.dart';
import '../engine/hand_ranking.dart';
import '../engine/models/card.dart';
import '../engine/models/player.dart';
import '../engine/multi_player_odds.dart';
import '../engine/odds_calculator.dart'; // OddsMethod, OddsOutcome
import '../engine/texas_holdem_game.dart';
import 'leaderboard_row.dart';

/// The two ways of looking at the same table.
enum TableView {
  dealer('Dealer view'),
  player('Player view');

  final String label;
  const TableView(this.label);
}

// ---------------------------------------------------------------------
// Background jobs. Isolates COPY their inputs, so each job is a small
// plain object, and each runner is a top-level function.
// ---------------------------------------------------------------------

/// Dealer view: every hole card is known.
class _TableJob {
  final List<String> names;
  final List<List<PlayingCard>> holes;
  final List<PlayingCard> board;
  final int trials;
  const _TableJob(this.names, this.holes, this.board, this.trials);
}

TableOdds _runTableJob(_TableJob job) {
  final players = [
    for (int i = 0; i < job.names.length; i++)
      Player(job.names[i])..holeCards.addAll(job.holes[i]),
  ];
  return MultiPlayerOdds().calculate(players, job.board, trials: job.trials);
}

/// Player view: only the hero's cards are known.
class _HeroJob {
  final List<PlayingCard> hole;
  final List<PlayingCard> board;
  final int opponents;
  final int trials;
  const _HeroJob(this.hole, this.board, this.opponents, this.trials);
}

/// DSA: RANDOMIZED ALGORITHM (Monte Carlo). The opponents' cards are
/// unknown, so there is nothing to enumerate: we deal random hands for
/// them, thousands of times, and count how often the hero wins.
OddsOutcome _runHeroJob(_HeroJob job) {
  final timer = Stopwatch()..start();
  final hero = Player('You')..holeCards.addAll(job.hole);
  final mine = MultiPlayerOdds().simulateAgainstUnknown(
    hero,
    job.board,
    opponents: job.opponents,
    trials: job.trials,
  );
  timer.stop();
  // Reuse OddsOutcome so the same OddsBar widget can draw it.
  return OddsOutcome(
    result: OddsResult(wins: mine.wins, ties: mine.ties, losses: mine.losses),
    method: OddsMethod.monteCarlo,
    elapsed: timer.elapsed,
  );
}

/// The bridge between the table screen and the engine.
///
/// One game, two perspectives:
///  - DEALER view: all hands face-up, win % for every seat, leaderboard.
///  - PLAYER view: you sit at seat 0 (bottom), opponents are hidden and
///    your odds are a Monte Carlo guess against unknown hands.
class TableController extends ChangeNotifier {
  final TexasHoldemGame game;
  final bool _useIsolate;
  final int trials;

  final HandEvaluator _evaluator = HandEvaluator();

  TableView _view = TableView.dealer;

  /// Dealer view odds (every seat). Null in the player view.
  TableOdds? _odds;

  /// Player view odds (hero only). Null in the dealer view.
  OddsOutcome? _heroOutcome;

  bool _calculating = false;
  int _requestId = 0; // used to ignore out-of-date calculations
  bool _disposed = false;

  /// Tests pass useIsolate: false so everything runs in one thread.
  TableController(
    int playerCount, {
    bool useIsolate = true,
    this.trials = 20000,
    Random? random,
  })  : game = TexasHoldemGame(playerCount, random: random),
        _useIsolate = useIsolate;

  /// DSA: COMPLEXITY. One Monte Carlo trial evaluates one hand per player,
  /// so the cost is trials x players. We budget the TOTAL evaluations and
  /// divide by the players, so a 9-player table costs about the same as a
  /// 2-player one. Never more than [trials], never fewer than 2000.
  static const int _evalBudget = 40000;

  int get _effectiveTrials =>
      min(trials, max(2000, _evalBudget ~/ game.players.length));

  // ----- what the screen reads -----

  TableView get view => _view;
  TableOdds? get odds => _odds;
  OddsOutcome? get heroOutcome => _heroOutcome;
  bool get isCalculating => _calculating;
  GamePhase get phase => game.phase;
  int get handNumber => game.handsPlayed;

  /// In the player view YOU are the first seat, drawn at the bottom.
  Player get hero => game.players.first;
  bool isHero(Player p) => identical(p, hero);
  int get opponentCount => game.players.length - 1;

  /// Your best hand right now (needs 3+ board cards), or null.
  HandResult? get heroHand {
    if (game.board.length < 3) return null;
    return _evaluator.evaluate([...hero.holeCards, ...game.board]);
  }

  /// The text for the main button, following the real pace of the game.
  String get actionLabel {
    switch (game.phase) {
      case GamePhase.waiting:
        return 'Deal';
      case GamePhase.preFlop:
        return 'Deal the flop';
      case GamePhase.flop:
        return 'Deal the turn';
      case GamePhase.turn:
        return 'Deal the river';
      case GamePhase.river:
        return 'Showdown';
      case GamePhase.showdown:
        return 'Next hand';
    }
  }

  /// Odds for one seat (dealer view).
  ///
  /// The odds were computed in a background isolate, which works on COPIES
  /// of the players. So we match them by POSITION (seat index), not by
  /// object identity.
  PlayerOdds? oddsOf(Player player) {
    final o = _odds;
    if (o == null) return null;
    final seat = game.players.indexOf(player);
    return seat < 0 ? null : o.players[seat];
  }

  /// This player's share of the pot, or null if odds aren't ready.
  double? equityOf(Player player) => oddsOf(player)?.equity;

  /// What a seat on the table should show, depending on the view.
  /// Dealer view: everyone's chance. Player view: only YOUR chance;
  /// opponents show nothing.
  double? seatEquity(Player player) {
    if (_view == TableView.dealer) return equityOf(player);
    if (!isHero(player)) return null;
    return _heroOutcome?.result.equity;
  }

  /// Whose cards are face-up. The engine knows every card; the VIEW
  /// decides what to reveal. In the player view the opponents turn over
  /// only at the showdown.
  bool showCards(Player player) =>
      _view == TableView.dealer ||
      isHero(player) ||
      game.phase == GamePhase.showdown;

  // ----- the leaderboard (dealer view) -----

  String get leaderboardTitle => game.board.length >= 3
      ? 'Ranked by best hand right now'
      : 'Ranked by chance of winning';

  /// DSA: PRIORITY QUEUE. HandRanking enqueues every player with their
  /// strength as the priority and dequeues them strongest first.
  ///  - From the flop on we rank by the hand each player HOLDS.
  ///  - Before the flop nobody has a 5-card hand yet, so we rank by win
  ///    chance instead.
  List<LeaderboardRow> get leaderboard {
    if (game.phase == GamePhase.waiting) return const [];
    final winners = game.winners;

    if (game.board.length >= 3) {
      return [
        for (final r in HandRanking.byCurrentHand(game.players, game.board))
          LeaderboardRow(
            position: r.position,
            player: r.player, // real seat: no isolate was involved
            handLabel: r.hand!.rank.label,
            odds: oddsOf(r.player),
            isWinner: winners.contains(r.player),
          ),
      ];
    }

    final o = _odds;
    if (o == null) return const [];
    final rows = <LeaderboardRow>[];
    for (final r in HandRanking.byEquity(o)) {
      // GOTCHA: these players are COPIES that came back from the isolate.
      // Names are unique ("Player 1"...), so we map back to the real
      // seat by name. O(p) per lookup with p <= 9, so it costs nothing.
      final seat = game.players.firstWhere((p) => p.name == r.player.name);
      rows.add(LeaderboardRow(
        position: r.position,
        player: seat,
        odds: oddsOf(seat),
      ));
    }
    return rows;
  }

  // ----- what the screen can do -----

  /// The one button: deal a new hand, or move to the next stage.
  Future<void> primaryAction() async {
    if (game.canStartHand) {
      game.startHand();
      _odds = null; // the old odds belonged to the old cards
      _heroOutcome = null;
    } else {
      game.advance();
    }
    notifyListeners(); // show the new cards immediately
    await _recompute(); // odds follow when ready
  }

  /// Switch perspective. The two views compute different things, so the
  /// old view's numbers are thrown away and the new view's are computed.
  Future<void> setView(TableView newView) async {
    if (newView == _view) return;
    _view = newView;
    _odds = null;
    _heroOutcome = null;
    notifyListeners();
    await _recompute();
  }

  // ----- inside -----

  Future<void> _recompute() async {
    final id = ++_requestId;

    // Nothing to calculate before the first deal, and in the player view
    // at the showdown every card is revealed, so there is nothing to guess.
    final nothingToGuess = game.phase == GamePhase.waiting ||
        (_view == TableView.player && game.phase == GamePhase.showdown);
    if (nothingToGuess) {
      _heroOutcome = null;
      _calculating = false;
      notifyListeners();
      return;
    }

    _calculating = true;
    notifyListeners();

    // On the web, `compute` runs on the main thread. Give the screen a
    // moment to paint the new cards and "Calculating..." first.
    if (kIsWeb && _useIsolate) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (id != _requestId) return; // a newer request replaced this one
    }

    try {
      // `compute` runs the function in a background isolate, so the heavy
      // Monte Carlo never freezes the table.
      if (_view == TableView.dealer) {
        final job = _TableJob(
          [for (final p in game.players) p.name],
          [for (final p in game.players) List<PlayingCard>.of(p.holeCards)],
          List<PlayingCard>.of(game.board),
          _effectiveTrials,
        );
        final outcome =
            _useIsolate ? await compute(_runTableJob, job) : _runTableJob(job);
        if (id != _requestId) return; // a newer request replaced this one
        _odds = outcome;
      } else {
        final job = _HeroJob(
          List<PlayingCard>.of(hero.holeCards),
          List<PlayingCard>.of(game.board),
          opponentCount,
          _effectiveTrials,
        );
        final outcome =
            _useIsolate ? await compute(_runHeroJob, job) : _runHeroJob(job);
        if (id != _requestId) return;
        _heroOutcome = outcome;
      }
    } catch (_) {
      if (id != _requestId) return;
      if (_view == TableView.dealer) {
        _odds = null;
      } else {
        _heroOutcome = null;
      }
    }
    _calculating = false;
    notifyListeners();
  }

  // If the user leaves the screen while an isolate is still running, its
  // result must not try to notify a controller that no longer exists.
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }
}