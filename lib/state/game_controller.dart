import 'package:flutter/foundation.dart';

import '../engine/models/card.dart';
import '../engine/models/player.dart';
import '../engine/odds_calculator.dart';
import '../engine/structures/card_stack.dart';
import '../engine/structures/event_queue.dart';
import '../engine/structures/history_list.dart';
import '../engine/structures/player_circle.dart';

/// Everything an isolate needs to compute odds. It is COPIED to the
/// background worker, so the worker never shares memory with the UI.
class _OddsJob {
  final List<PlayingCard> hero;
  final List<PlayingCard> board;
  final int trials;
  const _OddsJob(this.hero, this.board, this.trials);
}

/// Must be a top-level function so an isolate can run it.
OddsOutcome _runOddsJob(_OddsJob job) =>
    OddsCalculator().calculate(job.hero, job.board, trials: job.trials);

/// The bridge between the screens and the engine.
/// The UI calls addCard / undo / newHand and listens for changes;
/// it never does any poker maths itself.
class GameController extends ChangeNotifier {
  final bool _useIsolate;
  final int trials;

  /// Tests pass useIsolate: false so everything runs in one thread.
  GameController({bool useIsolate = true, this.trials = 10000})
      : _useIsolate = useIsolate {
    // DSA: CIRCULAR LINKED LIST. Two seats; the dealer button flips
    // between them each hand with no wrap-around code.
    _table
      ..add(_hero)
      ..add(_opponent);
  }

  final Player _hero = Player('You');
  final Player _opponent = Player('Opponent');
  final PlayerCircle _table = PlayerCircle();

  final List<PlayingCard> _board = [];

  // DSA: STACK. Every card the user picks is pushed here, so "undo" always
  // removes the MOST RECENT pick (last in, first out).
  final CardStack _pickOrder = CardStack();

  // DSA: QUEUE + LINKED LIST. Events enter the queue in order (FIFO) and
  // are moved to the history log in the same order.
  final EventQueue _events = EventQueue();
  final HistoryList _history = HistoryList();

  OddsOutcome? _odds;
  bool _calculating = false;
  int _requestId = 0; // used to ignore out-of-date calculations

  // ----- what the UI reads -----

  List<PlayingCard> get heroCards => List.unmodifiable(_hero.holeCards);
  List<PlayingCard> get board => List.unmodifiable(_board);
  OddsOutcome? get odds => _odds;
  bool get isCalculating => _calculating;
  bool get canUndo => !_pickOrder.isEmpty;
  String get dealerName => _table.dealer?.name ?? '';
  List<GameEvent> get history => _history.toList();

  /// DSA: HASH SET. All cards already in play. A Set answers
  /// "is this card used?" in O(1), so the card picker can grey it out.
  Set<PlayingCard> get usedCards => {..._hero.holeCards, ..._board};
  bool isUsed(PlayingCard card) => usedCards.contains(card);

  String get stage {
    if (_hero.holeCards.length < 2) return 'Pick your 2 cards';
    switch (_board.length) {
      case 0:
        return 'Pre-flop';
      case 3:
        return 'Flop';
      case 4:
        return 'Turn';
      case 5:
        return 'River';
      default:
        return 'Pick all 3 flop cards';
    }
  }

  // ----- what the UI can do -----

  /// Add a card. The first 2 go to your hand, the next 5 to the board.
  Future<void> addCard(PlayingCard card) async {
    if (isUsed(card)) return; // a card can only exist once

    if (_hero.holeCards.length < 2) {
      _hero.holeCards.add(card);
      _record(EventType.dealHole, 'You: $card');
    } else if (_board.length < 5) {
      _board.add(card);
      _record(EventType.dealBoard, 'Board: $card');
    } else {
      return; // table is full
    }

    _pickOrder.push(card); // DSA: STACK push
    notifyListeners(); // show the card immediately
    await _recompute(); // odds follow when ready
  }

  /// Take back the most recently picked card.
  Future<void> undo() async {
    if (_pickOrder.isEmpty) return;
    final card = _pickOrder.pop(); // DSA: STACK pop gives the latest pick
    if (!_board.remove(card)) _hero.holeCards.remove(card);
    _record(EventType.undo, 'Undo $card');
    notifyListeners();
    await _recompute();
  }

  /// Clear the table and move the dealer button.
  void newHand() {
    _hero.holeCards.clear();
    _board.clear();
    _pickOrder.clear();
    _odds = null;
    _calculating = false;
    _requestId++; // any calculation still running is now out of date
    _table.advanceDealer(); // DSA: CIRCULAR LIST, button moves one seat
    _record(EventType.newHand, 'New hand. Dealer: $dealerName');
    notifyListeners();
  }

  // ----- inside -----

  /// DSA: QUEUE -> LINKED LIST. Put the event in the queue, then process
  /// the queue front to back, moving each event to the history log.
  void _record(EventType type, String text) {
    _events.enqueue(GameEvent(type, text));
    while (!_events.isEmpty) {
      _history.append(_events.dequeue());
    }
  }

  Future<void> _recompute() async {
    final id = ++_requestId;
    final heroCards = List<PlayingCard>.of(_hero.holeCards);
    final boardCards = List<PlayingCard>.of(_board);

    // We need 2 hole cards, and a board of 0, 3, 4 or 5 cards.
    final ready =
        heroCards.length == 2 && const {0, 3, 4, 5}.contains(boardCards.length);
    if (!ready) {
      _odds = null;
      _calculating = false;
      notifyListeners();
      return;
    }

    _calculating = true;
    notifyListeners();

    try {
      final job = _OddsJob(heroCards, boardCards, trials);
      // `compute` runs the function in a background isolate, so heavy
      // Monte Carlo runs never freeze the screen.
      final outcome =
          _useIsolate ? await compute(_runOddsJob, job) : _runOddsJob(job);

      if (id != _requestId) return; // a newer request replaced this one
      _odds = outcome;
    } catch (_) {
      if (id != _requestId) return;
      _odds = null;
    }
    _calculating = false;
    notifyListeners();
  }
}