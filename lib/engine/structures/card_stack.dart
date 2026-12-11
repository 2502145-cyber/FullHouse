import '../models/card.dart';

/// Our own hand-built STACK.
///
/// DSA: STACK (LIFO = Last In, First Out).
/// Think of a pile of plates: you can only add to the top or take from
/// the top. We use it so the Deck can UNDO deals, because the card you
/// dealt most recently is always the first one to come back.
///
/// Complexity: push, pop and peek are all O(1). None of them ever loop
/// over the other items.
///
/// Why wrap a List instead of using one directly? A stack is a RULE about
/// how you access data (top only), not a storage type. Hiding the list
/// inside this class means nobody can sneak in and read the middle.
class CardStack {
  // The storage underneath. The END of the list is the TOP of the stack,
  // because adding/removing at the end of a list is O(1).
  final List<PlayingCard> _items = [];

  bool get isEmpty => _items.isEmpty;
  int get length => _items.length;

  /// PUSH: place a card on top. O(1).
  void push(PlayingCard card) => _items.add(card);

  /// POP: remove and return the top card. O(1).
  /// Throws if empty (this is called "stack underflow").
  PlayingCard pop() {
    if (_items.isEmpty) throw StateError('Stack is empty');
    return _items.removeLast();
  }

  /// PEEK: look at the top card without removing it. O(1).
  PlayingCard peek() {
    if (_items.isEmpty) throw StateError('Stack is empty');
    return _items.last;
  }

  void clear() => _items.clear();
}