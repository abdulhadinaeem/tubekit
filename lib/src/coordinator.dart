import 'controller.dart';

/// Keeps a single player playing at a time. All controllers share [instance]
/// unless they are given another one.
class TubekitCoordinator {
  /// The default coordinator.
  static final instance = TubekitCoordinator();

  TubekitController? _active;

  /// The player that plays now, or played last.
  TubekitController? get active => _active;

  /// Makes [controller] the active one and pauses the previous.
  void claim(TubekitController controller) {
    final previous = _active;
    _active = controller;
    if (previous != null && previous != controller) previous.pause();
  }

  /// Pauses the player that plays, for example before your app plays a sound.
  void pauseActive() => _active?.pause();

  /// Forgets [controller]. Called when it is disposed.
  void release(TubekitController controller) {
    if (_active == controller) _active = null;
  }
}
