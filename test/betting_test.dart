import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/betting/betting_action.dart';
import 'package:full_house/engine/betting/betting_table.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/engine/texas_holdem_game.dart';

BettingTable make(int n, {List<int>? stacks}) =>
    BettingTable(n, stacks: stacks, random: Random(1));

Player seat(BettingTable t, int number) =>
    t.players.firstWhere((p) => p.name == 'Player $number');

/// Everybody just checks or calls until the hand ends.
void checkOrCallDown(BettingTable t) {
  int guard = 0;
  while (t.actor != null) {
    expect(guard++, lessThan(200));
    t.act(t.options.canCheck
        ? const PlayerAction.check()
        : const PlayerAction.call());
  }
}

/// Random but LEGAL play, to hammer the rules.
void playRandomHand(BettingTable t, Random rng) {
  int guard = 0;
  while (t.actor != null) {
    expect(guard++, lessThan(500));
    final p = t.actor!;
    final o = t.options;

    // The player to act must be in the hand and have chips.
    expect(t.game.isFolded(p), false);
    expect(t.chipsOf(p), greaterThan(0));
    expect(o.toCall, lessThanOrEqualTo(t.chipsOf(p)));
    if (o.canRaise) {
      expect(o.minRaiseTo, lessThanOrEqualTo(o.maxRaiseTo));
      expect(o.minRaiseTo, greaterThan(t.currentBet));
    }

    final roll = rng.nextInt(10);
    if (roll < 2 && !o.canCheck) {
      t.act(const PlayerAction.fold());
    } else if (roll < 4 && o.canRaise) {
      final amount =
          o.minRaiseTo + rng.nextInt(o.maxRaiseTo - o.minRaiseTo + 1);
      t.act(PlayerAction.raiseTo(amount));
    } else if (o.canCheck) {
      t.act(const PlayerAction.check());
    } else {
      t.act(const PlayerAction.call());
    }
  }
}

