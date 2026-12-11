import 'dart:math';

import 'models/card.dart';
import 'structures/card_stack.dart';

/// A 52-card deck. This one class uses three DSA ideas:
///
/// DSA: ARRAY. `_cards` is a List, which is a dynamic array. Cards sit
///   next to each other in memory, so reading or swapping any position
///   by index is O(1). Shuffling needs exactly that.
/// DSA: FISHER-YATES SHUFFLE in shuffle().
/// DSA: STACK. `_dealt` remembers every dealt card so undo() works.
class Deck {
  // DSA: ARRAY. The "top" of the deck is the END of the list, so dealing
  // (removeLast) is O(1). If the top were index 0, every deal would have
  // to shift all remaining cards left, which is O(n).
  final List<PlayingCard> _cards = [];

  // DSA: STACK of dealt cards (last dealt = first undone).
  final CardStack _dealt = CardStack();

  final Random _random;

  /// Pass a seeded Random (e.g. Random(42)) in tests to get repeatable shuffles.
  Deck({Random? random}) : _random = random ?? Random() {
    reset();
  }

  int get remaining => _cards.length;

  /// A read-only view of the cards still in the deck.
  List<PlayingCard> get cards => List.unmodifiable(_cards);

  /// Rebuild a fresh, ordered 52-card deck.
  /// Complexity: O(52), which is a constant, so effectively O(1).
  void reset() {
    _cards.clear();
    _dealt.clear();
    for (final suit in Suit.values) {
      for (int rank = 2; rank <= 14; rank++) {
        _cards.add(PlayingCard(rank, suit));
      }
    }
  }

  /// DSA: FISHER-YATES SHUFFLE.
  ///
  /// How it works: walk from the LAST position down to position 1. At each
  /// position i, pick a random position j between 0 and i (inclusive) and
  /// swap the two cards. The part of the deck after i is now "locked in"
  /// and never touched again.
  ///
  /// Complexity: O(n). One pass, one swap per position.
  ///
  /// Why it's fair: position 51 has 52 choices, position 50 has 51, and so
  /// on, giving 52 x 51 x 50 x ... x 1 = 52! outcomes. Each of the 52!
  /// possible deck orders is produced by exactly one sequence of choices,
  /// so every ordering is equally likely.
  ///
  /// Why the naive shuffle is wrong: "swap every card with a random
  /// position out of all 52" has 52^52 possible paths. That number can't
  /// be divided evenly into 52! orderings, so some orderings come up more
  /// often than others. That's a biased shuffle.
  void shuffle() {
    for (int i = _cards.length - 1; i >= 1; i--) {
      final j = _random.nextInt(i + 1); // random number from 0 to i
      // Swap using array indexing, which is O(1).
      final temp = _cards[i];
      _cards[i] = _cards[j];
      _cards[j] = temp;
    }
  }

  /// Take the top card and PUSH it on the dealt stack.
  /// Complexity: O(1) (removeLast on an array + push on a stack).
  PlayingCard deal() {
    if (_cards.isEmpty) throw StateError('Deck is empty');
    final card = _cards.removeLast();
    _dealt.push(card); // DSA: STACK push
    return card;
  }

  /// DSA: STACK pop. Undo the most recent deal by taking the top card off
  /// the dealt stack and putting it back on top of the deck.
  /// Complexity: O(1).
  PlayingCard undo() {
    if (_dealt.isEmpty) throw StateError('Nothing to undo');
    final card = _dealt.pop(); // DSA: STACK pop (LIFO gives us the latest deal)
    _cards.add(card);
    return card;
  }
}