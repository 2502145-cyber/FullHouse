import '../models/player.dart';

/// What a player can do on their turn.
/// (Betting and raising are the same action: "raise to N". If nobody has
/// bet yet, the log calls it a bet. Going all-in is just raising or
/// calling with your whole stack.)
enum ActionType { fold, check, call, raise }

/// One decision by one player.
class PlayerAction {
  final ActionType type;

  /// Only used by raise: the TOTAL the player has in this betting round
  /// after raising ("raise TO 60", not "raise BY 40").
  final int amount;

  const PlayerAction.fold()
      : type = ActionType.fold,
        amount = 0;
  const PlayerAction.check()
      : type = ActionType.check,
        amount = 0;
  const PlayerAction.call()
      : type = ActionType.call,
        amount = 0;
  const PlayerAction.raiseTo(this.amount) : type = ActionType.raise;

  @override
  String toString() =>
      type == ActionType.raise ? 'raise to $amount' : type.name;
}

/// What is legal RIGHT NOW for the player whose turn it is.
/// The screen uses this to enable or disable its buttons.
class ActionOptions {
  /// Nothing to call, so checking is allowed.
  final bool canCheck;

  /// Chips needed to call (0 when [canCheck]).
  final int toCall;

  final bool canRaise;

  /// The smallest and largest legal "raise to" totals. Only meaningful
  /// when [canRaise] is true. The largest is the player's all-in (or the
  /// most that everybody else could match).
  final int minRaiseTo;
  final int maxRaiseTo;

  const ActionOptions({
    required this.canCheck,
    required this.toCall,
    required this.canRaise,
    required this.minRaiseTo,
    required this.maxRaiseTo,
  });

  @override
  String toString() => 'check=$canCheck call=$toCall '
      'raise=$canRaise [$minRaiseTo..$maxRaiseTo]';
}

/// How a hand ended: who won, how much, and with what.
class HandOutcome {
  final List<Player> winners;
  final int pot;

  /// How many chips each winner received. Adds up to [pot] exactly.
  final Map<Player, int> payouts;

  /// The winning hand's name, or null if everybody else folded and
  /// nobody had to show their cards.
  final String? handName;

  const HandOutcome({
    required this.winners,
    required this.pot,
    required this.payouts,
    required this.handName,
  });

  bool get uncontested => handName == null;
}