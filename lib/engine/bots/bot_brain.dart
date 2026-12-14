import 'dart:math';

import '../betting/betting_action.dart';
import '../betting/betting_table.dart';
import '../models/card.dart';
import '../models/player.dart';
import '../multi_player_odds.dart';
import 'decision_tree.dart';

/// A bot's personality. It is just three numbers, so one tree serves
/// every personality (no copy-pasted code).
class BotStyle {
  final String name;

  /// How far ABOVE a fair share of the pot counts as a "strong" hand.
  /// 0 = anything better than average, 1 = only a sure win.
  final double strongFraction;

  /// Extra win chance (over the pot odds) the bot demands before calling.
  final double callMargin;

  /// Chance (0 to 1) of betting with a weak hand when checking is free.
  final double bluffChance;

  const BotStyle(
    this.name, {
    required this.strongFraction,
    required this.callMargin,
    required this.bluffChance,
  });

  static const careful = BotStyle('Careful',
      strongFraction: 0.50, callMargin: 0.06, bluffChance: 0.02);
  static const balanced = BotStyle('Balanced',
      strongFraction: 0.40, callMargin: 0.03, bluffChance: 0.06);
  static const aggressive = BotStyle('Aggressive',
      strongFraction: 0.30, callMargin: 0.00, bluffChance: 0.15);

  static const List<BotStyle> all = [careful, balanced, aggressive];

  /// The win chance that counts as "strong". It is relative to a FAIR
  /// share: with 2 players a fair share is 50%, with 9 players only 11%,
  /// so "strong" must scale with the number of opponents.
  double strongThreshold(int opponents) {
    final fair = 1 / (opponents + 1);
    return fair + (1 - fair) * strongFraction;
  }
}

/// Everything the tree's questions can look at. Built from what a real
/// player could see: their own cards (through [equity]), the pot, the
/// bets and their chips. Never an opponent's cards.
class BotSituation {
  /// Win chance (a tie counts as a split), from 0 to 1.
  final double equity;
  final ActionOptions options;
  final int pot;
  final int chips; // the bot's own stack
  final int currentBet;
  final int bigBlind;
  final int opponents; // players still in the hand, besides the bot

  /// A random number from 0 to 1, drawn once per decision. Questions that
  /// involve luck (bluffing) compare against it, so tests can pass a fixed
  /// roll and get a repeatable answer.
  final double roll;

  const BotSituation({
    required this.equity,
    required this.options,
    required this.pot,
    required this.chips,
    required this.currentBet,
    required this.bigBlind,
    required this.opponents,
    required this.roll,
  });

  int get toCall => options.toCall;

  /// POT ODDS: the share of the final pot that you must pay to call.
  /// Pay 50 to win a pot of 150 (200 after your call) -> 50 / 200 = 25%.
  /// If your win chance beats 25%, calling is profitable in the long run.
  double get potOdds => toCall == 0 ? 0.0 : toCall / (pot + toCall);
}

/// What the bot decided, and why.
class BotDecision {
  final PlayerAction action;
  final double equity;
  final double potOdds;

  /// The questions answered on the way down the tree, ending with the
  /// leaf. A screen can show this as the bot's "reasoning".
  final List<String> path;

  const BotDecision({
    required this.action,
    required this.equity,
    required this.potOdds,
    required this.path,
  });

  String get explanation => path.join(' → ');
}

typedef BotTree = DecisionNode<BotSituation, PlayerAction>;

// Small helpers so the tree below reads like a list of questions.
BotTree _ask(
  String question,
  bool Function(BotSituation) test, {
  required BotTree yes,
  required BotTree no,
}) =>
    DecisionBranch<BotSituation, PlayerAction>(question, test,
        yes: yes, no: no);

BotTree _do(String label, PlayerAction Function(BotSituation) build) =>
    DecisionLeaf<BotSituation, PlayerAction>(label, build);

/// Raise to the current bet plus a fraction of the pot (at least one big
/// blind), kept inside the legal range.
PlayerAction _raise(BotSituation s, double potFraction) {
  final o = s.options;
  final wanted = s.currentBet + max(s.bigBlind, (s.pot * potFraction).round());
  return PlayerAction.raiseTo(min(max(wanted, o.minRaiseTo), o.maxRaiseTo));
}

/// A monster bets big, a merely strong hand bets smaller.
double _valueFraction(BotSituation s) => s.equity >= 0.8 ? 0.9 : 0.55;

