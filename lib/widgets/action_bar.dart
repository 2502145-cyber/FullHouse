import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/betting/betting_action.dart';

/// YOUR controls: Fold, Check/Call, and a raise slider with quick sizes.
/// It only shows what is LEGAL right now (the engine tells it through
/// [options]) and reports the choice through [onAction].
class ActionBar extends StatefulWidget {
  final ActionOptions options;
  final int pot;
  final int currentBet; // the bet everybody must match
  final int streetBet; // what you have already put in this round
  final int chips; // your stack
  final ValueChanged<PlayerAction> onAction;

  const ActionBar({
    super.key,
    required this.options,
    required this.pot,
    required this.currentBet,
    required this.streetBet,
    required this.chips,
    required this.onAction,
  });

  @override
  State<ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<ActionBar> {
  late int _raiseTo = widget.options.minRaiseTo;

  @override
  void didUpdateWidget(ActionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final o = widget.options;
    final old = oldWidget.options;
    if (o.minRaiseTo != old.minRaiseTo || o.maxRaiseTo != old.maxRaiseTo) {
      _raiseTo = o.minRaiseTo; // a new situation: start from the minimum
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.options;
    final text = Theme.of(context).textTheme;

    final callLabel = o.canCheck
        ? 'Check'
        : 'Call ${o.toCall}${o.toCall >= widget.chips ? ' (all-in)' : ''}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(60),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => widget.onAction(const PlayerAction.fold()),
                  child: const Text('Fold'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () => widget.onAction(o.canCheck
                      ? const PlayerAction.check()
                      : const PlayerAction.call()),
                  child: Text(callLabel),
                ),
              ),
            ],
          ),
          if (o.canRaise) ..._raiseControls(o, text),
        ],
      ),
    );
  }

  List<Widget> _raiseControls(ActionOptions o, TextTheme text) {
    int clampTo(int v) => min(max(v, o.minRaiseTo), o.maxRaiseTo);
    final raiseTo = clampTo(_raiseTo);

    final allIn = raiseTo - widget.streetBet >= widget.chips;
    final raiseLabel = allIn
        ? 'All-in $raiseTo'
        : '${widget.currentBet == 0 ? 'Bet' : 'Raise to'} $raiseTo';

    final quick = <String, int>{
      'Min': o.minRaiseTo,
      '1/2 pot': clampTo(widget.currentBet + widget.pot ~/ 2),
      'Pot': clampTo(widget.currentBet + widget.pot),
      'All-in': o.maxRaiseTo,
    };

    return [
      const SizedBox(height: 8),
      if (o.maxRaiseTo > o.minRaiseTo)
        Slider(
          min: o.minRaiseTo.toDouble(),
          max: o.maxRaiseTo.toDouble(),
          value: raiseTo.toDouble(),
          onChanged: (v) => setState(() => _raiseTo = v.round()),
        ),
      Wrap(
        spacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final e in quick.entries)
            ActionChip(
              label: Text(e.key),
              onPressed: () => setState(() => _raiseTo = e.value),
            ),
        ],
      ),
      const SizedBox(height: 8),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.amber.shade700,
          foregroundColor: Colors.black,
        ),
        onPressed: () => widget.onAction(PlayerAction.raiseTo(raiseTo)),
        child: Text(raiseLabel),
      ),
    ];
  }
}