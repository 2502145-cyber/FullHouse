import 'dart:math';

import '../models/player.dart';
import '../structures/event_queue.dart';
import '../structures/player_circle.dart';
import '../texas_holdem_game.dart';
import 'betting_action.dart';

/// Chips, a pot and betting rounds, sitting on top of TexasHoldemGame.
///
/// The game deals the CARDS; this class runs the MONEY (play chips only).
///
/// Rules of this version, chosen to be simple and explainable:
///  - Equal starting stacks, fixed blinds.
///  - NO SIDE POTS. Instead nobody may bet more than the shortest stack
///    still in the hand can match, so every bet can always be called.
///  - A player who cannot cover the big blind leaves the table when the
///    next hand is about to start.
///  - Heads-up (2 players): the dealer posts the small blind and acts
///    first before the flop, like real poker.
class BettingTable {
  final TexasHoldemGame game;
  final int smallBlind;
  final int bigBlind;

  /// DSA: HASH MAP, player -> chips. Players have no ==, so the key is
  /// the player's identity. Lookup and update are O(1).
  final Map<Player, int> _stack = {};

  /// DSA: HASH MAP, player -> chips put in during THIS betting round.
  final Map<Player, int> _streetBet = {};

  /// DSA: HASH SET. Players who still have to act in this round. When
  /// someone raises, everybody else goes back into this set. The round
  /// ends when the set is empty.
  Set<Player> _toAct = {};

  /// DSA: CIRCULAR LINKED LIST of the players who can still act this
  /// round. The "dealer" pointer is reused as the "whose turn" pointer.
  ///  - After a check/call/raise we move the pointer one seat on.
  ///  - After a fold (or going all-in) the player is REMOVED from the
  ///    circle, and remove() hands the pointer to the next seat. The
  ///    turn passes on with no special-case code.
  PlayerCircle? _turn;

  Player? _actor;
  int _pot = 0;
  int _currentBet = 0; // the bet everyone must match this round
  int _lastRaiseSize = 0; // the minimum a raise must add
  HandOutcome? _outcome;
  bool _tableOver = false;

  BettingTable(
    int playerCount, {
    int startingStack = 1000,
    List<int>? stacks, // optional: a different stack for each seat
    this.smallBlind = 10,
    this.bigBlind = 20,
    Random? random,
  }) : game = TexasHoldemGame(playerCount, random: random) {
    if (smallBlind <= 0 || bigBlind < smallBlind) {
      throw ArgumentError('Blinds must satisfy 0 < small <= big');
    }
    if (stacks != null && stacks.length != playerCount) {
      throw ArgumentError('Give one stack per player');
    }
    for (int i = 0; i < game.players.length; i++) {
      final player = game.players[i];
      _stack[player] = stacks?[i] ?? startingStack;
      _streetBet[player] = 0;
    }
  }

  // ----- what the screens read -----

  List<Player> get players => game.players;

  /// Everyone who has left the table (they ran out of chips).
  List<Player> get eliminated =>
      [for (final p in _stack.keys) if (!game.players.contains(p)) p];

  int chipsOf(Player player) => _stack[player] ?? 0;
  int streetBetOf(Player player) => _streetBet[player] ?? 0;
  int get pot => _pot;
  int get currentBet => _currentBet;

  /// Whose turn it is, or null when nobody is betting.
  Player? get actor => _actor;

  /// How the last hand ended (null before the first hand finishes).
  HandOutcome? get outcome => _outcome;

  bool get isTableOver => _tableOver;
  Player? get champion =>
      _tableOver && game.players.length == 1 ? game.players.first : null;

  bool get canStartHand => !_tableOver && game.canStartHand;

  /// Every chip in the game: stacks + pot. It must NEVER change; the
  /// tests check it after every hand.
  int get totalChips => _stack.values.fold(0, (a, b) => a + b) + _pot;

  /// What the player to act may do right now.
  ActionOptions get options {
    final p = _actor;
    if (p == null) throw StateError('Nobody is to act right now');

    final stack = _stack[p]!;
    final bet = _streetBet[p]!;
    final toCall = min(_currentBet - bet, stack);

    // The most this player may raise TO: their own all-in, but never more
    // than the shortest stack in the hand could match (no side pots).
    final maxTo = min(_raiseCap(p), bet + stack);
    final canRaise = maxTo > _currentBet;
    final minTo = min(_currentBet + _lastRaiseSize, maxTo);

    return ActionOptions(
      canCheck: toCall == 0,
      toCall: toCall,
      canRaise: canRaise,
      minRaiseTo: minTo,
      maxRaiseTo: maxTo,
    );
  }

