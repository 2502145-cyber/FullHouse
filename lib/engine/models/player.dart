import 'card.dart';

/// One person at the table: a name and their 2 private (hole) cards.
class Player {
  final String name;
  final List<PlayingCard> holeCards = [];

  Player(this.name);

  @override
  String toString() => name;
}