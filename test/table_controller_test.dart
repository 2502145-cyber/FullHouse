import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/engine/odds_calculator.dart';
import 'package:full_house/engine/texas_holdem_game.dart';
import 'package:full_house/state/table_controller.dart';

TableController make(int n) =>
    TableController(n, useIsolate: false, trials: 500, random: Random(1));

double equitySum(TableController t) =>
    t.game.players.map((p) => t.equityOf(p)!).fold(0.0, (a, b) => a + b);

void main() {
  test('starts waiting, with a Deal button and no odds', () {
    final t = make(4);
    expect(t.phase, GamePhase.waiting);
    expect(t.actionLabel, 'Deal');
    expect(t.odds, isNull);
  });

  test('dealing gives everyone cards and live pre-flop odds', () async {
    final t = make(4);
    await t.primaryAction();
    expect(t.phase, GamePhase.preFlop);
    for (final p in t.game.players) {
      expect(p.holeCards.length, 2);
    }
    expect(t.odds, isNotNull);
    expect(t.odds!.method, OddsMethod.monteCarlo); // too many boards for exact
    expect(t.odds!.scenarios, 500);
    expect(equitySum(t), closeTo(1.0, 1e-9));
  });

  test('the button label follows the real pace of the game', () async {
    final t = make(3);
    final labels = <String>[];
    for (int i = 0; i < 5; i++) {
      labels.add(t.actionLabel);
      await t.primaryAction();
    }
    labels.add(t.actionLabel);
    expect(labels, [
      'Deal',
      'Deal the flop',
      'Deal the turn',
      'Deal the river',
      'Showdown',
      'Next hand',
    ]);
  });

  test('from the flop on, the odds are exact', () async {
    final t = make(4);
    await t.primaryAction(); // deal
    await t.primaryAction(); // flop
    expect(t.odds!.method, OddsMethod.exact);
    expect(t.odds!.scenarios, 820); // C(41, 2)
    expect(equitySum(t), closeTo(1.0, 1e-9));
  });

  test('at the showdown the winners hold all of the equity', () async {
    final t = make(5);
    for (int i = 0; i < 5; i++) {
      await t.primaryAction();
    }
    expect(t.phase, GamePhase.showdown);
    final winners = t.game.winners;
    for (final p in t.game.players) {
      final expected = winners.contains(p) ? 1 / winners.length : 0.0;
      expect(t.equityOf(p), closeTo(expected, 1e-9));
    }
  });

  test('the next hand starts fresh with new odds', () async {
    final t = make(4);
    for (int i = 0; i < 6; i++) {
      await t.primaryAction();
    }
    expect(t.phase, GamePhase.preFlop);
    expect(t.handNumber, 2);
    expect(t.game.board, isEmpty);
    expect(t.odds, isNotNull);
  });

  test('a player who is not at the table has no equity', () async {
    final t = make(3);
    await t.primaryAction();
    expect(t.equityOf(Player('Stranger')), isNull);
  });
}