import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/betting/betting_action.dart';
import 'package:full_house/engine/betting/betting_table.dart';
import 'package:full_house/engine/bots/bot_brain.dart';
import 'package:full_house/engine/models/card.dart';
import 'package:full_house/engine/models/player.dart';

List<PlayingCard> cards(String text) {
  const ranks = {
    '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, '7': 7, '8': 8, '9': 9,
    'T': 10, 'J': 11, 'Q': 12, 'K': 13, 'A': 14,
  };
  const suits = {
    'c': Suit.clubs, 'd': Suit.diamonds, 'h': Suit.hearts, 's': Suit.spades,
  };
  if (text.isEmpty) return [];
  return text
      .split(' ')
      .map((t) => PlayingCard(ranks[t[0]]!, suits[t[1]]!))
      .toList();
}

/// Build a situation by hand, so tree tests need no randomness.
BotSituation sit({
  required double equity,
  int toCall = 0,
  int pot = 100,
  int chips = 1000,
  int currentBet = 0,
  bool canRaise = true,
  int opponents = 1,
  double roll = 0.99,
}) {
  return BotSituation(
    equity: equity,
    options: ActionOptions(
      canCheck: toCall == 0,
      toCall: toCall,
      canRaise: canRaise,
      minRaiseTo: currentBet + 20,
      maxRaiseTo: chips,
    ),
    pot: pot,
    chips: chips,
    currentBet: currentBet,
    bigBlind: 20,
    opponents: opponents,
    roll: roll,
  );
}

