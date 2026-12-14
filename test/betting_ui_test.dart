import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/betting/betting_action.dart';
import 'package:full_house/engine/deck.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/widgets/action_bar.dart';
import 'package:full_house/widgets/poker_table.dart';

Widget wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('ActionBar', () {
    const facingBet = ActionOptions(
      canCheck: false,
      toCall: 40,
      canRaise: true,
      minRaiseTo: 80,
      maxRaiseTo: 1000,
    );

    testWidgets('facing a bet: fold, call and raise buttons', (tester) async {
      PlayerAction? chosen;
      await tester.pumpWidget(wrap(ActionBar(
        options: facingBet,
        pot: 100,
        currentBet: 40,
        streetBet: 0,
        chips: 1000,
        onAction: (a) => chosen = a,
      )));

      expect(find.text('Fold'), findsOneWidget);
      expect(find.text('Call 40'), findsOneWidget);
      expect(find.text('Raise to 80'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);

      await tester.tap(find.text('Call 40'));
      expect(chosen!.type, ActionType.call);

      await tester.tap(find.text('Fold'));
      expect(chosen!.type, ActionType.fold);

      await tester.tap(find.text('Raise to 80'));
      expect(chosen!.type, ActionType.raise);
      expect(chosen!.amount, 80);
    });

    testWidgets('the quick buttons set the raise size', (tester) async {
      PlayerAction? chosen;
      await tester.pumpWidget(wrap(ActionBar(
        options: facingBet,
        pot: 100,
        currentBet: 40,
        streetBet: 0,
        chips: 1000,
        onAction: (a) => chosen = a,
      )));

      await tester.tap(find.text('Pot')); // 40 + 100
      await tester.pump();
      await tester.tap(find.text('Raise to 140'));
      expect(chosen!.amount, 140);

      await tester.tap(find.text('All-in')); // the chip
      await tester.pump();
      expect(find.text('All-in 1000'), findsOneWidget); // the button
      await tester.tap(find.text('All-in 1000'));
      expect(chosen!.amount, 1000);
    });

    testWidgets('nothing to call: you can check, and open the betting',
        (tester) async {
      PlayerAction? chosen;
      await tester.pumpWidget(wrap(ActionBar(
        options: const ActionOptions(
          canCheck: true,
          toCall: 0,
          canRaise: true,
          minRaiseTo: 20,
          maxRaiseTo: 500,
        ),
        pot: 60,
        currentBet: 0,
        streetBet: 0,
        chips: 500,
        onAction: (a) => chosen = a,
      )));

      expect(find.text('Check'), findsOneWidget);
      expect(find.textContaining('Call'), findsNothing);
      expect(find.text('Bet 20'), findsOneWidget);

      await tester.tap(find.text('Check'));
      expect(chosen!.type, ActionType.check);
    });

    testWidgets('when you cannot raise there is no raise control',
        (tester) async {
      await tester.pumpWidget(wrap(ActionBar(
        options: const ActionOptions(
          canCheck: false,
          toCall: 300,
          canRaise: false,
          minRaiseTo: 300,
          maxRaiseTo: 300,
        ),
        pot: 700,
        currentBet: 300,
        streetBet: 0,
        chips: 300,
        onAction: (_) {},
      )));

      expect(find.text('Call 300 (all-in)'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.textContaining('Raise'), findsNothing);
    });
  });

  group('PokerTable with chips', () {
    testWidgets('shows chips, the pot, names and statuses', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final deck = Deck().cards;
      final players = [
        for (int i = 0; i < 4; i++)
          Player('Player ${i + 1}')
            ..holeCards.addAll([deck[i * 2], deck[i * 2 + 1]]),
      ];

      await tester.pumpWidget(wrap(PokerTable(
        players: players,
        dealer: players.first,
        board: deck.sublist(30, 33),
        handNumber: 1,
        phaseLabel: 'Flop',
        equityOf: (_) => null,
        pot: 60,
        actor: players[1],
        chipsOf: (_) => 940,
        streetBetOf: (p) => identical(p, players[1]) ? 40 : 0,
        isFolded: (p) => identical(p, players[3]),
        nameOf: (p) => identical(p, players.first) ? 'You' : p.name,
        statusOf: (p) => identical(p, players[2]) ? 'Call 40' : null,
      )));
      await tester.pumpAndSettle();

      expect(find.text('Pot 60'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Player 1'), findsNothing); // renamed
      expect(find.text('940'), findsNWidgets(4));
      expect(find.text('bet 40'), findsOneWidget);
      expect(find.text('Call 40'), findsOneWidget);
      expect(find.text('D'), findsOneWidget);
    });

    for (final n in [2, 9]) {
      testWidgets('$n seats with chips fit a phone without overflow',
          (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final deck = Deck().cards;
        final players = [
          for (int i = 0; i < n; i++)
            Player('Player ${i + 1}')
              ..holeCards.addAll([deck[i * 2], deck[i * 2 + 1]]),
        ];

        await tester.pumpWidget(wrap(PokerTable(
          players: players,
          dealer: players.first,
          board: deck.sublist(30, 33),
          handNumber: 1,
          phaseLabel: 'Flop',
          equityOf: (_) => 0.25,
          pot: 120,
          actor: players.last,
          chipsOf: (_) => 1000,
          streetBetOf: (_) => 20,
          isFolded: (p) => identical(p, players.first),
          statusOf: (_) => 'Raise to 60',
        )));
        await tester.pumpAndSettle();

        expect(find.text('Pot 120'), findsOneWidget);
        expect(find.text('D'), findsOneWidget);
      });
    }
  });
}