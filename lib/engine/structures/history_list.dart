import 'event_queue.dart';

class _HistoryNode {
  final GameEvent event;
  _HistoryNode? next;
  _HistoryNode(this.event);
}

/// The hand history: a log of everything that happened, in order.
///
/// DSA: SINGLY LINKED LIST with a TAIL POINTER.
/// Each node holds one event and points to the next node. Because we keep
/// a pointer to the last node, append is O(1). Without the tail pointer
/// we would walk the whole list every time, which is O(n).
///
/// Why a linked list for a log? We only ever add to the end and read from
/// start to finish. We never need "give me item #7 quickly" (that's what
/// arrays are good at), so we don't pay for array resizing.
class HistoryList {
  _HistoryNode? _head;
  _HistoryNode? _tail;
  int _length = 0;

  int get length => _length;
  bool get isEmpty => _head == null;

  /// The most recent event, or null if the history is empty. O(1).
  GameEvent? get last => _tail?.event;

  /// APPEND: add to the end. O(1) thanks to the tail pointer.
  void append(GameEvent event) {
    final node = _HistoryNode(event);
    if (_tail == null) {
      _head = node;
      _tail = node;
    } else {
      _tail!.next = node;
      _tail = node;
    }
    _length++;
  }

  /// TRAVERSAL: follow the "next" pointers from head to tail. O(n).
  List<GameEvent> toList() {
    final result = <GameEvent>[];
    _HistoryNode? current = _head;
    while (current != null) {
      result.add(current.event);
      current = current.next;
    }
    return result;
  }

  void clear() {
    _head = null;
    _tail = null;
    _length = 0;
  }
}