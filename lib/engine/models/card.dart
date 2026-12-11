/// The four suits. Each one knows its own symbol for printing.
enum Suit {
  clubs('♣'),
  diamonds('♦'),
  hearts('♥'),
  spades('♠');

  final String symbol;
  const Suit(this.symbol);
}

/// One playing card.
/// Rank is a plain number: 2-10 as is, 11=J, 12=Q, 13=K, 14=A.
///
/// DSA: Ranks are stored as integers, not strings. This means comparing
/// two cards, sorting cards, and checking for straights (5 ranks in a row)
/// all become simple integer maths, which is O(1) per comparison.
class PlayingCard {
  final int rank;
  final Suit suit;

  const PlayingCard(this.rank, this.suit);

  /// Human-readable rank: 11 -> 'J', 14 -> 'A', etc.
  String get rankLabel {
    switch (rank) {
      case 11:
        return 'J';
      case 12:
        return 'Q';
      case 13:
        return 'K';
      case 14:
        return 'A';
      default:
        return rank.toString();
    }
  }

  @override
  String toString() => '$rankLabel${suit.symbol}';

  // DSA: HASH MAP SUPPORT.
  // A hash map (or Set) finds a key in two steps:
  //   1. hashCode  -> which "bucket" to look in
  //   2. ==        -> is this the exact same key?
  // Without these two overrides, two separate K♠ objects would count as
  // different keys, and the hash map would break. With them, K♠ is always
  // ONE key, so lookups stay O(1) on average.
  @override
  bool operator ==(Object other) =>
      other is PlayingCard && other.rank == rank && other.suit == suit;

  @override
  int get hashCode => Object.hash(rank, suit);
}