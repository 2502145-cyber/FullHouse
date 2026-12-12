import 'hand_evaluator.dart';
import 'models/card.dart';
import 'models/player.dart';
import 'multi_player_odds.dart';
import 'structures/priority_queue.dart';

/// One line of the leaderboard.
class RankedPlayer {
  /// 1 = best. Players with equal strength SHARE a position, and the next
  /// position is skipped (1, 1, 3), like in a real competition.
  final int position;
  final Player player;

  /// Their best hand right now (set when ranking by current hand).
  final HandResult? hand;

  /// Their share of the pot (set when ranking by win chance).
  final double? equity;

  const RankedPlayer({
    required this.position,
    required this.player,
    this.hand,
    this.equity,
  });
}

class _HandEntry {
  final Player player;
  final HandResult hand;
  _HandEntry(this.player, this.hand);
}

/// The leaderboard for the dealer/audience screen.
///
/// DSA: PRIORITY QUEUE. Every player is enqueued with their strength as
/// the priority. Dequeuing everyone returns them from strongest to
/// weakest, with no sorting code written by hand.
///   Cost: p enqueues + p dequeues, each O(log p) => O(p log p) total.
class HandRanking {
  static final HandEvaluator _evaluator = HandEvaluator();

  /// Rank players by the best hand they hold RIGHT NOW (hole cards plus
  /// the board so far). Needs at least the flop (5 cards total), so
  /// before the flop it returns an empty list. Use [byEquity] then.
  static List<RankedPlayer> byCurrentHand(
    List<Player> players,
    List<PlayingCard> board,
  ) {
    if (board.length < 3) return const [];

    final entries = [
      for (final p in players)
        _HandEntry(p, _evaluator.evaluate([...p.holeCards, ...board])),
    ];

    return _rank<_HandEntry>(
      entries,
      (a, b) => a.hand.compareTo(b.hand),
      (position, e) =>
          RankedPlayer(position: position, player: e.player, hand: e.hand),
    );
  }

  /// Rank players by their chance of winning (works at every stage,
  /// including pre-flop).
  static List<RankedPlayer> byEquity(TableOdds odds) {
    return _rank<PlayerOdds>(
      odds.players,
      (a, b) => _compareDoubles(a.equity, b.equity),
      (position, o) => RankedPlayer(
        position: position,
        player: o.player,
        equity: o.equity,
      ),
    );
  }

  /// Shared ranking routine: enqueue everyone, dequeue in priority order,
  /// and give equal items the same position.
  static List<RankedPlayer> _rank<T>(
    List<T> items,
    int Function(T a, T b) compare,
    RankedPlayer Function(int position, T item) build,
  ) {
    // DSA: PRIORITY QUEUE (backed by a max-heap).
    final queue = PriorityQueue<T>(compare);
    for (final item in items) {
      queue.enqueue(item);
    }

    final result = <RankedPlayer>[];
    late T previous;
    bool hasPrevious = false;
    int index = 0;
    int position = 0;

    while (!queue.isEmpty) {
      final item = queue.dequeue(); // strongest remaining player
      index++;
      // A new position only when strictly weaker than the previous one.
      if (!hasPrevious || compare(item, previous) != 0) position = index;
      result.add(build(position, item));
      previous = item;
      hasPrevious = true;
    }
    return result;
  }

  /// Doubles from simulation: treat tiny differences as equal.
  static int _compareDoubles(double a, double b) =>
      (a - b).abs() < 1e-9 ? 0 : a.compareTo(b);
}