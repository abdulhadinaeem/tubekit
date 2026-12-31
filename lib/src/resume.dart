/// Remembers where the viewer stopped. Implement it with the storage your app
/// already uses, such as `shared_preferences` or a database.
abstract interface class TubekitResumeStore {
  /// The saved position of a video, or null.
  Future<Duration?> read(String videoId);

  /// Saves a position.
  Future<void> write(String videoId, Duration position);

  /// Forgets a video, once it is watched.
  Future<void> remove(String videoId);
}

/// Remembers positions until the app closes.
class MemoryResumeStore implements TubekitResumeStore {
  final _positions = <String, Duration>{};

  @override
  Future<Duration?> read(String videoId) async => _positions[videoId];

  @override
  Future<void> write(String videoId, Duration position) async =>
      _positions[videoId] = position;

  @override
  Future<void> remove(String videoId) async => _positions.remove(videoId);
}