  // ----- what the table can do -----

  /// Start the next hand: clear out broke players, deal the cards, post
  /// the blinds and open the pre-flop betting.
  void startHand() {
    if (_tableOver) throw StateError('The table is over');
    if (!game.canStartHand) throw StateError('A hand is already in progress');

    // Players who cannot cover the big blind leave the table.
    // (game.players is a copy, so removing while looping is safe.)
    for (final p in game.players) {
      if (_stack[p]! < bigBlind) {
        game.log(EventType.bust,
            '${p.name} cannot cover the big blind and leaves the table');
        game.removePlayer(p); // DSA: circular list delete
      }
    }
    if (game.players.length < TexasHoldemGame.minPlayers) {
      _tableOver = true;
      _actor = null;
      _turn = null;
      return;
    }

    game.startHand();

    _pot = 0;
    _outcome = null;
    _currentBet = 0;
    for (final p in game.players) {
      _streetBet[p] = 0;
    }

    // Blinds. turnOrder = [left of dealer, ..., dealer].
    final order = game.turnOrder;
    final headsUp = order.length == 2;
    final sb = headsUp ? order[1] : order[0];
    final bb = headsUp ? order[0] : order[1];
    _post(sb, smallBlind, 'small');
    _post(bb, bigBlind, 'big');
    _currentBet = bigBlind;
    _lastRaiseSize = bigBlind;

    // Before the flop the first to act is the seat after the big blind
    // (3rd in turn order). Heads-up it is the dealer (2nd in turn order).
    if (_ableCount() >= 2) {
      _beginStreet(headsUp ? 1 : 2);
    } else {
      _nextStreet(); // everybody else is all-in: just run the board out
    }
  }

  /// The player whose turn it is does [action].
  void act(PlayerAction action) {
    final p = _actor;
    final circle = _turn;
    if (p == null || circle == null) {
      throw StateError('Nobody is to act right now');
    }

    final o = options; // checked BEFORE we change anything
    bool leavesCircle = false;

    switch (action.type) {
      case ActionType.fold:
        game.fold(p);
        _toAct.remove(p);
        leavesCircle = true;
        game.log(EventType.action, '${p.name} folds');
      case ActionType.check:
        if (!o.canCheck) {
          throw ArgumentError('${p.name} cannot check: ${o.toCall} to call');
        }
        _toAct.remove(p);
        game.log(EventType.action, '${p.name} checks');
      case ActionType.call:
        if (o.canCheck) {
          throw ArgumentError('${p.name} has nothing to call, use check');
        }
        _pay(p, o.toCall);
        _toAct.remove(p);
        game.log(EventType.action, '${p.name} calls ${o.toCall}');
      case ActionType.raise:
        final to = action.amount;
        if (!o.canRaise) {
          throw ArgumentError('${p.name} cannot raise right now');
        }
        if (to < o.minRaiseTo || to > o.maxRaiseTo) {
          throw ArgumentError(
              'Raise must be between ${o.minRaiseTo} and ${o.maxRaiseTo}, '
              'got $to');
        }
        final verb = _currentBet == 0 ? 'bets' : 'raises to';
        final before = _currentBet;
        _pay(p, to - _streetBet[p]!);
        _lastRaiseSize = max(_lastRaiseSize, to - before);
        _currentBet = to;
        // A raise reopens the action: everybody else must answer it.
        _toAct = {
          for (final q in circle.playersFromDealer())
            if (!identical(q, p) && _canAct(q)) q,
        };
        game.log(EventType.action, '${p.name} $verb $to');
    }

    // Folded players, and players who just put in their last chip, can't
    // act any more: take them out of the circle (the turn passes on).
    if (_stack[p]! == 0) leavesCircle = true;
    if (leavesCircle) {
      circle.remove(p);
    } else {
      circle.advanceDealer();
    }
    _afterAction();
  }

  // ----- inside -----

  /// In the hand and holding chips (so able to bet).
  bool _canAct(Player p) => !game.isFolded(p) && _stack[p]! > 0;
  int _ableCount() => game.players.where(_canAct).length;

