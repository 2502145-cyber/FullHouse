import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/hand_ranking.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/models/hand_rank.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/engine/multi_player_odds.dart';
import 'package:full_house/engine/structures/priority_queue.dart';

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

void main() {
  group('PriorityQueue', () {
    test('the highest priority leaves first, whenever it arrived', () {
      final q = PriorityQueue<int>((a, b) => a.compareTo(b));
      for (final v in [5, 1, 9, 3]) {
        q.enqueue(v);
      }
      expect(q.peek(), 9);
      final out = <int>[];
      while (!q.isEmpty) {
        out.add(q.dequeue());
      }
      expect(out, [9, 5, 3, 1]);
    });

    test('dequeue from an empty queue throws', () {
      final q = PriorityQueue<int>((a, b) => a.compareTo(b));
      expect(() => q.dequeue(), throwsStateError);
    });
  });

  group('ranking by current hand', () {
    test('players come out from strongest to weakest', () {
      final a = seat('A', 'Ah Ad'); // pair of aces
      final b = seat('B', 'Kh Kd'); // pair of kings
      final c = seat('C', '7h 2c'); // two pair
      final ranked = HandRanking.byCurrentHand(
          [a, b, c], cards('2d 7s 9s Jh 3c'));

      expect(ranked.map((r) => r.player.name), ['C', 'A', 'B']);
      expect(ranked.map((r) => r.position), [1, 2, 3]);
      expect(ranked.first.hand!.rank, HandRank.twoPair);
    });

    test('equal hands share a position, the next one skips (1, 1, 3)', () {
      final a = seat('A', 'Ah Kd');
      final b = seat('B', 'As Kc');
      final c = seat('C', '8h 3c');
      final ranked = HandRanking.byCurrentHand(
          [c, a, b], cards('Qc Jd 9h 5s 2d'));

      expect(ranked.map((r) => r.position), [1, 1, 3]);
      expect(ranked.last.player.name, 'C');
    });

    test('before the flop there is no hand to rank', () {
      final a = seat('A', 'Ah Ad');
      final b = seat('B', 'Kh Kd');
      expect(HandRanking.byCurrentHand([a, b], []), isEmpty);
      expect(HandRanking.byCurrentHand([a, b], cards('2c 7d')), isEmpty);
    });
  });

  group('ranking by win chance', () {
    test('equities come out highest first', () {
      final players = [
        seat('A', 'Ah Kh'),
        seat('B', 'Qs Qd'),
        seat('C', '7c 7d'),
      ];
      final odds = MultiPlayerOdds().calculate(players, cards('Jh 2c 9s 4d'));
      final ranked = HandRanking.byEquity(odds);

      expect(ranked.length, 3);
      expect(ranked.first.position, 1);
      for (int i = 1; i < ranked.length; i++) {
        expect(ranked[i - 1].equity! >= ranked[i].equity!, true);
      }
    });
  });
}