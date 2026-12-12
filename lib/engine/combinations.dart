import 'models/card.dart';

/// Calls [onDone] once for every way of choosing [need] cards from [pool]
/// (order does NOT matter, so {K, Q} is the same group as {Q, K}).
///
/// DSA: RECURSION + BACKTRACKING, the same idea as ExactOdds, but shared
/// so the multi-player odds can reuse it:
///   CHOOSE a card -> EXPLORE the rest -> UNCHOOSE it (backtrack).
/// The `start` index only moves forward, so every group appears exactly
/// once. The number of calls is C(pool, need).
///
/// Note: [onDone] receives the LIVE list that keeps changing afterwards,
/// so use it right away or copy it.
void forEachCombination(
  List<PlayingCard> pool,
  int need,
  void Function(List<PlayingCard> combination) onDone,
) {
  final chosen = <PlayingCard>[];

  void walk(int start) {
    // BASE CASE: we have picked enough cards.
    if (chosen.length == need) {
      onDone(chosen);
      return;
    }
    final stillNeeded = need - chosen.length;
    for (int i = start; i < pool.length; i++) {
      // Pruning: stop if there aren't enough cards left to finish.
      if (pool.length - i < stillNeeded) break;

      chosen.add(pool[i]); // CHOOSE
      walk(i + 1); // EXPLORE
      chosen.removeLast(); // UNCHOOSE (backtrack)
    }
  }

  walk(0);
}