import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/models/card.dart';
import '../engine/models/player.dart';
import '../engine/multi_player_odds.dart';
import '../engine/texas_holdem_game.dart';

/// What the background isolate needs. It is COPIED to the worker, so the
/// worker never shares memory with the UI.
class _TableJob {
  final List<String> names;
  final List<List<PlayingCard>> holes;
  final List<PlayingCard> board;
  final int trials;
  const _TableJob(this.names, this.holes, this.board, this.trials);
}

/// Top-level so an isolate can run it. It rebuilds the players from the
/// copied data and asks the engine for everyone's odds.
TableOdds _runTableJob(_TableJob job) {
  final players = [
    for (int i = 0; i < job.names.length; i++)
      Player(job.names[i])..holeCards.addAll(job.holes[i]),
  ];
  return MultiPlayerOdds().calculate(players, job.board, trials: job.trials);
}

/// The bridge between the table screen and the engine.
/// The screen taps one button; the controller advances the game and
/// refreshes everyone's odds.
class TableController extends ChangeNotifier {
  final TexasHoldemGame game;
  final bool _useIsolate;
  final int trials;

  TableOdds? _odds;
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

  // ----- what the screen reads -----

  TableOdds? get odds => _odds;
  bool get isCalculating => _calculating;
  GamePhase get phase => game.phase;
  int get handNumber => game.handsPlayed;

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

  /// This player's share of the pot, or null if odds aren't ready.
  ///
  /// The odds were computed in a background isolate, which works on COPIES
  /// of the players. So we match them by POSITION (seat index), not by
  /// object identity.
  double? equityOf(Player player) {
    final o = _odds;
    if (o == null) return null;
    final seat = game.players.indexOf(player);
    return seat < 0 ? null : o.players[seat].equity;
  }

  // ----- what the screen can do -----

  /// The one button: deal a new hand, or move to the next stage.
  Future<void> primaryAction() async {
    if (game.canStartHand) {
      game.startHand();
      _odds = null; // the old odds belonged to the old cards
    } else {
      game.advance();
    }
    notifyListeners(); // show the new cards immediately
    await _recompute(); // odds follow when ready
  }

  // ----- inside -----

  Future<void> _recompute() async {
    final id = ++_requestId;

    final job = _TableJob(
      [for (final p in game.players) p.name],
      [for (final p in game.players) List<PlayingCard>.of(p.holeCards)],
      List<PlayingCard>.of(game.board),
      trials,
    );

    _calculating = true;
    notifyListeners();

    try {
      // `compute` runs the function in a background isolate, so the heavy
      // pre-flop Monte Carlo never freezes the table.
      final outcome =
          _useIsolate ? await compute(_runTableJob, job) : _runTableJob(job);
      if (id != _requestId) return; // a newer request replaced this one
      _odds = outcome;
    } catch (_) {
      if (id != _requestId) return;
      _odds = null;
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