import 'models/card.dart';
import 'models/hand_rank.dart';

/// The answer the evaluator gives back: a category plus tiebreakers.
///
/// Tiebreakers are the ranks that matter, most important first:
///   Full house K-K-K-4-4  -> [13, 4]        (trips rank, then pair rank)
///   Pair of 9s, A-7-3     -> [9, 14, 7, 3]  (pair rank, then kickers)
///
/// DSA: Comparing two hands is a LEXICOGRAPHIC comparison, the same way a
/// dictionary orders words: look at the first item, and only if it ties
/// look at the next. Cost is O(k) where k <= 5, so effectively O(1).
class HandResult implements Comparable<HandResult> {
  final HandRank rank;
  final List<int> tiebreakers;

  HandResult(this.rank, this.tiebreakers);

  @override
  int compareTo(HandResult other) {
    // Step 1: compare categories using the enum index (flush beats straight).
    if (rank.index != other.rank.index) {
      return rank.index.compareTo(other.rank.index);
    }
    // Step 2: same category, so walk the tiebreakers left to right.
    for (int i = 0; i < tiebreakers.length && i < other.tiebreakers.length; i++) {
      if (tiebreakers[i] != other.tiebreakers[i]) {
        return tiebreakers[i].compareTo(other.tiebreakers[i]);
      }
    }
    return 0; // exact tie (a split pot in real poker)
  }

  bool operator >(HandResult other) => compareTo(other) > 0;
  bool operator <(HandResult other) => compareTo(other) < 0;

  @override
  String toString() => '${rank.label} $tiebreakers';
}

/// Decides the best poker hand hidden inside 5, 6 or 7 cards.
///
/// DSA: HASH MAPS do the heavy lifting. Instead of comparing every card
/// with every other card (O(n^2)), we count ranks and suits in ONE pass
/// (O(n)). After counting, spotting pairs, trips, quads and flushes is
/// just reading numbers from the map.
class HandEvaluator {
  HandResult evaluate(List<PlayingCard> cards) {
    if (cards.length < 5 || cards.length > 7) {
      throw ArgumentError('Need 5 to 7 cards, got ${cards.length}');
    }

    // ---------- STEP 1: count everything in one pass ----------
    // DSA: HASH MAP #1, rank -> how many cards have that rank.
    //   {13: 3, 4: 2} means three Kings and two 4s.
    // DSA: HASH MAP #2, suit -> list of ranks in that suit.
    //   Lets us detect a flush (5+ cards in one suit) instantly.
    // Each lookup/insert is O(1) on average, so the whole loop is O(n).
    final Map<int, int> rankCounts = {};
    final Map<Suit, List<int>> suitRanks = {};
    for (final card in cards) {
      rankCounts[card.rank] = (rankCounts[card.rank] ?? 0) + 1;
      suitRanks.putIfAbsent(card.suit, () => []).add(card.rank);
    }

    // Distinct ranks, highest first. DSA: SORTING. At most 7 items, so the
    // sort cost is constant, but this is where "sorting" earns its place.
    final List<int> distinct = rankCounts.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    // Split ranks into groups by how many times they appear.
    // Because `distinct` is sorted high to low, each group is too.
    final quads = <int>[];
    final trips = <int>[];
    final pairs = <int>[];
    for (final rank in distinct) {
      final count = rankCounts[rank]!;
      if (count == 4) {
        quads.add(rank);
      } else if (count == 3) {
        trips.add(rank);
      } else if (count == 2) {
        pairs.add(rank);
      }
    }

    // Find a flush: any suit holding 5 or more cards.
    List<int>? flushRanks;
    for (final ranks in suitRanks.values) {
      if (ranks.length >= 5) {
        flushRanks = List.of(ranks)..sort((a, b) => b.compareTo(a));
      }
    }

    // ---------- STEP 2: check categories, strongest first ----------
    // The first match wins, so order matters.

    // Straight flush / royal flush: a straight INSIDE the flush suit.
    if (flushRanks != null) {
      final high = _straightHigh(flushRanks.toSet());
      if (high != null) {
        return high == 14
            ? HandResult(HandRank.royalFlush, [14])
            : HandResult(HandRank.straightFlush, [high]);
      }
    }

    // Four of a kind: [quad rank, best kicker].
    if (quads.isNotEmpty) {
      return HandResult(HandRank.fourOfAKind,
          [quads.first, ..._kickers(distinct, {quads.first}, 1)]);
    }

    // Full house: trips plus a pair. With 7 cards a SECOND set of trips can
    // act as the pair (K-K-K-9-9-9 is kings full of nines), so the pair
    // comes from the leftover trips and pairs, whichever is higher.
    if (trips.isNotEmpty && (trips.length >= 2 || pairs.isNotEmpty)) {
      final pairSource = [...trips.skip(1), ...pairs]
        ..sort((a, b) => b.compareTo(a));
      return HandResult(HandRank.fullHouse, [trips.first, pairSource.first]);
    }

    // Flush: the top 5 cards of the suit.
    if (flushRanks != null) {
      return HandResult(HandRank.flush, flushRanks.take(5).toList());
    }

    // Straight.
    final straightHigh = _straightHigh(distinct.toSet());
    if (straightHigh != null) {
      return HandResult(HandRank.straight, [straightHigh]);
    }

    // Three of a kind: [trip rank, 2 best kickers].
    if (trips.isNotEmpty) {
      return HandResult(HandRank.threeOfAKind,
          [trips.first, ..._kickers(distinct, {trips.first}, 2)]);
    }

    // Two pair: [high pair, low pair, best kicker]. With 7 cards you can
    // hold THREE pairs; we take the top two and the third pair's rank is
    // allowed to be the kicker.
    if (pairs.length >= 2) {
      return HandResult(HandRank.twoPair, [
        pairs[0],
        pairs[1],
        ..._kickers(distinct, {pairs[0], pairs[1]}, 1),
      ]);
    }

    // One pair: [pair rank, 3 best kickers].
    if (pairs.length == 1) {
      return HandResult(HandRank.pair,
          [pairs.first, ..._kickers(distinct, {pairs.first}, 3)]);
    }

    // Nothing at all: the 5 highest cards.
    return HandResult(HandRank.highCard, distinct.take(5).toList());
  }

  /// The best leftover ranks (kickers), skipping ranks already used.
  /// `distinctDesc` is sorted high to low, so we just take from the front.
  List<int> _kickers(List<int> distinctDesc, Set<int> exclude, int n) {
    final result = <int>[];
    for (final rank in distinctDesc) {
      if (result.length == n) break;
      if (!exclude.contains(rank)) result.add(rank);
    }
    return result;
  }

  /// Returns the top card of a 5-in-a-row straight, or null if none.
  ///
  /// DSA: HASH SET. Is rank X in this group? That's an O(1) lookup, so we
  /// can test "high, high-1, high-2, high-3, high-4 all present?" cheaply.
  ///
  /// The Ace counts as BOTH high (14) and low (1), so A-2-3-4-5 is a
  /// straight (the "wheel") with 5 as its top card. There is no
  /// wrap-around, so Q-K-A-2-3 is NOT a straight.
  int? _straightHigh(Set<int> ranks) {
    final set = Set<int>.of(ranks);
    if (set.contains(14)) set.add(1); // ace can play low

    for (int high = 14; high >= 5; high--) {
      bool allPresent = true;
      for (int i = 0; i < 5; i++) {
        if (!set.contains(high - i)) {
          allPresent = false;
          break;
        }
      }
      if (allPresent) return high;
    }
    return null;
  }
}