/// The kinds of things that can happen in a hand.
enum EventType {
  newHand, dealHole, burn, dealBoard, showdown, undo,
  blind, action, payout, bust, // Wave 12: the betting log lines
}/// One thing that happened, e.g. "Flop: Q♥ J♥ 2♣".
class GameEvent {
  final EventType type;
  final String description;

  const GameEvent(this.type, this.description);

  @override
  String toString() => description;
}

/// One box in the chain: holds an event and points to the next box.
class _QueueNode {
  final GameEvent event;
  _QueueNode? next;
  _QueueNode(this.event);
}

/// Our own hand-built QUEUE.
///
/// DSA: QUEUE (FIFO = First In, First Out), like a line at a counter.
/// Events are processed in the exact order they happened.
///
/// DSA: Built from LINKED NODES with a head (front) and a tail (back):
///   enqueue adds at the tail, dequeue removes from the head.
///   Both are O(1).
/// Why not a plain List? removeAt(0) on a list shifts every remaining item
/// left, which costs O(n) per dequeue. The linked version never shifts.
class EventQueue {
  _QueueNode? _head; // front of the line: next to leave
  _QueueNode? _tail; // back of the line: newest arrival
  int _length = 0;

  bool get isEmpty => _head == null;
  int get length => _length;

  /// ENQUEUE: join the back of the line. O(1).
  void enqueue(GameEvent event) {
    final node = _QueueNode(event);
    if (_tail == null) {
      // Empty queue: this node is both front and back.
      _head = node;
      _tail = node;
    } else {
      _tail!.next = node; // old last box points to the new one
      _tail = node; // the new one is now the back
    }
    _length++;
  }

  /// DEQUEUE: leave from the front. O(1).
  GameEvent dequeue() {
    final node = _head;
    if (node == null) throw StateError('Queue is empty');
    _head = node.next;
    if (_head == null) _tail = null; // line is now empty
    _length--;
    return node.event;
  }

  /// PEEK: see who is first without removing them. O(1).
  GameEvent peek() {
    final node = _head;
    if (node == null) throw StateError('Queue is empty');
    return node.event;
  }
}