import 'hand_evaluator.dart';
import 'models/card.dart';
import 'models/player.dart';
import 'structures/max_heap.dart';

/// A player paired with their best hand, so the heap can rank them.
class _Ranked {
  final Player player;
  final HandResult hand;
  _Ranked(this.player, this.hand);
}

/// Who won, and with what. More than one winner means a split pot.
class ShowdownResult {
  final List<Player> winners;
  final HandResult hand;
  ShowdownResult(this.winners, this.hand);
}

/// Finds the winner at showdown.
///
/// DSA: MAX-HEAP. Every player is inserted with their hand strength; the
/// strongest hand comes out on top. Total cost for p players:
///   p inserts x O(log p)  +  extractions x O(log p).
class WinnerFinder {
  final HandEvaluator _evaluator;

  WinnerFinder({HandEvaluator? evaluator})
      : _evaluator = evaluator ?? HandEvaluator();

  ShowdownResult findWinners(List<Player> players, List<PlayingCard> board) {
    if (players.isEmpty) throw ArgumentError('No players');

    // The heap compares players by their HandResult (category, then
    // tiebreakers), the comparison we built in Wave 2.
    final heap = MaxHeap<_Ranked>((a, b) => a.hand.compareTo(b.hand));
    for (final player in players) {
      final hand = _evaluator.evaluate([...player.holeCards, ...board]);
      heap.insert(_Ranked(player, hand));
    }

    // The top of the heap is a winner...
    final best = heap.extractMax();
    final winners = [best.player];

    // ...and anyone with an exactly equal hand is a co-winner (split pot).
    while (!heap.isEmpty && heap.peek().hand.compareTo(best.hand) == 0) {
      winners.add(heap.extractMax().player);
    }
    return ShowdownResult(winners, best.hand);
  }
}