import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/odds_calculator.dart';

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
  final hero = cards('Ah Kh');

  test('river uses exact odds', () {
    final calc = OddsCalculator(random: Random(1));
    final o = calc.calculate(hero, cards('Qh Jh Th 2c 3d'));
    expect(o.method, OddsMethod.exact);
    expect(o.result.wins, 990);
  });

  test('turn uses exact odds', () {
    final calc = OddsCalculator(random: Random(1));
    final o = calc.calculate(hero, cards('Qh Jh 2c 9d'));
    expect(o.method, OddsMethod.exact);
    expect(o.result.total, 45540);
  });

  test('flop uses Monte Carlo', () {
    final calc = OddsCalculator(random: Random(1));
    final o = calc.calculate(hero, cards('Qh Jh 2c'), trials: 2000);
    expect(o.method, OddsMethod.monteCarlo);
    expect(o.result.total, 2000);
  });

  test('pre-flop uses Monte Carlo', () {
    final calc = OddsCalculator(random: Random(1));
    final o = calc.calculate(hero, [], trials: 2000);
    expect(o.method, OddsMethod.monteCarlo);
  });

  test('a low limit forces Monte Carlo even on the river', () {
    final calc = OddsCalculator(random: Random(1));
    final o = calc.calculate(hero, cards('Qh Jh Th 2c 3d'),
        trials: 500, exactLimit: 0);
    expect(o.method, OddsMethod.monteCarlo);
    expect(o.result.total, 500);
  });

  test('a huge limit cannot push pre-flop into exact', () {
    final calc = OddsCalculator(random: Random(1));
    final o = calc.calculate(hero, [], trials: 500, exactLimit: 1 << 40);
    expect(o.method, OddsMethod.monteCarlo);
  });
}