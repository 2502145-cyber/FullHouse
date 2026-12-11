import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/deck.dart';

void main() {
  test('a new deck has 52 unique cards', () {
    final deck = Deck();
    expect(deck.remaining, 52);
    expect(deck.cards.toSet().length, 52);
  });

  test('shuffle keeps all 52 unique cards', () {
    final deck = Deck()..shuffle();
    expect(deck.remaining, 52);
    expect(deck.cards.toSet().length, 52);
  });

  test('same seed gives the same shuffle', () {
    final a = Deck(random: Random(42))..shuffle();
    final b = Deck(random: Random(42))..shuffle();
    expect(a.cards, b.cards);
  });

  test('deal removes a card from the deck', () {
    final deck = Deck()..shuffle();
    deck.deal();
    expect(deck.remaining, 51);
  });

  test('undo puts the same card back', () {
    final deck = Deck()..shuffle();
    final card = deck.deal();
    final returned = deck.undo();
    expect(returned, card);
    expect(deck.remaining, 52);
  });

  test('dealing from an empty deck throws', () {
    final deck = Deck();
    for (int i = 0; i < 52; i++) {
      deck.deal();
    }
    expect(() => deck.deal(), throwsStateError);
  });
}