  /// The highest total this player could raise TO so that EVERY other
  /// player in the hand can still match it. This is what lets us skip
  /// side pots: no bet is ever bigger than someone's whole stack.
  int _raiseCap(Player p) {
    int cap = 1 << 30;
    for (final q in game.playersInHand) {
      if (identical(q, p)) continue;
      cap = min(cap, _streetBet[q]! + _stack[q]!);
    }
    return cap;
  }

  void _pay(Player p, int amount) {
    _stack[p] = _stack[p]! - amount;
    _streetBet[p] = _streetBet[p]! + amount;
    _pot += amount;
  }

  void _post(Player p, int amount, String name) {
    final paid = min(amount, _stack[p]!);
    _pay(p, paid);
    game.log(EventType.blind, '${p.name} posts the $name blind ($paid)');
  }

  /// Open a betting round. [startIndex] says where to start in turn
  /// order (0 = left of the dealer).
  void _beginStreet(int startIndex) {
    final order = game.turnOrder;
    final rotated = [...order.skip(startIndex), ...order.take(startIndex)];
    final able = [for (final p in rotated) if (_canAct(p)) p];

    // DSA: CIRCULAR LIST. The first player added holds the pointer, so
    // the first to act goes first.
    final circle = PlayerCircle();
    for (final p in able) {
      circle.add(p);
    }
    _turn = circle;
    _toAct = able.toSet();
    _actor = circle.dealer;
  }

  /// After every action: end the hand, end the round, or pass the turn.
  void _afterAction() {
    final inHand = game.playersInHand;
    if (inHand.length == 1) {
      // Everybody else folded: the last player takes the pot.
      game.closeHandEarly(inHand.first);
      _payout([inHand.first], handName: null);
      return;
    }
    if (_toAct.isEmpty) {
      _nextStreet();
      return;
    }

    // The pointer already sits on the next seat. Skip anyone who has
    // nothing left to answer (a safety net, bounded by the table size).
    final circle = _turn!;
    Player? next = circle.dealer;
    int guard = 0;
    while (next != null && !_toAct.contains(next) && guard < 20) {
      circle.advanceDealer();
      next = circle.dealer;
      guard++;
    }
    _actor = next;
  }

  /// DSA: FINITE STATE MACHINE (the street). Close this round and deal
  /// the next street. If fewer than two players can still bet (the rest
  /// are all-in), nobody can act, so keep dealing until the showdown.
  void _nextStreet() {
    _turn = null;
    _actor = null;
    for (final p in _streetBet.keys.toList()) {
      _streetBet[p] = 0;
    }
    _currentBet = 0;
    _lastRaiseSize = bigBlind;

    while (true) {
      game.advance(); // flop -> turn -> river -> showdown
      if (game.phase == GamePhase.showdown) {
        _payout(game.winners, handName: game.showdown!.hand.rank.label);
        return;
      }
      if (_ableCount() >= 2) {
        _beginStreet(0); // after the flop the first to act is left of dealer
        return;
      }
    }
  }

  /// Pay the pot to the winner(s). A split pot is divided evenly, and
  /// any odd chips go to the winners closest to the dealer's left.
  void _payout(List<Player> winners, {required String? handName}) {
    // DSA: SORTING. Order the winners by seat so the odd chip is handed
    // out the same way every time.
    final order = game.turnOrder;
    final sorted = List<Player>.of(winners)
      ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));

    final share = _pot ~/ sorted.length;
    int leftover = _pot % sorted.length;

    final payouts = <Player, int>{};
    for (final w in sorted) {
      final extra = leftover > 0 ? 1 : 0;
      if (leftover > 0) leftover--;
      payouts[w] = share + extra;
      _stack[w] = _stack[w]! + share + extra;
    }

    _outcome = HandOutcome(
      winners: sorted,
      pot: _pot,
      payouts: payouts,
      handName: handName,
    );

    final names = sorted.map((p) => p.name).join(' & ');
    if (handName == null) {
      game.log(EventType.payout, '$names wins $_pot (everyone else folded)');
    } else if (sorted.length == 1) {
      game.log(EventType.payout, '$names wins $_pot with $handName');
    } else {
      game.log(EventType.payout, 'Split pot $_pot: $names ($handName)');
    }

    _pot = 0;
    for (final p in _streetBet.keys.toList()) {
      _streetBet[p] = 0;
    }
    _currentBet = 0;
    _turn = null;
    _actor = null;
  }
}