void main() {
  group('setup and blinds', () {
    test('everyone starts with 1000 chips, an empty pot and no turn', () {
      final t = make(4);
      for (final p in t.players) {
        expect(t.chipsOf(p), 1000);
      }
      expect(t.pot, 0);
      expect(t.actor, isNull);
      expect(t.canStartHand, true);
      expect(t.totalChips, 4000);
    });

    test('blinds are posted and action starts left of the big blind', () {
      final t = make(4)..startHand();
      // Dealer is Player 1, so: SB = P2, BB = P3, first to act = P4.
      expect(t.chipsOf(seat(t, 2)), 990);
      expect(t.chipsOf(seat(t, 3)), 980);
      expect(t.pot, 30);
      expect(t.currentBet, 20);
      expect(t.actor, seat(t, 4));

      final o = t.options;
      expect(o.canCheck, false);
      expect(o.toCall, 20);
      expect(o.canRaise, true);
      expect(o.minRaiseTo, 40);
      expect(o.maxRaiseTo, 1000);
    });

    test('heads-up: the dealer posts the small blind and acts first', () {
      final t = make(2)..startHand();
      expect(t.chipsOf(seat(t, 1)), 990); // dealer = small blind
      expect(t.chipsOf(seat(t, 2)), 980); // other = big blind
      expect(t.actor, seat(t, 1));
    });

    test('betting events are written to the hand history', () {
      final t = make(3)..startHand();
      t.act(const PlayerAction.fold());
      final lines = t.game.history.map((e) => e.description).toList();
      expect(lines, contains('Player 2 posts the small blind (10)'));
      expect(lines, contains('Player 3 posts the big blind (20)'));
      expect(lines, contains('Player 1 folds'));
    });
  });

  group('actions', () {
    test('illegal actions are rejected and change nothing', () {
      final t = make(4)..startHand();
      final before = t.pot;
      expect(() => t.act(const PlayerAction.check()), throwsArgumentError);
      expect(() => t.act(const PlayerAction.raiseTo(30)), throwsArgumentError);
      expect(
          () => t.act(const PlayerAction.raiseTo(5000)), throwsArgumentError);
      expect(t.pot, before);
      expect(t.actor, seat(t, 4));
    });

    test('nobody can act before the hand starts', () {
      final t = make(3);
      expect(() => t.act(const PlayerAction.fold()), throwsStateError);
      expect(() => t.options, throwsStateError);
    });

    test('fold: you are out of the hand and the turn passes on', () {
      final t = make(3)..startHand();
      // Dealer P1 acts first with 3 players.
      expect(t.actor, seat(t, 1));
      t.act(const PlayerAction.fold());
      expect(t.game.isFolded(seat(t, 1)), true);
      expect(t.actor, seat(t, 2));
      expect(t.options.toCall, 10); // the small blind owes 10 more
    });

    test('everyone calls, the big blind checks, the flop comes', () {
      final t = make(3)..startHand();
      t.act(const PlayerAction.call()); // P1 calls 20
      t.act(const PlayerAction.call()); // P2 (small blind) adds 10
      expect(t.actor, seat(t, 3)); // the big blind still has an option
      t.act(const PlayerAction.check());

      expect(t.game.phase, GamePhase.flop);
      expect(t.pot, 60);
      expect(t.currentBet, 0); // a new round starts with no bet
      expect(t.streetBetOf(seat(t, 1)), 0);
      expect(t.actor, seat(t, 2)); // first to act after the flop
    });

    test('a raise reopens the action for everybody', () {
      final t = make(3)..startHand();
      t.act(const PlayerAction.raiseTo(60)); // P1
      expect(t.pot, 90);
      expect(t.actor, seat(t, 2));
      expect(t.options.toCall, 50);
      expect(t.options.minRaiseTo, 100); // 60 + the raise of 40

      t.act(const PlayerAction.call()); // P2
      t.act(const PlayerAction.call()); // P3
      expect(t.game.phase, GamePhase.flop);
      expect(t.pot, 180);
      for (final p in t.players) {
        expect(t.chipsOf(p), 940);
      }
    });
  });

  group('how a hand ends', () {
    test('everyone folds: the last player wins without a showdown', () {
      final t = make(3)..startHand();
      t.act(const PlayerAction.fold()); // P1
      t.act(const PlayerAction.fold()); // P2 (small blind)

      expect(t.actor, isNull);
      expect(t.game.phase, GamePhase.showdown);
      expect(t.game.board, isEmpty); // no cards were dealt after the fold
      expect(t.outcome!.uncontested, true);
      expect(t.outcome!.winners, [seat(t, 3)]);
      expect(t.chipsOf(seat(t, 3)), 1010); // 980 + the 30 pot
      expect(t.chipsOf(seat(t, 2)), 990);
      expect(t.chipsOf(seat(t, 1)), 1000);
      expect(t.game.winners, [seat(t, 3)]);
      expect(t.totalChips, 3000);
      expect(t.canStartHand, true);
    });

    test('a full hand to showdown pays the winner and keeps every chip', () {
      final t = make(3)..startHand();
      checkOrCallDown(t);

      final o = t.outcome!;
      expect(o.uncontested, false);
      expect(t.game.phase, GamePhase.showdown);
      expect(t.game.board.length, 5);
      expect(t.pot, 0);
      expect(t.totalChips, 3000);
      expect(o.pot, 60);
      expect(o.payouts.values.fold(0, (a, b) => a + b), 60);
      // Everyone paid 20; winners then received their share.
      for (final p in t.players) {
        expect(t.chipsOf(p), 980 + (o.payouts[p] ?? 0));
      }
    });
  });

  group('all-in and the stack cap (no side pots)', () {
    test('nobody can raise above what the shortest stack can match', () {
      final t = make(2, stacks: [1000, 100])..startHand();
      // P1 (small blind) has 1000 but P2 can only ever match 100.
      expect(t.options.maxRaiseTo, 100);
    });

    test('heads-up all-in: the board runs out and the pot is paid', () {
      final t = make(2)..startHand();
      t.act(const PlayerAction.raiseTo(1000)); // P1 all-in
      expect(t.actor, seat(t, 2));
      expect(t.options.toCall, 980);
      expect(t.options.canRaise, false); // nothing left to raise with
      t.act(const PlayerAction.call());

      expect(t.actor, isNull);
      expect(t.game.phase, GamePhase.showdown);
      expect(t.game.board.length, 5); // ran out to the river
      expect(t.outcome!.pot, 2000);
      expect(t.totalChips, 2000);
    });
  });

  group('leaving the table', () {
    test('a player who cannot cover the big blind leaves', () {
      final t = make(3, stacks: [1000, 1000, 10])..startHand();
      expect(t.players.length, 2);
      expect(t.eliminated.single.name, 'Player 3');
      expect(t.game.phase, GamePhase.preFlop); // the hand still started
    });

    test('with only one player left, the table is over', () {
      final t = make(2, stacks: [1000, 15])..startHand();
      expect(t.isTableOver, true);
      expect(t.champion, seat(t, 1));
      expect(t.game.phase, GamePhase.waiting); // nothing was dealt
      expect(t.canStartHand, false);
    });

    test('losing everything in a hand means leaving at the next one', () {
      final t = make(2, stacks: [100, 100])..startHand();
      t.act(const PlayerAction.raiseTo(100)); // P1 all-in
      t.act(const PlayerAction.call()); // P2 calls all-in
      final winners = t.outcome!.winners;
      final tie = winners.length == 2;

      t.startHand();
      if (tie) {
        expect(t.players.length, 2); // both still have 100
        expect(t.game.phase, GamePhase.preFlop);
      } else {
        expect(t.isTableOver, true);
        expect(t.champion, same(winners.first));
        expect(t.chipsOf(winners.first), 200);
      }
    });
  });

  group('random legal play (many games)', () {
    test('chips are conserved and every hand ends properly', () {
      for (int n = 2; n <= 9; n++) {
        for (int seed = 0; seed < 8; seed++) {
          final t = BettingTable(n, random: Random(seed));
          final rng = Random(seed + 100);

          for (int hand = 0; hand < 25; hand++) {
            if (t.isTableOver) break;
            t.startHand();
            if (t.isTableOver) break;
            playRandomHand(t, rng);

            final o = t.outcome!;
            expect(t.actor, isNull);
            expect(t.pot, 0);
            expect(t.game.phase, GamePhase.showdown);
            expect(t.totalChips, n * 1000);
            expect(o.payouts.values.fold(0, (a, b) => a + b), o.pot);
            expect(o.winners.every((w) => o.payouts.containsKey(w)), true);
            for (final p in t.players) {
              expect(t.chipsOf(p), greaterThanOrEqualTo(0));
            }
          }
        }
      }
    });
  });
}