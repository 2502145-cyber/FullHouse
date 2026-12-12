import 'max_heap.dart';

/// A PRIORITY QUEUE: the item with the HIGHEST priority always leaves
/// first, no matter when it arrived.
///
/// DSA: a priority queue is an ABSTRACT DATA TYPE (a promise about
/// behaviour: enqueue, dequeue-the-best, peek). A BINARY MAX-HEAP is one
/// way to IMPLEMENT it, and it's the way we use:
///   enqueue  O(log n)
///   dequeue  O(log n)   (always returns the highest priority)
///   peek     O(1)
/// Compare with a normal queue (FIFO), where arrival order decides who
/// leaves first. Here the [compare] function decides.
class PriorityQueue<T> {
  final MaxHeap<T> _heap;

  /// [compare] returns positive if a has HIGHER priority than b,
  /// negative if lower, and 0 if equal.
  PriorityQueue(int Function(T a, T b) compare) : _heap = MaxHeap<T>(compare);

  bool get isEmpty => _heap.isEmpty;
  int get length => _heap.length;

  void enqueue(T item) => _heap.insert(item);
  T dequeue() => _heap.extractMax();
  T peek() => _heap.peek();
}