import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/exact_odds.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/engine/multi_player_odds.dart';
import 'package:full_house/engine/odds_calculator.dart';
import 'package:full_house/engine/texas_holdem_game.dart';
import 'package:full_house/state/leaderboard_row.dart';
import 'package:full_house/state/table_controller.dart';
import 'package:full_house/widgets/leaderboard.dart';
import 'package:full_house/widgets/player_panel.dart';

TableController make(int n) =>
    TableController(n, useIsolate: false, trials: 300, random: Random(1));

double equitySum(TableController t) =>
    t.game.players.map((p) => t.equityOf(p)!).fold(0.0, (a, b) => a + b);

/// Press the main button [times] times.
Future<void> press(TableController t, int times) async {
  for (int i = 0; i < times; i++) {
    await t.primaryAction();
  }
}

void main() {
  group('player view (controller)', () {
    test('the table starts in the dealer view', () {
      final t = make(4);
      expect(t.view, TableView.dealer);
      expect(t.heroOutcome, isNull);
      expect(t.leaderboard, isEmpty);
    });

    test('switching before the first deal is harmless', () async {
      final t = make(4);
      await t.setView(TableView.player);
      expect(t.view, TableView.player);
      expect(t.heroOutcome, isNull);
      expect(t.phase, GamePhase.waiting);
    });

    test('odds are a Monte Carlo guess against unknown opponents', () async {
      final t = make(4);
      await t.setView(TableView.player);
      await press(t, 1); // deal
      expect(t.odds, isNull); // no dealer odds in this view
      expect(t.heroOutcome, isNotNull);
      expect(t.heroOutcome!.method, OddsMethod.monteCarlo);
      expect(t.heroOutcome!.result.total, 300);
      expect(t.opponentCount, 3);
    });

    test('only your own seat shows a percentage and a face-up hand', () async {
      final t = make(5);
      await t.setView(TableView.player);
      await press(t, 1);
      expect(t.seatEquity(t.hero), isNotNull);
      expect(t.showCards(t.hero), true);
      for (final p in t.game.players.skip(1)) {
        expect(t.seatEquity(p), isNull);
        expect(t.showCards(p), false);
      }
    });

    test('the showdown reveals every hand and stops guessing', () async {
      final t = make(4);
      await t.setView(TableView.player);
      await press(t, 5); // deal, flop, turn, river, showdown
      expect(t.phase, GamePhase.showdown);
      for (final p in t.game.players) {
        expect(t.showCards(p), true);
      }
      expect(t.heroOutcome, isNull);
    });

    test('your hand name appears once the board has 3 cards', () async {
      final t = make(3);
      await press(t, 1);
      expect(t.heroHand, isNull);
      await press(t, 1); // flop
      expect(t.heroHand, isNotNull);
    });

    test('switching views drops the other view\'s odds and recomputes',
        () async {
      final t = make(4);
      await press(t, 1);
      expect(t.odds, isNotNull);
      expect(t.heroOutcome, isNull);

      await t.setView(TableView.player);
      expect(t.odds, isNull);
      expect(t.heroOutcome, isNotNull);

      await t.setView(TableView.dealer);
      expect(t.heroOutcome, isNull);
      expect(t.odds, isNotNull);
      expect(equitySum(t), closeTo(1.0, 1e-9));
    });
  });

  group('dealer leaderboard (priority queue)', () {
    test('before the flop it ranks by win chance', () async {
      final t = make(5);
      await press(t, 1);
      final rows = t.leaderboard;

      expect(t.leaderboardTitle, contains('chance'));
      expect(rows.length, 5);
      expect(rows.first.position, 1);
      expect(rows.every((r) => r.handLabel == null), true);
      // Every row points at a REAL seat, not an isolate copy.
      expect(rows.every((r) => t.game.players.contains(r.player)), true);
      for (int i = 1; i < rows.length; i++) {
        expect(rows[i].position >= rows[i - 1].position, true);
        expect(rows[i - 1].equity! >= rows[i].equity! - 1e-9, true);
      }
    });

    test('from the flop it ranks by the hand each player holds', () async {
      final t = make(4);
      await press(t, 2); // deal, flop
      final rows = t.leaderboard;

      expect(t.leaderboardTitle, contains('hand'));
      expect(rows.length, 4);
      expect(rows.every((r) => r.handLabel != null), true);
      expect(rows.first.position, 1);
      expect(rows.every((r) => t.game.players.contains(r.player)), true);
      for (int i = 1; i < rows.length; i++) {
        expect(rows[i].position >= rows[i - 1].position, true);
      }
    });

    test('at the showdown the winners are marked', () async {
      final t = make(5);
      await press(t, 5);
      final rows = t.leaderboard;

      expect(rows.first.isWinner, true);
      expect(rows.where((r) => r.isWinner).map((r) => r.player),
          unorderedEquals(t.game.winners));
    });
  });

  group('widgets', () {
    testWidgets('the leaderboard shows 9 rows on a phone without overflow',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rows = [
        for (int i = 0; i < 9; i++)
          LeaderboardRow(
            position: i + 1,
            player: Player('Player ${i + 1}'),
            handLabel: 'Straight Flush',
            odds: PlayerOdds(
              player: Player('copy'),
              wins: 5,
              ties: 2,
              losses: 3,
              share: 6.0,
            ),
            isWinner: i == 0,
          ),
      ];

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Leaderboard(title: 'Test', rows: rows, emptyHint: 'none'),
          ),
        ),
      ));
      await tester.pump();

      expect(find.text('#1'), findsOneWidget);
      expect(find.text('#9'), findsOneWidget);
      expect(find.text('60.0%'), findsNWidgets(9)); // share 6 / total 10
      expect(find.text('Player 9'), findsOneWidget);
      expect(find.text('🏆 Player 1'), findsOneWidget);
    });

    testWidgets('an empty leaderboard shows its hint', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Leaderboard(
            title: 'Test',
            rows: [],
            emptyHint: 'Press Deal to see the ranking',
          ),
        ),
      ));
      expect(find.text('Press Deal to see the ranking'), findsOneWidget);
    });

    testWidgets('the player panel shows the hint, then the odds',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: PlayerPanel(
            outcome: null,
            calculating: false,
            hint: 'Press Deal to start',
            handName: null,
            opponents: 3,
          ),
        ),
      ));
      expect(find.text('Press Deal to start'), findsOneWidget);
      expect(find.textContaining('once the flop is out'), findsOneWidget);
      expect(find.textContaining('3 unknown opponents'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlayerPanel(
              outcome: OddsOutcome(
                result: OddsResult(wins: 50, ties: 0, losses: 50),
                method: OddsMethod.monteCarlo,
                elapsed: Duration(milliseconds: 12),
              ),
              calculating: false,
              hint: '',
              handName: 'Pair',
              opponents: 1,
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('Your best hand: Pair'), findsOneWidget);
      expect(find.text('Win 50.0%'), findsOneWidget);
      expect(find.textContaining('1 unknown opponent.'), findsOneWidget);
    });
  });
}