import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/deck.dart';
import 'package:full_house/engine/hand_evaluator.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/models/hand_rank.dart';

/// Turns text like 'As Kh Td' into cards, so tests are easy to read.
/// Ranks: 2-9, T, J, Q, K, A. Suits: c, d, h, s.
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
  final evaluator = HandEvaluator();

  group('categories', () {
    test('royal flush', () {
      expect(evaluator.evaluate(cards('As Ks Qs Js Ts')).rank,
          HandRank.royalFlush);
    });

    test('ace-low straight flush has 5 as its top card', () {
      final r = evaluator.evaluate(cards('As 2s 3s 4s 5s'));
      expect(r.rank, HandRank.straightFlush);
      expect(r.tiebreakers, [5]);
    });

    test('four of a kind', () {
      final r = evaluator.evaluate(cards('Kh Kd Kc Ks 2h'));
      expect(r.rank, HandRank.fourOfAKind);
      expect(r.tiebreakers, [13, 2]);
    });

    test('full house', () {
      final r = evaluator.evaluate(cards('Kh Kd Kc 4s 4d'));
      expect(r.rank, HandRank.fullHouse);
      expect(r.tiebreakers, [13, 4]);
    });

    test('flush', () {
      expect(evaluator.evaluate(cards('Ah 9h 7h 4h 2h')).rank, HandRank.flush);
    });

    test('straight', () {
      expect(evaluator.evaluate(cards('9c 8d 7h 6s 5c')).rank, HandRank.straight);
    });

    test('ace-low straight (wheel)', () {
      final r = evaluator.evaluate(cards('Ac 2d 3h 4s 5c'));
      expect(r.rank, HandRank.straight);
      expect(r.tiebreakers, [5]);
    });

    test('straights do NOT wrap around', () {
      expect(evaluator.evaluate(cards('Qc Kd Ac 2h 3s')).rank, HandRank.highCard);
    });

    test('three of a kind', () {
      expect(evaluator.evaluate(cards('Qc Qd Qh 8s 3c')).rank,
          HandRank.threeOfAKind);
    });

    test('two pair', () {
      final r = evaluator.evaluate(cards('Jc Jd 4h 4s 9c'));
      expect(r.rank, HandRank.twoPair);
      expect(r.tiebreakers, [11, 4, 9]);
    });

    test('pair', () {
      final r = evaluator.evaluate(cards('9c 9d Ah 5s 2c'));
      expect(r.rank, HandRank.pair);
      expect(r.tiebreakers, [9, 14, 5, 2]);
    });

    test('high card', () {
      expect(evaluator.evaluate(cards('Ac Jd 9h 5s 2c')).rank, HandRank.highCard);
    });
  });

  group('comparing hands', () {
    test('a full house beats a flush', () {
      final fh = evaluator.evaluate(cards('Kh Kd Kc 4s 4d'));
      final fl = evaluator.evaluate(cards('Ah 9h 7h 4h 2h'));
      expect(fh.compareTo(fl), greaterThan(0));
    });

    test('same pair: the kicker decides', () {
      final a = evaluator.evaluate(cards('Ah Ad Kc 5s 2d'));
      final b = evaluator.evaluate(cards('As Ac Qc 5h 2c'));
      expect(a.compareTo(b), greaterThan(0));
    });

    test('identical strength is a tie', () {
      final a = evaluator.evaluate(cards('Ah Kd 9c 5s 2d'));
      final b = evaluator.evaluate(cards('Ac Ks 9h 5d 2c'));
      expect(a.compareTo(b), 0);
    });
  });

  group('7-card hands (the real Hold\'em case)', () {
    test('two sets of trips make a full house', () {
      final r = evaluator.evaluate(cards('Kh Kd Kc 9s 9d 9c 2h'));
      expect(r.rank, HandRank.fullHouse);
      expect(r.tiebreakers, [13, 9]);
    });

    test('three pairs: top two pairs, third pair is the kicker', () {
      final r = evaluator.evaluate(cards('Ah Ad Kc Ks Qd Qh 2c'));
      expect(r.rank, HandRank.twoPair);
      expect(r.tiebreakers, [14, 13, 12]);
    });

    test('six suited cards: flush uses the top five', () {
      final r = evaluator.evaluate(cards('Ah Kh 9h 7h 4h 2h Qc'));
      expect(r.rank, HandRank.flush);
      expect(r.tiebreakers, [14, 13, 9, 7, 4]);
    });

    test('straight flush hidden inside 7 cards', () {
      final r = evaluator.evaluate(cards('Ah 9h 8h 7h 6h 5h Kc'));
      expect(r.rank, HandRank.straightFlush);
      expect(r.tiebreakers, [9]);
    });

    test('straight with a pair mixed in', () {
      final r = evaluator.evaluate(cards('9c 9d 8h 7s 6c 5d 2h'));
      expect(r.rank, HandRank.straight);
      expect(r.tiebreakers, [9]);
    });
  });

  test('rejects fewer than 5 cards', () {
    expect(() => evaluator.evaluate(cards('Ah Kd 9c')), throwsArgumentError);
  });

  // THE BIG ONE: run the evaluator on all 2,598,960 possible 5-card hands
  // and compare the counts with the known poker frequencies.
  test(
    'all 2,598,960 five-card hands match the known poker frequencies',
    () {
      final deck = Deck().cards; // 52 cards in order
      final counts = List<int>.filled(HandRank.values.length, 0);

      for (int a = 0; a < 48; a++) {
        for (int b = a + 1; b < 49; b++) {
          for (int c = b + 1; c < 50; c++) {
            for (int d = c + 1; d < 51; d++) {
              for (int e = d + 1; e < 52; e++) {
                final result = evaluator.evaluate(
                    [deck[a], deck[b], deck[c], deck[d], deck[e]]);
                counts[result.rank.index]++;
              }
            }
          }
        }
      }

      expect(counts[HandRank.royalFlush.index], 4);
      expect(counts[HandRank.straightFlush.index], 36);
      expect(counts[HandRank.fourOfAKind.index], 624);
      expect(counts[HandRank.fullHouse.index], 3744);
      expect(counts[HandRank.flush.index], 5108);
      expect(counts[HandRank.straight.index], 10200);
      expect(counts[HandRank.threeOfAKind.index], 54912);
      expect(counts[HandRank.twoPair.index], 123552);
      expect(counts[HandRank.pair.index], 1098240);
      expect(counts[HandRank.highCard.index], 1302540);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}