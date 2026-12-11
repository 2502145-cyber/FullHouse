/// A MAX-HEAP: the biggest item is always at the top.
///
/// DSA: BINARY HEAP stored inside an ARRAY. A heap is a tree where every
/// parent is >= its children, but we store it in a plain list:
///     parent of i      = (i - 1) ~/ 2
///     left child of i  = 2i + 1
///     right child of i = 2i + 2
/// So no node objects or pointers are needed.
///
/// Complexity:
///   peek         O(1)      (the max is always index 0)
///   insert       O(log n)  (sift UP at most the tree height)
///   extractMax   O(log n)  (sift DOWN at most the tree height)
/// The tree height is log2(n), because the tree is always completely
/// filled level by level.
///
/// [_compare] says which item is bigger: it returns a positive number if
/// a > b, negative if a < b, and 0 if equal.
class MaxHeap<T> {
  final List<T> _items = [];
  final int Function(T a, T b) _compare;

  MaxHeap(this._compare);

  bool get isEmpty => _items.isEmpty;
  int get length => _items.length;

  /// Look at the biggest item without removing it. O(1).
  T peek() {
    if (_items.isEmpty) throw StateError('Heap is empty');
    return _items[0];
  }

  /// INSERT: add at the end, then SIFT UP: swap with the parent while
  /// bigger than it. O(log n).
  void insert(T item) {
    _items.add(item);
    _siftUp(_items.length - 1);
  }

  /// EXTRACT MAX: take the root, move the LAST item into its place, then
  /// SIFT DOWN: swap with the bigger child until the heap rule is restored.
  /// O(log n).
  T extractMax() {
    if (_items.isEmpty) throw StateError('Heap is empty');
    final top = _items[0];
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      _siftDown(0);
    }
    return top;
  }

  void _siftUp(int i) {
    while (i > 0) {
      final parent = (i - 1) ~/ 2;
      if (_compare(_items[i], _items[parent]) <= 0) break; // rule holds
      _swap(i, parent);
      i = parent;
    }
  }

  void _siftDown(int i) {
    final n = _items.length;
    while (true) {
      final left = 2 * i + 1;
      final right = 2 * i + 2;
      int largest = i;
      if (left < n && _compare(_items[left], _items[largest]) > 0) {
        largest = left;
      }
      if (right < n && _compare(_items[right], _items[largest]) > 0) {
        largest = right;
      }
      if (largest == i) break; // rule holds
      _swap(i, largest);
      i = largest;
    }
  }

  void _swap(int a, int b) {
    final temp = _items[a];
    _items[a] = _items[b];
    _items[b] = temp;
  }
}