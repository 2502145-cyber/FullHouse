import 'dart:math';

import 'deck.dart';
import 'models/card.dart';
import 'models/player.dart';
import 'structures/event_queue.dart';
import 'structures/history_list.dart';
import 'structures/player_circle.dart';
import 'winner_finder.dart';

/// The stages of one hand, in the order a real game goes through them.
///
/// DSA: FINITE STATE MACHINE. The game is always in exactly ONE phase, and
/// advance() only allows the next legal phase:
///   waiting -> preFlop -> flop -> turn -> river -> showdown -> (new hand)
/// That is how the engine "follows the pace" of real Texas Hold'em: you
/// cannot deal the turn before the flop.
enum GamePhase {
  waiting('Waiting to deal'),
  preFlop('Pre-flop'),
  flop('Flop'),
  turn('Turn'),
  river('River'),
  showdown('Showdown');

  final String label;
  const GamePhase(this.label);
}

/// One full game of Texas Hold'em at a table of 2 to 9 players.
/// The game itself acts as the DEALER: it shuffles and deals every card.
/// This class is about the flow of CARDS. Chips and betting live in
/// BettingTable, which sits on top of this class.
class TexasHoldemGame {
  static const int minPlayers = 2;
  static const int maxPlayers = 9;

  /// Fixed seating order, so the screen can draw seats in the same place
  /// every hand (even while the dealer button moves around). A player who
  /// leaves the table is removed from this list.
  final List<Player> _players = [];

  /// DSA: CIRCULAR LINKED LIST. Same players, but arranged as a circle so
  /// the dealer button and the dealing order wrap around the table with no
  /// special cases.
  final PlayerCircle _seats = PlayerCircle();

  /// DSA: ARRAY + FISHER-YATES + STACK all live inside Deck.
  final Deck _deck;

  final List<PlayingCard> _board = [];
  final List<PlayingCard> _burned = [];

  /// DSA: QUEUE -> LINKED LIST, the same event log pattern as before.
  final EventQueue _events = EventQueue();
  final HistoryList _history = HistoryList();

  final WinnerFinder _winnerFinder = WinnerFinder();

  /// DSA: HASH SET. Who has folded this hand. "Has this player folded?"
  /// is an O(1) lookup.
  final Set<Player> _folded = {};

  /// Set when everybody else folds: this player wins without a showdown.
  Player? _uncontested;

  GamePhase _phase = GamePhase.waiting;
  ShowdownResult? _showdown;
  int _handsPlayed = 0;

  /// Pass a seeded Random in tests for repeatable games.
  TexasHoldemGame(int playerCount, {Random? random})
      : _deck = Deck(random: random) {
    if (playerCount < minPlayers || playerCount > maxPlayers) {
      throw ArgumentError(
        'A table needs $minPlayers to $maxPlayers players, got $playerCount',
      );
    }
    for (int i = 1; i <= playerCount; i++) {
      final player = Player('Player $i');
      _players.add(player);
      _seats.add(player); // the first player added holds the dealer button
    }
  }

  // ----- what the screens read -----

  GamePhase get phase => _phase;
  List<Player> get players => List.unmodifiable(_players);
  List<PlayingCard> get board => List.unmodifiable(_board);
  List<PlayingCard> get burned => List.unmodifiable(_burned);
  Player get dealer => _seats.dealer!;
  int get handsPlayed => _handsPlayed;
  int get deckRemaining => _deck.remaining;
  List<GameEvent> get history => _history.toList();

  /// Null until the hand reaches a showdown (also null when everybody
  /// else folded, because nobody has to show their cards).
  ShowdownResult? get showdown => _showdown;

  /// The winner(s) of the hand: from the showdown, or the one player left
  /// after everybody else folded.
  List<Player> get winners =>
      _showdown?.winners ??
      (_uncontested == null ? const <Player>[] : [_uncontested!]);

  bool get canStartHand =>
      _phase == GamePhase.waiting || _phase == GamePhase.showdown;
  bool get canAdvance => !canStartHand;

  // ----- who is still in the hand -----

  bool isFolded(Player player) => _folded.contains(player);

  /// Everyone who has not folded, in seat order.
  List<Player> get playersInHand =>
      [for (final p in _players) if (!_folded.contains(p)) p];

  /// Seats in the order they act: the seat AFTER the dealer first, the
  /// dealer last. At the start of a hand this is also the dealing order.
  /// DSA: CIRCULAR LIST. One lap from the dealer button.
  List<Player> get turnOrder => _dealOrder();

  // ----- what the game can do -----

