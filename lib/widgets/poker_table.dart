import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/models/card.dart';
import '../engine/models/player.dart';
import 'card_widget.dart';
import 'dealt_card.dart';

/// The oval table with players seated around it.
/// Pure display: it knows how to DRAW a table, nothing about poker rules.
class PokerTable extends StatelessWidget {
  final List<Player> players;
  final Player dealer;
  final List<PlayingCard> board;
  final int handNumber;
  final String phaseLabel;
  final List<Player> winners;

  /// Each player's chance of winning (0 to 1), or null if not ready.
  final double? Function(Player) equityOf;

  /// Whether to show a player's cards face-up. The dealer/audience view
  /// shows everyone; the player view will only show YOUR seat.
  final bool Function(Player) showCards;

  const PokerTable({
    super.key,
    required this.players,
    required this.dealer,
    required this.board,
    required this.handNumber,
    required this.phaseLabel,
    required this.equityOf,
    this.winners = const [],
    this.showCards = _showAll,
  });

  static bool _showAll(Player _) => true;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final narrow = w < 600;
        final h = narrow ? w * 1.25 : w * 0.62; // taller on phones
        final seatW = (w * (narrow ? 0.27 : 0.14)).clamp(78.0, 118.0).toDouble();
        final seatH = seatW;
        final n = players.length;

        // Seats sit on an ellipse. rx / ry are its half-width / half-height.
        final rx = (w - seatW) / 2;
        final ry = (h - seatH) / 2;

        final boardCardW =
            ((w - 2 * seatW - 24) / 5).clamp(26.0, 54.0).toDouble();
        final dealerIndex = players.indexOf(dealer);

        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            children: [
              // The felt, inset so the seats overlap its edge.
              Positioned(
                left: seatW * 0.35,
                right: seatW * 0.35,
                top: seatH * 0.35,
                bottom: seatH * 0.35,
                child: const _Felt(),
              ),

              // Phase name and the 5 shared board cards in the middle.
              Center(
                child: _Board(
                  board: board,
                  handNumber: handNumber,
                  phaseLabel: phaseLabel,
                  cardWidth: boardCardW,
                ),
              ),

              // The seats. Seat 0 is at the bottom; going up in index
              // goes CLOCKWISE around the table, the same order as the
              // circular list in the engine.
              for (int i = 0; i < n; i++)
                _seatAt(
                  i: i,
                  n: n,
                  centerX: w / 2,
                  centerY: h / 2,
                  rx: rx,
                  ry: ry,
                  seatW: seatW,
                  seatH: seatH,
                  dealerIndex: dealerIndex,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _seatAt({
    required int i,
    required int n,
    required double centerX,
    required double centerY,
    required double rx,
    required double ry,
    required double seatW,
    required double seatH,
    required int dealerIndex,
  }) {
    // Polar -> screen position. On screen y grows DOWNWARD, so pi/2 is the
    // bottom and increasing the angle moves clockwise.
    final angle = pi / 2 + 2 * pi * i / n;
    final x = centerX + rx * cos(angle);
    final y = centerY + ry * sin(angle);

    final player = players[i];
    final equity = equityOf(player);

    // Who gets their card first? The seat AFTER the dealer (position 0),
    // the dealer last. This mirrors the engine's dealing order.
    final dealPosition = dealerIndex < 0 ? i : (i - dealerIndex - 1) % n;

    return Positioned(
      left: x - seatW / 2,
      top: y - seatH / 2,
      width: seatW,
      height: seatH,
      child: _Seat(
        player: player,
        handNumber: handNumber,
        dealPosition: dealPosition,
        seatCount: n,
        isDealer: identical(player, dealer),
        isWinner: winners.contains(player),
        faceUp: showCards(player),
        equityText:
            equity == null ? null : '${(equity * 100).toStringAsFixed(1)}%',
        cardWidth: seatW * 0.32,
      ),
    );
  }
}

/// The green felt with a wooden rail.
class _Felt extends StatelessWidget {
  const _Felt();

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Container(
        padding: const EdgeInsets.all(12),
        color: const Color(0xFF5D4037), // the rail
        child: ClipOval(
          child: Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                colors: [Color(0xFF2E7D32), Color(0xFF1B5E20)],
                radius: 0.9,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The phase label and the 5 board slots.
class _Board extends StatelessWidget {
  final List<PlayingCard> board;
  final int handNumber;
  final String phaseLabel;
  final double cardWidth;

  const _Board({
    required this.board,
    required this.handNumber,
    required this.phaseLabel,
    required this.cardWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          phaseLabel,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < 5; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: i < board.length
                    ? DealtCard(
                        // A new key each hand makes the card animate again.
                        key: ValueKey('h$handNumber-${board[i]}'),
                        card: board[i],
                        width: cardWidth,
                        // The 3 flop cards arrive one after another.
                        delayMs: (i < 3 ? i : 0) * 140,
                      )
                    : CardWidget(card: null, width: cardWidth),
              ),
          ],
        ),
      ],
    );
  }
}

/// One player's seat: name, dealer chip, 2 cards, win chance.
class _Seat extends StatelessWidget {
  final Player player;
  final int handNumber;
  final int dealPosition;
  final int seatCount;
  final bool isDealer;
  final bool isWinner;
  final bool faceUp;
  final String? equityText;
  final double cardWidth;

  const _Seat({
    required this.player,
    required this.handNumber,
    required this.dealPosition,
    required this.seatCount,
    required this.isDealer,
    required this.isWinner,
    required this.faceUp,
    required this.equityText,
    required this.cardWidth,
  });

  Widget _card(int c) {
    final cards = player.holeCards;
    if (c >= cards.length) return CardWidget(card: null, width: cardWidth);
    if (!faceUp) return _CardBack(width: cardWidth);

    // Dealing is ONE card at a time around the table, twice. So the
    // delay grows with (lap x seats + position in the lap).
    final delay = (c * seatCount + dealPosition) * 80;
    return DealtCard(
      key: ValueKey('h$handNumber-${player.name}-$c-${cards[c]}'),
      card: cards[c],
      width: cardWidth,
      delayMs: delay,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(150),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isWinner ? Colors.amber : Colors.white24,
          width: isWinner ? 3 : 1,
        ),
        boxShadow: isWinner
            ? [
                BoxShadow(
                  color: Colors.amber.withAlpha(120),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      // FittedBox shrinks the content if a seat is ever too small, so
      // nothing can overflow on tiny screens.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isWinner ? '🏆 ${player.name}' : player.name,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold),
                ),
                if (isDealer)
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.amber,
                      shape: BoxShape.circle,
                    ),
                    child: const Text(
                      'D',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int c = 0; c < 2; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _card(c),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              equityText ?? ' ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade300,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The back of a card, for hidden hands.
class _CardBack extends StatelessWidget {
  final double width;
  const _CardBack({required this.width});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: width * 1.4,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.blue.shade800,
        borderRadius: BorderRadius.circular(width * 0.12),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        '♠',
        style: TextStyle(color: Colors.white54, fontSize: width * 0.5),
      ),
    );
  }
}