void main() {
  final balanced = BotBrain(BotStyle.balanced, random: Random(1));

  group('the decision tree has the shape we designed', () {
    test('4 questions deep, 8 possible answers', () {
      expect(balanced.tree.height, 4);
      expect(balanced.tree.leafCount, 8);
    });

    test('it can print itself (pre-order traversal)', () {
      final text = balanced.tree.describe();
      expect(text, contains('Is checking free?'));
      expect(text, contains('-> fold'));
      // 7 questions + 8 answers = 15 nodes = 15 lines.
      expect(text.trim().split('\n').length, 15);
    });

    test('"strong" scales with the number of opponents', () {
      expect(BotStyle.balanced.strongThreshold(1), closeTo(0.70, 1e-9));
      expect(BotStyle.balanced.strongThreshold(8), closeTo(0.4667, 1e-3));
    });
  });

  group('when checking is free', () {
    test('a weak hand just checks', () {
      final d = balanced.decide(sit(equity: 0.40));
      expect(d.action.type, ActionType.check);
      expect(d.path.last, 'check');
      expect(d.explanation, contains('Is checking free? yes'));
    });

    test('a monster bets big, a strong hand bets smaller', () {
      final big = balanced.decide(sit(equity: 0.85));
      expect(big.action.type, ActionType.raise);
      expect(big.action.amount, 90); // 90% of the 100 pot

      final smaller = balanced.decide(sit(equity: 0.75));
      expect(smaller.action.amount, 55); // 55% of the pot
    });

    test('a strong hand that cannot bet just checks', () {
      final d = balanced.decide(sit(equity: 0.85, canRaise: false));
      expect(d.action.type, ActionType.check);
    });

    test('bluffing depends on the roll and on the personality', () {
      // Same weak hand, same roll of 0.10.
      final s = sit(equity: 0.30, roll: 0.10);
      final aggressive = BotBrain(BotStyle.aggressive);
      final careful = BotBrain(BotStyle.careful);

      expect(aggressive.decide(s).action.type, ActionType.raise); // 0.10 < 0.15
      expect(aggressive.decide(s).path, contains('bluff'));
      expect(balanced.decide(s).action.type, ActionType.check); // 0.10 > 0.06
      expect(careful.decide(s).action.type, ActionType.check);

      // A lucky low roll makes even the balanced bot bluff.
      final lucky = balanced.decide(sit(equity: 0.30, roll: 0.01));
      expect(lucky.action.type, ActionType.raise);
      expect(lucky.action.amount, 50);
    });
  });

  group('when facing a bet (pot odds)', () {
    // Pay 50 to win a pot of 150: pot odds = 50 / 200 = 25%.
    test('pot odds are calculated correctly', () {
      final s = sit(equity: 0.3, toCall: 50, pot: 150, currentBet: 50);
      expect(s.potOdds, closeTo(0.25, 1e-9));
    });

    test('fold when the win chance is below the pot odds', () {
      final d = balanced.decide(
          sit(equity: 0.10, toCall: 50, pot: 150, currentBet: 50));
      expect(d.action.type, ActionType.fold);
    });

    test('call when the win chance beats the pot odds plus the margin', () {
      final d = balanced.decide(
          sit(equity: 0.30, toCall: 50, pot: 150, currentBet: 50));
      expect(d.action.type, ActionType.call);
    });

    test('just under the margin is still a fold', () {
      // Needs 0.25 + 0.03 = 0.28.
      final d = balanced.decide(
          sit(equity: 0.27, toCall: 50, pot: 150, currentBet: 50));
      expect(d.action.type, ActionType.fold);
    });

    test('a strong hand raises', () {
      final d = balanced.decide(
          sit(equity: 0.90, toCall: 50, pot: 150, currentBet: 50));
      expect(d.action.type, ActionType.raise);
      expect(d.action.amount, 185); // 50 + 90% of the 150 pot
    });

    test('a strong hand that cannot raise calls instead', () {
      final d = balanced.decide(sit(
          equity: 0.90,
          toCall: 50,
          pot: 150,
          currentBet: 50,
          canRaise: false));
      expect(d.action.type, ActionType.call);
    });

    test('a raise never goes above the legal maximum', () {
      final d = balanced.decide(sit(equity: 0.90, pot: 5000, chips: 300));
      expect(d.action.amount, 300);
    });

    test('calling ALL your chips needs a bigger edge', () {
      // Pay 500 into a 1000 pot: pot odds 33.3%. Equity 38%.
      final allIn = balanced.decide(sit(
          equity: 0.38,
          toCall: 500,
          pot: 1000,
          chips: 500,
          currentBet: 500,
          canRaise: false));
      expect(allIn.action.type, ActionType.fold); // needs 33.3% + 6%

      final deepStack = balanced.decide(sit(
          equity: 0.38,
          toCall: 500,
          pot: 1000,
          chips: 2000,
          currentBet: 500,
          canRaise: false));
      expect(deepStack.action.type, ActionType.call); // needs 33.3% + 3%
    });
  });

  group('estimating the win chance (Monte Carlo)', () {
    test('pocket aces are a big favourite heads-up', () {
      final aces = Player('Bot')..holeCards.addAll(cards('Ah Ad'));
      final e = balanced.estimateEquity(aces, [], 1, trials: 8000);
      expect(e, inInclusiveRange(0.80, 0.90));
    });

    test('7-2 offsuit is a weak hand, and more opponents hurt', () {
      final trash = Player('Bot')..holeCards.addAll(cards('7c 2d'));
      final aces = Player('Bot')..holeCards.addAll(cards('Ah Ad'));
      expect(balanced.estimateEquity(trash, [], 1, trials: 8000),
          lessThan(0.45));
      final vs1 = balanced.estimateEquity(aces, [], 1, trials: 8000);
      final vs8 = balanced.estimateEquity(aces, [], 8, trials: 8000);
      expect(vs8, lessThan(vs1));
    });

    test('a set on the flop is nearly unbeatable heads-up', () {
      final aces = Player('Bot')..holeCards.addAll(cards('Ah Ad'));
      final e = balanced.estimateEquity(aces, cards('Ac Ks 2d'), 1,
          trials: 4000);
      expect(e, greaterThan(0.88));
    });
  });

  group('bots at a real table', () {
    test('thinking does not change the table', () {
      final t = BettingTable(4, random: Random(1))..startHand();
      final pot = t.pot;
      final actor = t.actor;
      final chips = [for (final p in t.players) t.chipsOf(p)];

      BotBrain(BotStyle.balanced, trialBudget: 400, minTrials: 100)
          .think(t);

      expect(t.pot, pot);
      expect(t.actor, actor);
      expect([for (final p in t.players) t.chipsOf(p)], chips);
    });

    test('thinking with nobody to act is an error', () {
      final t = BettingTable(3);
      expect(() => BotBrain(BotStyle.balanced).think(t), throwsStateError);
    });

    test('all-bot tables play legal hands and conserve every chip', () {
      final counts = <ActionType, int>{};

      for (final n in [2, 5, 9]) {
        for (int seed = 0; seed < 2; seed++) {
          final t = BettingTable(n, random: Random(seed));
          final brains = {
            for (int i = 0; i < n; i++)
              t.players[i]: BotBrain(
                BotStyle.all[i % BotStyle.all.length], // mixed personalities
                trialBudget: 400,
                minTrials: 100,
                random: Random(seed * 10 + i),
              ),
          };

          for (int hand = 0; hand < 10; hand++) {
            if (t.isTableOver) break;
            t.startHand();
            if (t.isTableOver) break;

            int guard = 0;
            while (t.actor != null) {
              expect(guard++, lessThan(300));
              final d = brains[t.actor!]!.playTurn(t); // never illegal
              counts[d.action.type] = (counts[d.action.type] ?? 0) + 1;
            }

            expect(t.outcome, isNotNull);
            expect(t.pot, 0);
            expect(t.totalChips, n * 1000);
          }
        }
      }

      // The bots really use all their options.
      expect(counts[ActionType.fold], greaterThan(0));
      expect(counts[ActionType.call], greaterThan(0));
      expect(counts[ActionType.raise], greaterThan(0));
      expect(counts[ActionType.check], greaterThan(0));
    });
  });
}