  /// Shuffle a fresh deck and deal 2 hole cards to every player.
  void startHand() {
    if (!canStartHand) {
      throw StateError('A hand is already in progress');
    }
    if (_players.length < minPlayers) {
      throw StateError('Need at least $minPlayers players to start a hand');
    }

    // DSA: CIRCULAR LIST. From the second hand on, the dealer button moves
    // one seat clockwise (it wraps from the last seat to the first).
    if (_handsPlayed > 0) _seats.advanceDealer();
    _handsPlayed++;

    // DSA: FISHER-YATES. A brand new deck, shuffled fairly. O(52).
    _deck.reset();
    _deck.shuffle();

    _board.clear();
    _burned.clear();
    _folded.clear();
    _uncontested = null;
    _showdown = null;
    for (final player in _players) {
      player.holeCards.clear();
    }

    _record(EventType.newHand, 'Hand #$_handsPlayed. Dealer: ${dealer.name}');

    // Real dealing: ONE card at a time, clockwise, starting with the seat
    // to the left of the dealer, and the whole circle TWICE.
    final order = _dealOrder();
    for (int round = 0; round < 2; round++) {
      for (final player in order) {
        player.holeCards.add(_deck.deal());
        // The log says WHO got a card, never WHICH card, so nothing leaks.
        _record(EventType.dealHole, '${player.name} receives a hole card');
      }
    }

    _phase = GamePhase.preFlop;
  }

  /// Move the hand to its next stage and deal what that stage needs.
  /// Returns the new phase.
  GamePhase advance() {
    switch (_phase) {
      case GamePhase.preFlop:
        _burnCard();
        _dealBoard(3, 'Flop');
        _phase = GamePhase.flop;
      case GamePhase.flop:
        _burnCard();
        _dealBoard(1, 'Turn');
        _phase = GamePhase.turn;
      case GamePhase.turn:
        _burnCard();
        _dealBoard(1, 'River');
        _phase = GamePhase.river;
      case GamePhase.river:
        _runShowdown();
        _phase = GamePhase.showdown;
      case GamePhase.waiting:
      case GamePhase.showdown:
        throw StateError('Nothing to advance. Start a new hand first.');
    }
    return _phase;
  }

  /// A player folds: they are out of this hand (their cards stay dealt,
  /// but they can no longer win).
  void fold(Player player) {
    if (canStartHand) throw StateError('No hand in progress');
    if (!_players.contains(player)) {
      throw ArgumentError('${player.name} is not at the table');
    }
    _folded.add(player);
  }

  /// Everybody else folded: close the hand right now. No more cards are
  /// dealt and there is no showdown.
  void closeHandEarly(Player winner) {
    if (canStartHand) throw StateError('No hand in progress');
    if (!_players.contains(winner)) {
      throw ArgumentError('${winner.name} is not at the table');
    }
    _uncontested = winner;
    _showdown = null;
    _phase = GamePhase.showdown; // the hand is over; a new one may start
  }

  /// A player leaves the table. Only allowed BETWEEN hands.
  /// DSA: CIRCULAR LIST DELETE. PlayerCircle.remove unlinks the seat and
  /// passes the dealer button on if the leaver was holding it.
  void removePlayer(Player player) {
    if (!canStartHand) {
      throw StateError('Players can only leave between hands');
    }
    if (!_players.remove(player)) {
      throw ArgumentError('${player.name} is not at the table');
    }
    _seats.remove(player);
  }

  /// Let other layers (betting) write lines into the same hand history.
  void log(EventType type, String text) => _record(type, text);

  // ----- inside -----

  /// Players in the order they receive cards: the seat AFTER the dealer
  /// first, the dealer last.
  /// DSA: CIRCULAR LIST. playersFromDealer() walks one lap from the
  /// button; we just move the dealer to the end of that lap.
  List<Player> _dealOrder() {
    final fromDealer = _seats.playersFromDealer();
    return [...fromDealer.skip(1), fromDealer.first];
  }

  /// Real dealers "burn" (discard) one card before the flop, turn and
  /// river, so nobody can read the next card from a marked deck.
  void _burnCard() {
    _burned.add(_deck.deal());
    _record(EventType.burn, 'Dealer burns a card');
  }

  void _dealBoard(int count, String streetName) {
    final dealt = <PlayingCard>[];
    for (int i = 0; i < count; i++) {
      dealt.add(_deck.deal());
    }
    _board.addAll(dealt);
    _record(EventType.dealBoard, '$streetName: ${dealt.join(' ')}');
  }

  /// DSA: MAX-HEAP. WinnerFinder inserts every player STILL IN THE HAND
  /// into a heap ranked by hand strength, extracts the best, and keeps
  /// extracting anyone with an equal hand (a split pot).
  void _runShowdown() {
    final result = _winnerFinder.findWinners(playersInHand, _board);
    _showdown = result;

    final names = result.winners.map((p) => p.name).join(', ');
    final text = result.winners.length == 1
        ? '$names wins with ${result.hand.rank.label}'
        : 'Split between $names with ${result.hand.rank.label}';
    _record(EventType.showdown, text);
  }

  /// DSA: QUEUE -> LINKED LIST. Events enter the queue, then move in the
  /// same order to the history log.
  void _record(EventType type, String text) {
    _events.enqueue(GameEvent(type, text));
    while (!_events.isEmpty) {
      _history.append(_events.dequeue());
    }
  }
}