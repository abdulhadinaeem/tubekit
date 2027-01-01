import 'package:flutter/widgets.dart';

/// How an engine creates its player.
@immutable
class EngineConfig {
  /// Creates a configuration.
  const EngineConfig({
    required this.host,
    required this.playerVars,
    this.videoId,
    this.appId,
    this.interactive = true,
    this.progressInterval = const Duration(milliseconds: 250),
  });

  /// The origin that serves the player.
  final String host;

  /// Parameters of the IFrame API.
  final Map<String, Object> playerVars;

  /// The first video, or null for a playlist.
  final String? videoId;

  /// The identity given by the app, or null for the default.
  final String? appId;

  /// Whether taps go to YouTube's player rather than to Flutter.
  final bool interactive;

  /// How often [EngineProgress] is sent while playing.
  final Duration progressInterval;
}

/// The part that talks to a real player. Implement it to use another one, or
/// use `FakePlayerEngine` from `package:tubekit/testing.dart` in tests.
abstract class PlayerEngine {
  /// Everything the player reports.
  Stream<EngineEvent> get events;

  /// Creates the player, or replaces it when called again. Completes once the
  /// player started loading; [EngineReady] tells when it can be used.
  Future<void> load(EngineConfig config);

  /// Calls a function of the IFrame API, or one of the extra functions of the
  /// bridge. Only called after [EngineReady].
  Future<Object?> call(String method, [List<Object?> args = const []]);

  /// Lets taps through to YouTube's player, or keeps them in Flutter.
  void setInteractive(bool interactive);

  /// Whether the platform has its own fullscreen, as browsers do. If not, the
  /// player widget moves into a fullscreen route.
  bool get hasOwnFullscreen;

  /// Enters or leaves the platform's fullscreen.
  Future<void> setOwnFullscreen(bool fullscreen);

  /// The widget that shows the player.
  Widget buildView(BuildContext context);

  /// Stops the player and frees it.
  Future<void> dispose();
}

/// Something a [PlayerEngine] reports.
sealed class EngineEvent {
  const EngineEvent();
}

/// The player accepts calls.
class EngineReady extends EngineEvent {
  /// Creates the event.
  const EngineReady();
}

/// The IFrame API state changed.
class EngineStateChanged extends EngineEvent {
  /// Creates the event.
  const EngineStateChanged(this.state);

  /// -1 not started, 0 ended, 1 playing, 2 paused, 3 buffering, 5 cued.
  final int state;
}

/// The regular update while playing.
class EngineProgress extends EngineEvent {
  /// Creates the event.
  const EngineProgress({
    required this.position,
    required this.duration,
    required this.buffered,
    required this.volume,
    required this.isMuted,
    required this.speed,
  });

  /// The position.
  final Duration position;

  /// The length.
  final Duration duration;

  /// The buffered part, from 0 to 1.
  final double buffered;

  /// From 0 to 100.
  final int volume;

  /// Whether the player is muted.
  final bool isMuted;

  /// The playback speed.
  final double speed;
}

/// Details of the current video.
class EngineVideoData extends EngineEvent {
  /// Creates the event.
  const EngineVideoData({
    required this.videoId,
    this.title = '',
    this.author = '',
    this.isLive = false,
  });

  /// The video id.
  final String videoId;

  /// The title.
  final String title;

  /// The channel name.
  final String author;

  /// Whether it is a live stream.
  final bool isLive;
}

/// YouTube changed the quality.
class EngineQualityChanged extends EngineEvent {
  /// Creates the event.
  const EngineQualityChanged(this.quality);

  /// Such as `hd720`.
  final String quality;
}

/// YouTube reported an error code.
class EngineErrorCode extends EngineEvent {
  /// Creates the event.
  const EngineErrorCode(this.code);

  /// The IFrame API code.
  final int code;
}

/// The player could not be downloaded.
class EngineLoadFailed extends EngineEvent {
  /// Creates the event.
  const EngineLoadFailed(this.details);

  /// Technical details.
  final String details;
}

/// Autoplay was refused.
class EngineAutoplayBlocked extends EngineEvent {
  /// Creates the event.
  const EngineAutoplayBlocked();
}

/// The viewer tapped a link in the player.
class EngineLinkTapped extends EngineEvent {
  /// Creates the event.
  const EngineLinkTapped(this.url);

  /// The link.
  final Uri url;
}

/// The platform's own fullscreen changed.
class EngineOwnFullscreen extends EngineEvent {
  /// Creates the event.
  const EngineOwnFullscreen(this.isFullscreen, {this.view, this.exit});

  /// Whether it is fullscreen now.
  final bool isFullscreen;

  /// On Android, the view to show in fullscreen.
  final Widget? view;

  /// On Android, tells the WebView that [view] was closed.
  final VoidCallback? exit;
}