/// A computer player.
///
/// Each turn has two parts:
///  1. [estimateEquity]: the HEAVY part. Monte Carlo against unknown
///     hands, which costs trials x players hand evaluations.
///  2. [decide]: the CHEAP part. Walk the decision tree, at most 4 steps.
/// Keeping them apart means the screen can run the heavy part in the
/// background and the tree is instant.
class BotBrain {
  final BotStyle style;

  /// Total hand evaluations a decision may spend. Trials are this budget
  /// divided by the number of players, so a 9-player table costs about
  /// the same per decision as a 2-player one.
  final int trialBudget;
  final int minTrials;
  final Random _random;

  BotBrain(
    this.style, {
    this.trialBudget = 12000,
    this.minTrials = 300,
    Random? random,
  }) : _random = random ?? Random();

  /// The decision tree. Questions run top to bottom:
  ///
  ///   Is checking free?
  ///     yes: Strong hand and able to bet?   -> bet for value
  ///          else Feeling like a bluff?     -> bluff
  ///          else                           -> check
  ///     no:  Strong hand and able to raise? -> raise for value
  ///          else Would calling use all my chips?
  ///            yes: equity beats pot odds by a wide margin? call / fold
  ///            no:  equity beats pot odds?                  call / fold
  late final BotTree tree = _buildTree();

  BotTree _buildTree() {
    bool strong(BotSituation s) =>
        s.equity >= style.strongThreshold(s.opponents);

    final call = _do('call', (_) => const PlayerAction.call());
    final fold = _do('fold', (_) => const PlayerAction.fold());

    return _ask(
      'Is checking free?',
      (s) => s.options.canCheck,
      // Nobody has bet: we may check for nothing.
      yes: _ask(
        'Strong hand and able to bet?',
        (s) => strong(s) && s.options.canRaise,
        yes: _do('bet for value', (s) => _raise(s, _valueFraction(s))),
        no: _ask(
          'Feeling like a bluff?',
          (s) => s.options.canRaise && s.roll < style.bluffChance,
          yes: _do('bluff', (s) => _raise(s, 0.5)),
          no: _do('check', (_) => const PlayerAction.check()),
        ),
      ),
      // Somebody bet: we must pay, raise or fold.
      no: _ask(
        'Strong hand and able to raise?',
        (s) => strong(s) && s.options.canRaise,
        yes: _do('raise for value', (s) => _raise(s, _valueFraction(s))),
        no: _ask(
          'Would calling use all my chips?',
          (s) => s.toCall >= s.chips,
          // An all-in call risks everything, so demand a bigger edge.
          yes: _ask(
            'Equity beats pot odds by a wide margin?',
            (s) => s.equity >= s.potOdds + 2 * style.callMargin,
            yes: call,
            no: fold,
          ),
          no: _ask(
            'Does equity beat the pot odds?',
            (s) => s.equity >= s.potOdds + style.callMargin,
            yes: call,
            no: fold,
          ),
        ),
      ),
    );
  }

  /// The HEAVY part: this bot's chance of winning against [opponents]
  /// unknown hands, given ONLY its own cards and the [board].
  /// DSA: RANDOMIZED ALGORITHM (Monte Carlo), the same engine as before.
  double estimateEquity(
    Player bot,
    List<PlayingCard> board,
    int opponents, {
    int? trials,
  }) {
    final n = trials ?? max(minTrials, trialBudget ~/ (opponents + 1));
    return MultiPlayerOdds(random: _random)
        .simulateAgainstUnknown(bot, board,
            opponents: opponents, trials: n)
        .equity;
  }

  /// The CHEAP part: walk the tree. Pure: the same situation always
  /// gives the same decision.
  BotDecision decide(BotSituation s) {
    final path = <String>[];
    final action = tree.walk(s, path);
    return BotDecision(
      action: action,
      equity: s.equity,
      potOdds: s.potOdds,
      path: path,
    );
  }

  /// Look at the table the way a real player would, then decide.
  /// This does NOT change the table.
  BotDecision think(BettingTable table) {
    final bot = table.actor;
    if (bot == null) throw StateError('Nobody is to act right now');

    final opponents = table.game.playersInHand.length - 1;
    final equity = estimateEquity(bot, table.game.board, opponents);

    return decide(BotSituation(
      equity: equity,
      options: table.options,
      pot: table.pot,
      chips: table.chipsOf(bot),
      currentBet: table.currentBet,
      bigBlind: table.bigBlind,
      opponents: opponents,
      roll: _random.nextDouble(),
    ));
  }

  /// Think, then actually take the action.
  BotDecision playTurn(BettingTable table) {
    final decision = think(table);
    table.act(decision.action);
    return decision;
  }
}