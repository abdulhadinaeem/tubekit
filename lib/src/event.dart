import 'error.dart';

/// Something that happened in the player.
sealed class TubekitEvent {
  const TubekitEvent();
}

/// The player is ready.
class TubekitReady extends TubekitEvent {
  /// Creates the event.
  const TubekitReady();
}

/// Playback started or continued.
class TubekitPlaying extends TubekitEvent {
  /// Creates the event.
  const TubekitPlaying();
}

/// Playback paused.
class TubekitPaused extends TubekitEvent {
  /// Creates the event.
  const TubekitPaused();
}

/// The video ended.
class TubekitEnded extends TubekitEvent {
  /// Creates the event.
  const TubekitEnded();
}

/// Another video is loaded.
class TubekitVideoChanged extends TubekitEvent {
  /// Creates the event.
  const TubekitVideoChanged(this.videoId);

  /// The new video.
  final String videoId;
}

/// The browser refused to start without a tap.
class TubekitAutoplayBlocked extends TubekitEvent {
  /// Creates the event.
  const TubekitAutoplayBlocked();
}

/// The player entered or left fullscreen.
class TubekitFullscreenChanged extends TubekitEvent {
  /// Creates the event.
  const TubekitFullscreenChanged(this.isFullscreen);

  /// Whether it is fullscreen now.
  final bool isFullscreen;
}

/// Playback failed.
class TubekitFailed extends TubekitEvent {
  /// Creates the event.
  const TubekitFailed(this.error);

  /// The failure.
  final TubekitError error;
}
