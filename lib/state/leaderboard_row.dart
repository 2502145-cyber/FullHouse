import '../engine/models/player.dart';
import '../engine/multi_player_odds.dart';

/// One line of the dealer view's leaderboard, ready to draw.
///
/// The controller builds these, so the widget stays pure display.
/// [player] is always the REAL seat from the game (never an isolate copy).
class LeaderboardRow {
  final int position; // 1 = best; ties share a position (1, 1, 3)
  final Player player;
  final String? handLabel; // e.g. "Full House" (only from the flop on)
  final PlayerOdds? odds; // win / tie / lose counts, null while calculating
  final bool isWinner; // true at the showdown for the winner(s)

  const LeaderboardRow({
    required this.position,
    required this.player,
    this.handLabel,
    this.odds,
    this.isWinner = false,
  });

  double? get equity => odds?.equity;
}