import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/engine/structures/event_queue.dart';
import 'package:full_house/engine/structures/history_list.dart';
import 'package:full_house/engine/structures/max_heap.dart';
import 'package:full_house/engine/structures/player_circle.dart';
import 'package:full_house/engine/winner_finder.dart';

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

GameEvent ev(String text) => GameEvent(EventType.dealBoard, text);

void main() {
  group('EventQueue (FIFO)', () {
    test('events come out in the order they went in', () {
      final q = EventQueue()
        ..enqueue(ev('a'))
        ..enqueue(ev('b'))
        ..enqueue(ev('c'));
      expect(q.length, 3);
      expect(q.dequeue().description, 'a');
      expect(q.peek().description, 'b');
      expect(q.dequeue().description, 'b');
      expect(q.dequeue().description, 'c');
      expect(q.isEmpty, true);
    });

    test('dequeue from an empty queue throws', () {
      expect(() => EventQueue().dequeue(), throwsStateError);
    });

    test('queue works again after being emptied', () {
      final q = EventQueue()..enqueue(ev('a'));
      q.dequeue();
      q.enqueue(ev('b'));
      expect(q.dequeue().description, 'b');
    });
  });

  group('HistoryList (linked list)', () {
    test('keeps events in order and tracks the last one', () {
      final h = HistoryList()
        ..append(ev('one'))
        ..append(ev('two'))
        ..append(ev('three'));
      expect(h.length, 3);
      expect(h.toList().map((e) => e.description), ['one', 'two', 'three']);
      expect(h.last!.description, 'three');
    });

    test('clear empties it', () {
      final h = HistoryList()..append(ev('x'));
      h.clear();
      expect(h.isEmpty, true);
      expect(h.last, isNull);
    });
  });

  group('PlayerCircle (circular linked list)', () {
    late Player a, b, c;
    late PlayerCircle circle;

    setUp(() {
      a = Player('A');
      b = Player('B');
      c = Player('C');
      circle = PlayerCircle()
        ..add(a)
        ..add(b)
        ..add(c);
    });

    test('dealer starts with the first player', () {
      expect(circle.dealer, a);
    });

    test('dealer button wraps around the table', () {
      circle.advanceDealer();
      expect(circle.dealer, b);
      circle.advanceDealer();
      expect(circle.dealer, c);
      circle.advanceDealer(); // wraps back to the start
      expect(circle.dealer, a);
    });

    test('players are listed in seat order from the dealer', () {
      circle.advanceDealer(); // dealer is B
      expect(circle.playersFromDealer(), [b, c, a]);
    });

    test('removing the dealer passes the button on', () {
      expect(circle.remove(a), true);
      expect(circle.length, 2);
      expect(circle.dealer, b);
      expect(circle.playersFromDealer(), [b, c]);
    });

    test('removing the last seat keeps the circle closed', () {
      circle.remove(c);
      circle.advanceDealer(); // B
      circle.advanceDealer(); // wraps to A
      expect(circle.dealer, a);
    });

    test('a circle of one, then empty', () {
      final solo = PlayerCircle()..add(a);
      solo.advanceDealer();
      expect(solo.dealer, a); // points to itself
      expect(solo.remove(a), true);
      expect(solo.isEmpty, true);
    });
  });

  group('MaxHeap', () {
    test('extracting everything gives a descending order', () {
      final rng = Random(1);
      final values = List.generate(200, (_) => rng.nextInt(1000));
      final heap = MaxHeap<int>((a, b) => a.compareTo(b));
      for (final v in values) {
        heap.insert(v);
      }

      final out = <int>[];
      while (!heap.isEmpty) {
        out.add(heap.extractMax());
      }

      final expected = List.of(values)..sort((a, b) => b.compareTo(a));
      expect(out, expected);
    });

    test('peek shows the max without removing it', () {
      final heap = MaxHeap<int>((a, b) => a.compareTo(b))
        ..insert(3)
        ..insert(9)
        ..insert(5);
      expect(heap.peek(), 9);
      expect(heap.length, 3);
    });

    test('extract from an empty heap throws', () {
      expect(() => MaxHeap<int>((a, b) => a.compareTo(b)).extractMax(),
          throwsStateError);
    });
  });

  group('WinnerFinder (uses the heap)', () {
    Player player(String name, String hole) {
      final p = Player(name);
      p.holeCards.addAll(cards(hole));
      return p;
    }

    test('a pair of aces beats a pair of kings', () {
      final a = player('A', 'Ah Ad');
      final b = player('B', 'Kh Kd');
      final r = WinnerFinder()
          .findWinners([b, a], cards('2c 7d 9s Jh 3c'));
      expect(r.winners, [a]);
    });

    test('two pair beats a pair of aces', () {
      final a = player('A', 'Ah Ad');
      final b = player('B', 'Kh Kd');
      final c = player('C', '7h 2c');
      final r = WinnerFinder()
          .findWinners([a, b, c], cards('2d 7s 9s Jh 3c'));
      expect(r.winners, [c]);
    });

    test('equal hands split the pot', () {
      final a = player('A', 'Ah Kd');
      final b = player('B', 'As Kc');
      final r = WinnerFinder()
          .findWinners([a, b], cards('Qc Jd 9h 5s 2d'));
      expect(r.winners.length, 2);
    });
  });
}