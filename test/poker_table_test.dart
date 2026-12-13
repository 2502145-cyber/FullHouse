import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:full_house/engine/deck.dart';
import 'package:full_house/engine/models/player.dart';
import 'package:full_house/widgets/poker_table.dart';

void main() {
  // Draw the table for every player count on a phone and on a desktop,
  // and fail if anything overflows or crashes.
  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    for (int n = 2; n <= 9; n++) {
      testWidgets('table with $n players fits a ${size.width.toInt()}px screen',
          (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final deck = Deck().cards;
        final players = [
          for (int i = 0; i < n; i++)
            Player('Player ${i + 1}')
              ..holeCards.addAll([deck[i * 2], deck[i * 2 + 1]]),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PokerTable(
                  players: players,
                  dealer: players.first,
                  board: deck.sublist(30, 33),
                  handNumber: 1,
                  phaseLabel: 'Flop',
                  equityOf: (_) => 0.25,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle(); // let the dealing animations finish

        expect(find.text('Player 1'), findsOneWidget);
        expect(find.text('Player $n'), findsOneWidget);
        expect(find.text('D'), findsOneWidget); // one dealer chip
        expect(find.text('Flop'), findsOneWidget);
      });
    }
  }
}