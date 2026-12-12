import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/engine/multi_player_odds.dart';
import 'package:full_house/engine/odds_calculator.dart';
import 'package:full_house/engine/texas_holdem_game.dart';

List<PlayingCard> cards(String text) {
  const ranks = {
    '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, '7': 7, '8': 8, '9': 9,
    'T': 10, 'J': 11, 'Q': 12, 'K': 13, 'A': 14,
  };
  const suits = {
    'c': Suit.clubs, 'd': Suit.diamonds, 'h': Suit.hearts, 's': Suit.spades,
  };
  return text
      .split(' ')
      .map((t) => PlayingCard(ranks[t[0]]!, suits[t[1]]!))
      .toList();
}

Player seat(String name, String hole) =>
    Player(name)..holeCards.addAll(cards(hole));

double equitySum(TableOdds o) => o.players.fold(0.0, (s, p) => s + p.equity);

void main() {
  final odds = MultiPlayerOdds(random: Random(1));

  group('dealer view (all hands known)', () {
    test('river: the better hand takes the only scenario', () {
      final a = seat('A', 'Ah Ad');
      final b = seat('B', 'Kh Kd');
      final r = odds.calculate([a, b], cards('2c 7d 9s Jh 3c'));
      expect(r.method, OddsMethod.exact);
      expect(r.scenarios, 1);
      expect(r.players[0].wins, 1);
      expect(r.players[1].losses, 1);
    });

    test('equal hands split: each gets half', () {
      final a = seat('A', 'Ah Kd');
      final b = seat('B', 'As Kc');
      final r = odds.calculate([a, b], cards('Qc Jd 9h 5s 2d'));
      expect(r.players[0].ties, 1);
      expect(r.players[0].equity, 0.5);
      expect(r.players[1].equity, 0.5);
    });

    test('turn with 3 players: 42 boards, equities add up to 1', () {
      final players = [
        seat('A', 'Ah Kh'),
        seat('B', 'Qs Qd'),
        seat('C', '7c 7d'),
      ];
      final r = odds.calculate(players, cards('Jh 2c 9s 4d'));
      expect(r.method, OddsMethod.exact);
      expect(r.scenarios, 42); // 52 - 6 hole - 4 board = 42 cards left
      expect(equitySum(r), closeTo(1.0, 1e-9));
    });

    test('flop with 4 players: 820 boards, exact', () {
      final players = [
        seat('A', 'Ah Kh'),
        seat('B', 'Qs Qd'),
        seat('C', '7c 7d'),
        seat('D', '9h 8h'),
      ];
      final r = odds.calculate(players, cards('Jh 2c 5s'));
      expect(r.method, OddsMethod.exact);
      expect(r.scenarios, 820); // C(41, 2)
      expect(equitySum(r), closeTo(1.0, 1e-9));
    });

    test('pre-flop with 9 players falls back to Monte Carlo', () {
      final players = [
        seat('P1', 'Ah Ad'), seat('P2', 'Kh Kd'), seat('P3', 'Qh Qd'),
        seat('P4', 'Jh Jd'), seat('P5', 'Th Td'), seat('P6', '9h 9d'),
        seat('P7', '8h 8d'), seat('P8', '7h 7d'), seat('P9', '6h 6d'),
      ];
      final r = odds.calculate(players, [], trials: 2000);
      expect(r.method, OddsMethod.monteCarlo);
      expect(r.scenarios, 2000);
      expect(equitySum(r), closeTo(1.0, 1e-9));
    });

    test('pocket aces vs pocket kings pre-flop is about 82/18', () {
      final a = seat('A', 'Ah Ad');
      final b = seat('B', 'Kh Kd');
      final r = MultiPlayerOdds(random: Random(7))
          .calculate([a, b], [], trials: 30000);
      expect(r.players[0].equity, inInclusiveRange(0.78, 0.86));
    });

    test('a low limit forces Monte Carlo even on the river', () {
      final a = seat('A', 'Ah Ad');
      final b = seat('B', 'Kh Kd');
      final r = odds.calculate([a, b], cards('2c 7d 9s Jh 3c'),
          trials: 300, exactLimit: 0);
      expect(r.method, OddsMethod.monteCarlo);
      expect(r.players[0].wins, 300);
    });

    test('bad input is rejected', () {
      final a = seat('A', 'Ah Kd');
      expect(() => odds.calculate([a], []), throwsArgumentError);
      expect(() => odds.calculate([a, seat('B', 'Ah Qc')], []),
          throwsArgumentError); // Ah twice
      expect(() => odds.calculate([a, Player('B')..holeCards.add(cards('2c')[0])], []),
          throwsArgumentError); // B has one card
      expect(() => odds.calculate([a, seat('B', 'Qs Qd')], cards('2c 7d')),
          throwsArgumentError); // board of 2
    });

    test('agrees with the real game: the showdown winner has all the equity',
        () {
      for (final n in [2, 5, 9]) {
        for (int seed = 0; seed < 5; seed++) {
          final game = TexasHoldemGame(n, random: Random(seed))..startHand();

          // On the flop the equities of all players must add up to 1.
          game.advance();
          final flop = odds.calculate(game.players, game.board);
          expect(equitySum(flop), closeTo(1.0, 1e-9));

          // At the showdown the result is certain.
          while (game.canAdvance) {
            game.advance();
          }
          final river = odds.calculate(game.players, game.board);
          for (final p in river.players) {
            final expected = game.winners.contains(p.player)
                ? 1 / game.winners.length
                : 0.0;
            expect(p.equity, closeTo(expected, 1e-9));
          }
        }
      }
    });
  });

  group('player view (opponents unknown)', () {
    test('a royal flush beats any number of unknown opponents', () {
      final hero = seat('Me', 'Ah Kh');
      final r = odds.simulateAgainstUnknown(hero, cards('Qh Jh Th 2c 3d'),
          opponents: 3, trials: 500);
      expect(r.wins, 500);
    });

    test('pocket aces: more opponents means worse odds', () {
      final hero = seat('Me', 'Ah Ad');
      final mc = MultiPlayerOdds(random: Random(3));
      final vs1 = mc.simulateAgainstUnknown(hero, [], opponents: 1, trials: 20000);
      final vs8 = mc.simulateAgainstUnknown(hero, [], opponents: 8, trials: 20000);
      expect(vs1.equity, inInclusiveRange(0.82, 0.88));
      expect(vs8.equity, inInclusiveRange(0.28, 0.42));
      expect(vs1.equity, greaterThan(vs8.equity));
    });

    test('bad input is rejected', () {
      final hero = seat('Me', 'Ah Ad');
      expect(() => odds.simulateAgainstUnknown(hero, [], opponents: 0),
          throwsArgumentError);
      expect(() => odds.simulateAgainstUnknown(hero, [], opponents: 9),
          throwsArgumentError);
    });
  });
}