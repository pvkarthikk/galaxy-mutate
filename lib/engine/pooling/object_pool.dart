/// Bounded reusable object pool to minimize GC pressure during combat.
class ObjectPool<T> {
  /// Creates an [ObjectPool] backed by [factory] up to [maxCapacity].
  ObjectPool({required this.factory, this.maxCapacity = 128});

  /// Factory callback used to allocate new instances when the pool is empty.
  final T Function() factory;

  /// Maximum number of idle instances retained in the pool.
  final int maxCapacity;

  final List<T> _available = <T>[];

  /// Current number of idle pooled instances waiting for reuse.
  int get pooledCount => _available.length;

  /// Returns an instance from the pool or allocates a fresh one via [factory].
  T acquire() => _available.isEmpty ? factory() : _available.removeLast();

  /// Returns [item] to the pool if capacity allows.
  void release(T item) {
    if (_available.length < maxCapacity) {
      _available.add(item);
    }
  }

  /// Drops all retained pooled instances.
  void clear() => _available.clear();
}
