import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/betting/betting_action.dart';
import 'package:full_house/engine/texas_holdem_game.dart';
import 'package:full_house/state/betting_controller.dart';
import 'package:full_house/state/table_controller.dart' show TableView;

/// No pauses and small simulations, so the tests run fast.
BettingController make(int n) => BettingController(
      n,
      paceMs: 0,
      botBudget: 600,
      oddsBudget: 1000,
      random: Random(1),
    );

Future<void> checkOrCall(BettingController c) => c.act(
      c.humanOptions!.canCheck
          ? const PlayerAction.check()
          : const PlayerAction.call(),
    );

void main() {
  test('nothing happens until you press Deal', () {
    final c = make(4);
    expect(c.phase, GamePhase.waiting);
    expect(c.table.actor, isNull);
    expect(c.canDeal, true);
    expect(c.status, 'Press Deal to start');
    expect(c.view, TableView.player);
  });

  test('you are the first seat, and with 3 players you act first', () async {
    final c = make(3);
    await c.nextHand();
    expect(c.human, c.players.first);
    expect(c.humanToAct, true); // the dealer acts first 3-handed
    expect(c.pot, 30); // the blinds
    expect(c.status, startsWith('Your turn'));
    expect(c.humanOptions!.toCall, 20);
  });

  test('bots take their turns after you act, and explain themselves',
      () async {
    final c = make(3);
    await c.nextHand();
    await c.act(const PlayerAction.call());

    expect(c.thoughts, isNotEmpty);
    expect(c.thoughts.first.why, contains('Is checking free?'));
    // The loop stopped because it is your turn again or the hand ended.
    expect(c.humanToAct || c.phase == GamePhase.showdown, true);
  });

  test('a bad raise is reported and changes nothing', () async {
    final c = make(3);
    await c.nextHand();
    final pot = c.pot;
    await c.act(const PlayerAction.raiseTo(5)); // below the minimum
    expect(c.error, isNotNull);
    expect(c.humanToAct, true);
    expect(c.pot, pot);
  });

  test('if you fold, the bots finish the hand and every chip is kept',
      () async {
    final c = make(4);
    await c.nextHand();
    if (c.humanToAct) await c.act(const PlayerAction.fold());

    expect(c.phase, GamePhase.showdown);
    expect(c.table.actor, isNull);
    expect(c.table.totalChips, 4000);
    expect(c.resultText, isNotNull);
  });

  test('playing several hands keeps every chip', () async {
    final c = make(3);
    for (int hand = 0; hand < 12; hand++) {
      if (c.table.isTableOver) break;
      await c.nextHand();
      int guard = 0;
      while (c.humanToAct) {
        expect(guard++, lessThan(50));
        await checkOrCall(c);
      }
      if (c.table.isTableOver) break;
      expect(c.phase, GamePhase.showdown);
      expect(c.table.actor, isNull);
      expect(c.table.totalChips, 3000);
      expect(c.resultText, isNotNull);
    }
  });

  group('the two views', () {
    test('the player view hides the bots, the dealer view shows them',
        () async {
      final c = make(3);
      await c.nextHand();
      final others = c.players.where((p) => !identical(p, c.human));

      expect(c.showCards(c.human), true);
      for (final p in others) {
        expect(c.showCards(p), false);
        expect(c.statusOf(p), isNull); // no personality leak either
      }

      await c.setView(TableView.dealer);
      for (final p in others) {
        expect(c.showCards(p), true);
        expect(c.statusOf(p), isNotNull); // shows the bot's personality
      }
    });

    test('win chances: only you in the player view, everyone in the dealer view',
        () async {
      final c = make(3);
      await c.nextHand();
      expect(c.seatEquity(c.human), isNotNull);
      for (final p in c.players.where((p) => !identical(p, c.human))) {
        expect(c.seatEquity(p), isNull);
      }

      await c.setView(TableView.dealer);
      final all = [for (final p in c.players) c.seatEquity(p)!];
      expect(all.length, 3);
      expect(all.fold(0.0, (a, b) => a + b), closeTo(1.0, 1e-9));
    });
  });
}