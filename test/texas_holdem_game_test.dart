import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/hand_evaluator.dart';
import 'package:full_house/engine/structures/event_queue.dart';
import 'package:full_house/engine/texas_holdem_game.dart';

/// Start a hand and play it through to the showdown.
void playHand(TexasHoldemGame game) {
  game.startHand();
  while (game.canAdvance) {
    game.advance();
  }
}

void main() {
  test('a table needs 2 to 9 players', () {
    expect(() => TexasHoldemGame(1), throwsArgumentError);
    expect(() => TexasHoldemGame(10), throwsArgumentError);
    expect(TexasHoldemGame(2).players.length, 2);
    expect(TexasHoldemGame(9).players.length, 9);
  });

  test('a new game waits for the first deal', () {
    final g = TexasHoldemGame(4);
    expect(g.phase, GamePhase.waiting);
    expect(g.board, isEmpty);
    expect(g.canStartHand, true);
    expect(g.canAdvance, false);
    expect(g.dealer.name, 'Player 1');
  });

  test('dealing gives every player 2 different cards', () {
    final g = TexasHoldemGame(6, random: Random(1))..startHand();
    expect(g.phase, GamePhase.preFlop);
    for (final p in g.players) {
      expect(p.holeCards.length, 2);
    }
    expect(g.deckRemaining, 52 - 12);
    final all = g.players.expand((p) => p.holeCards).toSet();
    expect(all.length, 12); // no card dealt twice
  });

  test('cards are dealt one at a time, clockwise, left of the dealer', () {
    final g = TexasHoldemGame(3, random: Random(1))..startHand();
    // Dealer is Player 1, so dealing starts at Player 2, Player 1 is last.
    final dealt = g.history
        .where((e) => e.type == EventType.dealHole)
        .map((e) => e.description.split(' receives').first)
        .toList();
    expect(dealt, [
      'Player 2', 'Player 3', 'Player 1',
      'Player 2', 'Player 3', 'Player 1',
    ]);
  });

  test('the hand follows the real stages and card counts', () {
    final g = TexasHoldemGame(5, random: Random(2))..startHand();

    expect(g.advance(), GamePhase.flop);
    expect(g.board.length, 3);
    expect(g.burned.length, 1);
    expect(g.deckRemaining, 52 - 10 - 4);

    expect(g.advance(), GamePhase.turn);
    expect(g.board.length, 4);
    expect(g.burned.length, 2);
    expect(g.deckRemaining, 52 - 10 - 6);

    expect(g.advance(), GamePhase.river);
    expect(g.board.length, 5);
    expect(g.burned.length, 3);
    expect(g.deckRemaining, 52 - 10 - 8);

    expect(g.advance(), GamePhase.showdown);
    expect(g.winners, isNotEmpty);
    expect(g.canAdvance, false);
    expect(() => g.advance(), throwsStateError);
  });

  test('no card appears twice in a hand (hands, board and burns)', () {
    final g = TexasHoldemGame(5, random: Random(3));
    playHand(g);
    final everyCard = <Object>{
      ...g.players.expand((p) => p.holeCards),
      ...g.board,
      ...g.burned,
    };
    expect(everyCard.length, 10 + 5 + 3);
  });

  test('you cannot start a hand while one is in progress', () {
    final g = TexasHoldemGame(3)..startHand();
    expect(() => g.startHand(), throwsStateError);
    g.advance();
    expect(() => g.startHand(), throwsStateError);
  });

  test('the dealer button moves one seat each hand and wraps around', () {
    final g = TexasHoldemGame(3, random: Random(4));
    final dealers = <String>[];
    for (int i = 0; i < 4; i++) {
      playHand(g);
      dealers.add(g.dealer.name);
    }
    expect(dealers, ['Player 1', 'Player 2', 'Player 3', 'Player 1']);
  });

  test('a new hand clears the old cards', () {
    final g = TexasHoldemGame(4, random: Random(5));
    playHand(g);
    g.startHand();
    expect(g.board, isEmpty);
    expect(g.burned, isEmpty);
    expect(g.showdown, isNull);
    expect(g.deckRemaining, 52 - 8);
  });

  test('the winners really have the best hand (many random games)', () {
    final evaluator = HandEvaluator();
    for (int players = 2; players <= 9; players++) {
      for (int seed = 0; seed < 10; seed++) {
        final g = TexasHoldemGame(players, random: Random(seed));
        playHand(g);

        final hands = {
          for (final p in g.players)
            p: evaluator.evaluate([...p.holeCards, ...g.board]),
        };
        final best = hands.values.reduce((a, b) => a.compareTo(b) >= 0 ? a : b);

        for (final p in g.players) {
          if (g.winners.contains(p)) {
            expect(hands[p]!.compareTo(best), 0);
          } else {
            expect(hands[p]!.compareTo(best), lessThan(0));
          }
        }
      }
    }
  });

  test('the history log tells the story of the hand in order', () {
    final g = TexasHoldemGame(3, random: Random(6));
    playHand(g);
    final log = g.history;
    expect(log.first.type, EventType.newHand);
    expect(log.last.type, EventType.showdown);
    // The log never reveals which hole card went to which player.
    final holeLines = log.where((e) => e.type == EventType.dealHole);
    for (final e in holeLines) {
      expect(e.description, endsWith('receives a hole card'));
    }
  });
}