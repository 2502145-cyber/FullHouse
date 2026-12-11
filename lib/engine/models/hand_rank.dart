/// The 10 poker hand categories, ordered weakest to strongest.
///
/// DSA: ORDERED ENUM.
/// Every enum value has an index (highCard = 0 ... royalFlush = 9).
/// So "which hand is stronger?" is just comparing two integers, O(1).
/// Later, this index is the KEY the max-heap uses to find the winner:
/// the hand with the highest rank index floats to the top.
enum HandRank {
  highCard('High Card'),
  pair('Pair'),
  twoPair('Two Pair'),
  threeOfAKind('Three of a Kind'),
  straight('Straight'),
  flush('Flush'),
  fullHouse('Full House'),
  fourOfAKind('Four of a Kind'),
  straightFlush('Straight Flush'),
  royalFlush('Royal Flush');

  final String label;
  const HandRank(this.label);
}