import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/odds_calculator.dart';
import 'package:full_house/state/game_controller.dart';

PlayingCard card(String t) {
  const ranks = {
    '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, '7': 7, '8': 8, '9': 9,
    'T': 10, 'J': 11, 'Q': 12, 'K': 13, 'A': 14,
  };
  const suits = {
    'c': Suit.clubs, 'd': Suit.diamonds, 'h': Suit.hearts, 's': Suit.spades,
  };
  return PlayingCard(ranks[t[0]]!, suits[t[1]]!);
}

GameController makeController() =>
    GameController(useIsolate: false, trials: 2000);

void main() {
  test('starts empty with no odds', () {
    final c = makeController();
    expect(c.stage, 'Pick your 2 cards');
    expect(c.odds, isNull);
    expect(c.canUndo, false);
  });

  test('first 2 cards go to the hand, next ones to the board', () async {
    final c = makeController();
    await c.addCard(card('Ah'));
    await c.addCard(card('Kh'));
    await c.addCard(card('Qh'));
    expect(c.heroCards.length, 2);
    expect(c.board.length, 1);
  });

  test('pre-flop odds appear once both hole cards are chosen', () async {
    final c = makeController();
    await c.addCard(card('Ah'));
    expect(c.odds, isNull); // only one card so far
    await c.addCard(card('Ad'));
    expect(c.stage, 'Pre-flop');
    expect(c.odds, isNotNull);
    expect(c.odds!.method, OddsMethod.monteCarlo);
  });

  test('a half-finished flop shows no odds', () async {
    final c = makeController();
    for (final t in ['Ah', 'Kh', 'Qh']) {
      await c.addCard(card(t));
    }
    expect(c.stage, 'Pick all 3 flop cards');
    expect(c.odds, isNull);
  });

  test('duplicate cards are ignored', () async {
    final c = makeController();
    await c.addCard(card('Ah'));
    await c.addCard(card('Ah'));
    expect(c.heroCards.length, 1);
    expect(c.isUsed(card('Ah')), true);
  });

  test('river holds the royal flush: exact odds say 100% win', () async {
    final c = makeController();
    for (final t in ['Ah', 'Kh', 'Qh', 'Jh', 'Th', '2c', '3d']) {
      await c.addCard(card(t));
    }
    expect(c.stage, 'River');
    expect(c.odds!.method, OddsMethod.exact);
    expect(c.odds!.result.winProbability, 1.0);
  });

  test('undo removes the most recent card (stack order)', () async {
    final c = makeController();
    for (final t in ['Ah', 'Kh', 'Qh', 'Jh', 'Th']) {
      await c.addCard(card(t));
    }
    expect(c.board.length, 3);
    await c.undo();
    expect(c.board.length, 2);
    expect(c.board.last, card('Jh'));
    await c.undo();
    await c.undo();
    await c.undo(); // removes Kh from the hand
    expect(c.heroCards, [card('Ah')]);
  });

  test('history logs events in order', () async {
    final c = makeController();
    await c.addCard(card('Ah'));
    await c.addCard(card('Kh'));
    await c.undo();
    final texts = c.history.map((e) => e.description).toList();
    expect(texts, ['You: A♥', 'You: K♥', 'Undo K♥']);
  });

  test('new hand clears the table and moves the dealer button', () async {
    final c = makeController();
    expect(c.dealerName, 'You');
    await c.addCard(card('Ah'));
    c.newHand();
    expect(c.heroCards, isEmpty);
    expect(c.odds, isNull);
    expect(c.dealerName, 'Opponent');
    c.newHand();
    expect(c.dealerName, 'You'); // wrapped around
  });
}