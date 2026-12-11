import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/exact_odds.dart';
import 'package:full_house/engine/models/card.dart';

/// Same helper as the evaluator test: 'As Kh' -> [A♠, K♥].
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

void main() {
  final odds = ExactOdds();

  group('combinatorics', () {
    test('n choose k', () {
      expect(ExactOdds.choose(5, 2), 10);
      expect(ExactOdds.choose(52, 5), 2598960); // all 5-card hands
    });

    test('scenario counts match the proposal table', () {
      expect(ExactOdds.scenarioCount(5), 990); // river
      expect(ExactOdds.scenarioCount(4), 45540); // turn
      expect(ExactOdds.scenarioCount(3), 1070190); // flop
      expect(ExactOdds.scenarioCount(0), 2097572400); // pre-flop
    });
  });

  group('river (990 scenarios)', () {
    test('holding the royal flush wins every scenario', () {
      final r = odds.calculate(cards('Ah Kh'), cards('Qh Jh Th 2c 3d'));
      expect(r.wins, 990);
      expect(r.ties, 0);
      expect(r.losses, 0);
    });

    test('when the board is the best hand, everything is a tie', () {
      // Board is a royal flush in hearts. Hero holds no hearts.
      final r = odds.calculate(cards('2c 3d'), cards('Ah Kh Qh Jh Th'));
      expect(r.ties, 990);
    });
  });

  group('turn (45,540 scenarios)', () {
    test('every scenario is counted, probabilities add to 1', () {
      final r = odds.calculate(cards('Ah Kh'), cards('Qh Jh 2c 9d'));
      expect(r.total, 45540);
      expect(r.winProbability + r.tieProbability + r.lossProbability,
          closeTo(1.0, 1e-9));
    });
  });

  group('flop (1,070,190 scenarios)', () {
    test('every scenario is counted, and we time it', () {
      final timer = Stopwatch()..start();
      final r = odds.calculate(cards('Ah Kh'), cards('Qh Jh 2c'));
      timer.stop();

      expect(r.total, 1070190);
      // ignore: avoid_print
      print('FLOP RESULT: $r');
      // ignore: avoid_print
      print('FLOP TIME: ${timer.elapsedMilliseconds} ms');
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  group('guards', () {
    test('pre-flop is refused: too many scenarios', () {
      expect(() => odds.calculate(cards('Ah Kh'), []), throwsArgumentError);
    });

    test('duplicate cards are rejected', () {
      expect(() => odds.calculate(cards('Ah Kh'), cards('Ah Jh 2c')),
          throwsArgumentError);
    });

    test('hero must have exactly 2 cards', () {
      expect(() => odds.calculate(cards('Ah'), cards('Qh Jh 2c')),
          throwsArgumentError);
    });
  });
}