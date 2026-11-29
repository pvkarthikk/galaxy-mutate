import 'dart:math' as math;

/// Bounded reusable object pool with active-instance tracking and utilization
/// metrics to minimize GC pressure and prevent double-release or reuse of
/// still-active items.
class ObjectPool<T> {
  /// Creates an [ObjectPool] backed by [factory] up to [maxCapacity].
  ObjectPool({required this.factory, this.maxCapacity = 128});

  /// Factory callback used to allocate new instances when the pool is empty.
  final T Function() factory;

  /// Maximum number of idle instances retained in the pool.
  final int maxCapacity;

  final List<T> _available = <T>[];
  final Set<T> _inUse = Set<T>.identity();
  int _totalCreated = 0;
  int _totalAcquires = 0;
  int _poolHits = 0;
  int _peakActiveCount = 0;

  /// Current number of idle pooled instances waiting for reuse.
  int get pooledCount => _available.length;

  /// Current number of checked-out instances actively in use.
  int get activeCount => _inUse.length;

  /// Total instances allocated by [factory] over the pool's lifetime.
  int get totalCreated => _totalCreated;

  /// Total calls to [acquire].
  int get totalAcquires => _totalAcquires;

  /// Number of [acquire] calls satisfied from existing idle instances.
  int get poolHits => _poolHits;

  /// Peak concurrent [activeCount] observed.
  int get peakActiveCount => _peakActiveCount;

  /// Fraction of [acquire] calls satisfied without allocating (`[0.0, 1.0]`).
  double get hitRate =>
      _totalAcquires == 0 ? 1.0 : (_poolHits / _totalAcquires).clamp(0.0, 1.0);

  /// Returns an instance from the pool or allocates a fresh one via [factory].
  T acquire() {
    _totalAcquires++;
    final T item;
    if (_available.isEmpty) {
      _totalCreated++;
      item = factory();
    } else {
      _poolHits++;
      item = _available.removeLast();
    }
    _inUse.add(item);
    _peakActiveCount = math.max(_peakActiveCount, _inUse.length);
    return item;
  }

  /// Returns [item] to the pool if it is currently active and capacity allows.
  void release(T item) {
    if (!_inUse.remove(item)) {
      return;
    }
    if (_available.length < maxCapacity) {
      _available.add(item);
    }
  }

  /// Drops all retained pooled and tracked references.
  void clear() {
    _available.clear();
    _inUse.clear();
  }
}
