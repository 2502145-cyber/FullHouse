import '../models/player.dart';

class _PlayerNode {
  final Player player;
  late _PlayerNode next;
  _PlayerNode(this.player);
}

/// Players seated around the table.
///
/// DSA: CIRCULAR SINGLY LINKED LIST.
/// Each seat points to the next seat, and the LAST seat points back to the
/// FIRST. There is no "end", so moving the dealer button or finding "the
/// player after me" needs no wrap-around code: just follow `next`.
///
/// We keep a pointer to the TAIL (last seat). Then tail.next is the head,
/// so we can reach both ends in O(1).
class PlayerCircle {
  _PlayerNode? _tail; // last seat added; _tail.next is the first seat
  _PlayerNode? _dealer; // who currently holds the dealer button
  int _length = 0;

  int get length => _length;
  bool get isEmpty => _tail == null;

  /// The player holding the dealer button.
  Player? get dealer => _dealer?.player;

  /// ADD a player to the end of the circle. O(1).
  void add(Player player) {
    final node = _PlayerNode(player);
    if (_tail == null) {
      // First player: they point to themselves, a circle of one.
      node.next = node;
      _tail = node;
      _dealer = node;
    } else {
      node.next = _tail!.next; // new seat points to the first seat
      _tail!.next = node; // old last seat points to the new one
      _tail = node; // new seat is now the last
    }
    _length++;
  }

  /// MOVE THE DEALER BUTTON one seat clockwise. O(1).
  /// After the last player it wraps to the first, with no special case.
  void advanceDealer() {
    if (_dealer == null) throw StateError('No players at the table');
    _dealer = _dealer!.next;
  }

  /// Everyone in seating order, starting from the dealer. O(n).
  /// Follows `next` exactly [length] times, so it stops after one lap.
  List<Player> playersFromDealer() {
    final result = <Player>[];
    _PlayerNode? current = _dealer;
    for (int i = 0; i < _length; i++) {
      result.add(current!.player);
      current = current.next;
    }
    return result;
  }

  /// REMOVE a player (e.g. they left the table). O(n) to find them, then
  /// O(1) to unlink them. Returns false if they weren't seated.
  bool remove(Player player) {
    if (_tail == null) return false;

    // Walk the circle keeping track of the seat just BEFORE `node`.
    _PlayerNode prev = _tail!;
    _PlayerNode node = _tail!.next;
    for (int i = 0; i < _length; i++) {
      if (identical(node.player, player)) {
        if (_length == 1) {
          // The only player left: the circle becomes empty.
          _tail = null;
          _dealer = null;
        } else {
          prev.next = node.next; // skip over the removed seat
          if (identical(node, _tail)) _tail = prev;
          if (identical(node, _dealer)) _dealer = node.next;
        }
        _length--;
        return true;
      }
      prev = node;
      node = node.next;
    }
    return false;
  }
}