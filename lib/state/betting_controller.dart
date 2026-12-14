import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/betting/betting_action.dart';
import '../engine/betting/betting_table.dart';
import '../engine/bots/bot_brain.dart';
import '../engine/models/player.dart';
import '../engine/multi_player_odds.dart';
import '../engine/texas_holdem_game.dart';
import 'table_controller.dart' show TableView;

/// One line of a bot's reasoning, for the dealer view.
class BotThought {
  final String who;
  final String style;
  final String action;
  final double equity;
  final String why; // the questions it answered in its decision tree

  const BotThought({
    required this.who,
    required this.style,
    required this.action,
    required this.equity,
    required this.why,
  });
}

/// The bridge between the "play for chips" screen and the engine.
///
/// YOU are the first seat. Every other seat is a bot. The controller runs
/// the turn loop: when it is a bot's turn it lets the bot think and act
/// (with a short pause, so you can follow), and when it is YOUR turn it
/// stops and waits for a button press. The screen only draws.
class BettingController extends ChangeNotifier {
  final BettingTable table;
  late final Player human;

  /// Pause before each bot move, in milliseconds (0 in tests).
  final int paceMs;

  /// Hand evaluations the odds display may spend per calculation.
  final int oddsBudget;

  final Random _rng;
  final Map<Player, BotBrain> _brains = {};
  final Map<Player, String> _lastAction = {};
  final Map<Player, double> _equity = {};
  final List<BotThought> _thoughts = [];

  TableView _view = TableView.player;
  bool _disposed = false;
  int _runId = 0; // used to stop an out-of-date turn loop
  int _equityId = 0; // used to ignore out-of-date odds
  String _streetKey = '';
  String _oddsKey = '';
  String? _error;

  BettingController(
    int playerCount, {
    int startingStack = 1000,
    this.paceMs = 700,
    int botBudget = 6000,
    this.oddsBudget = 16000,
    Random? random,
  })  : _rng = random ?? Random(),
        table = BettingTable(
          playerCount,
          startingStack: startingStack,
          random: random,
        ) {
    human = table.players.first; // fixed now, before anyone can leave
    // Every other seat gets a bot; the personalities take turns.
    for (int i = 1; i < table.players.length; i++) {
      _brains[table.players[i]] = BotBrain(
        BotStyle.all[(i - 1) % BotStyle.all.length],
        trialBudget: botBudget,
        minTrials: 100,
        random: Random(_rng.nextInt(1 << 30)),
      );
    }
  }

  // ----- what the screen reads -----

  TableView get view => _view;
  String? get error => _error;
  List<Player> get players => table.players;
  GamePhase get phase => table.game.phase;
  int get pot => table.pot;
  List<BotThought> get thoughts => List.unmodifiable(_thoughts);

  bool get humanIsOut => !table.players.contains(human);
  bool get humanToAct =>
      table.actor != null && identical(table.actor, human);
  ActionOptions? get humanOptions => humanToAct ? table.options : null;

  bool get canDeal => table.canStartHand;
  String get dealLabel =>
      table.game.handsPlayed == 0 ? 'Deal' : 'Next hand';

  String nameOf(Player p) => identical(p, human) ? 'You' : p.name;

  /// Who to highlight as a winner (only once the hand is over).
  List<Player> get winners => phase == GamePhase.showdown
      ? (table.outcome?.winners ?? const <Player>[])
      : const <Player>[];

  /// A seat's win chance. Dealer view: everyone still in. Player view:
  /// only you.
  double? seatEquity(Player p) =>
      table.game.isFolded(p) ? null : _equity[p];

  /// The ENGINE knows every card; the VIEW decides what to reveal.
  bool showCards(Player p) {
    if (_view == TableView.dealer || identical(p, human)) return true;
    if (phase != GamePhase.showdown) return false;
    final o = table.outcome;
    // At a showdown the players still in the hand turn their cards over.
    // If everybody else folded, nobody has to show anything.
    return o != null && !o.uncontested && !table.game.isFolded(p);
  }

  /// The small text under a seat: the last action, or (dealer view) the
  /// bot's personality.
  String? statusOf(Player p) {
    final a = _lastAction[p];
    if (a != null) return a;
    if (_view == TableView.dealer) return _brains[p]?.style.name;
    return null;
  }

  String? get resultText {
    final o = table.outcome;
    if (o == null || phase != GamePhase.showdown) return null;
    final who = o.winners.map(nameOf).join(' & ');
    final youWin = o.winners.any((w) => identical(w, human));
    if (o.uncontested) {
      return '${youWin ? 'You win' : '$who wins'} ${o.pot} chips '
          '(everyone else folded)';
    }
    if (o.winners.length == 1) {
      return '${youWin ? 'You win' : '$who wins'} ${o.pot} chips '
          'with ${o.handName}';
    }
    return 'Split pot of ${o.pot}: $who (${o.handName})';
  }

  String get status {
    if (table.isTableOver) {
      final champ = table.champion;
      if (champ == null) return 'The table is over';
      return identical(champ, human)
          ? 'You win the table!'
          : '${champ.name} wins the table';
    }
    final a = table.actor;
    if (a != null) {
      if (identical(a, human)) {
        final toCall = table.options.toCall;
        return toCall > 0
            ? 'Your turn: $toCall to call'
            : 'Your turn: check or bet';
      }
      return '${nameOf(a)} is thinking...';
    }
    return resultText ?? 'Press Deal to start';
  }

  // ----- what the screen can do -----

  /// Deal a new hand, then let the bots play until it is your turn (or
  /// the hand ends).
  Future<void> nextHand() async {
    if (!table.canStartHand) return;
    _error = null;
    _lastAction.clear();
    _thoughts.clear();
    _equity.clear();
    _oddsKey = '';

    table.startHand();
    _syncStreet();
    notifyListeners(); // show the new cards immediately

    await _refreshEquity();
    await _run();
  }

  /// YOU act (fold, check, call or raise).
  Future<void> act(PlayerAction action) async {
    if (!humanToAct) return;
    final label = _labelFor(action);
    try {
      table.act(action);
    } on ArgumentError catch (e) {
      // The engine checks everything BEFORE changing anything, so a bad
      // raise leaves the table untouched and it is still your turn.
      _error = '${e.message}';
      notifyListeners();
      return;
    }
    _error = null;
    _lastAction[human] = label;
    _syncStreet();
    notifyListeners();

    await _refreshEquity();
    await _run();
  }

  /// Switch between the dealer view and the player view.
  Future<void> setView(TableView newView) async {
    if (newView == _view) return;
    _view = newView;
    _equity.clear();
    _oddsKey = '';
    notifyListeners();
    await _refreshEquity();
  }

  // ----- inside -----

  /// The turn loop: bots act until it is the human's turn or the hand
  /// is over. Each call gets a new id, and an older loop that wakes up
  /// from its pause stops by itself when it sees it has been replaced.
  Future<void> _run() async {
    final id = ++_runId;
    while (!_disposed && id == _runId) {
      final p = table.actor;
      if (p == null) break; // the hand is over
      if (identical(p, human)) break; // wait for the buttons

      notifyListeners(); // "Player 3 is thinking..."
      final pause = (humanIsOut || table.game.isFolded(human))
          ? min(paceMs, 250) // nothing to follow: speed up
          : paceMs;
      await Future<void>.delayed(Duration(milliseconds: pause));
      if (_disposed || id != _runId) return;

      final brain = _brains[p]!;
      final decision = brain.think(table);
      final label = _labelFor(decision.action);
      _thoughts.insert(
        0,
        BotThought(
          who: nameOf(p),
          style: brain.style.name,
          action: label,
          equity: decision.equity,
          why: decision.explanation,
        ),
      );
      if (_thoughts.length > 40) _thoughts.removeLast();

      table.act(decision.action);
      _lastAction[p] = label;
      _syncStreet();
      notifyListeners();

      await _refreshEquity();
    }
    if (!_disposed) notifyListeners();
  }

  /// The text shown under a seat. Must be called BEFORE the action is
  /// applied, while the actor and the bet to match are still known.
  String _labelFor(PlayerAction a) {
    switch (a.type) {
      case ActionType.fold:
        return 'Fold';
      case ActionType.check:
        return 'Check';
      case ActionType.call:
        return 'Call ${table.options.toCall}';
      case ActionType.raise:
        return '${table.currentBet == 0 ? 'Bet' : 'Raise to'} ${a.amount}';
    }
  }

  /// A new street means a new betting round: clear the old action labels
  /// (but folded players stay folded).
  void _syncStreet() {
    final key = '${table.game.handsPlayed}:${table.game.phase.index}';
    if (key != _streetKey) {
      _streetKey = key;
      _lastAction.removeWhere((_, label) => label != 'Fold');
    }
  }

  /// Refresh the win chances, but only when they can actually change:
  /// a new hand, a new street, or somebody folding.
  /// DSA: RANDOMIZED ALGORITHM (Monte Carlo) for the pre-flop, exact
  /// enumeration for small scenario counts, the same engine as before.
  Future<void> _refreshEquity() async {
    final game = table.game;
    final inHand = game.playersInHand;
    final phase = game.phase;

    final handOver =
        phase == GamePhase.showdown || phase == GamePhase.waiting;
    if (handOver || inHand.length < 2) {
      _equity.clear();
      _oddsKey = '';
      return;
    }

    final key = '${game.handsPlayed}:${phase.index}:${inHand.length}';
    if (key == _oddsKey) return;
    _oddsKey = key;

    final id = ++_equityId;
    // Let the screen paint the new cards before the heavy maths starts.
    await Future<void>.delayed(const Duration(milliseconds: 30));
    if (_disposed || id != _equityId) return;

    final result = <Player, double>{};
    final odds = MultiPlayerOdds(random: _rng);
    if (_view == TableView.dealer) {
      // Dealer view: every hand is known, so we can rate everyone.
      final t = odds.calculate(
        inHand,
        game.board,
        trials: max(200, oddsBudget ~/ inHand.length),
      );
      for (final o in t.players) {
        result[o.player] = o.equity;
      }
    } else if (inHand.contains(human)) {
      // Player view: only YOUR cards are known.
      final mine = odds.simulateAgainstUnknown(
        human,
        game.board,
        opponents: inHand.length - 1,
        trials: max(200, oddsBudget ~/ inHand.length),
      );
      result[human] = mine.equity;
    }

    _equity
      ..clear()
      ..addAll(result);
    notifyListeners();
  }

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