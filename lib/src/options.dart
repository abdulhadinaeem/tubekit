import 'package:flutter/foundation.dart';

/// Settings of a player. They are fixed once the player is created.
@immutable
class TubekitOptions {
  /// Creates options.
  const TubekitOptions({
    this.autoPlay = false,
    this.mute = false,
    this.loop = false,
    this.captionLanguage,
    this.interfaceLanguage,
    this.privacyEnhanced = false,
    this.appId,
    this.loadTimeout = const Duration(seconds: 40),
    this.progressInterval = const Duration(milliseconds: 250),
    this.speed = 1,
    this.volume = 100,
    this.showAnnotations = true,
    this.parameters = const {},
    this.onLinkTap,
  }) : assert(speed > 0),
       assert(volume >= 0 && volume <= 100);

  /// Starts once more than half of the player is visible, as YouTube requires.
  /// Browsers usually allow this only together with [mute].
  final bool autoPlay;

  /// Starts muted.
  final bool mute;

  /// Starts again at the end.
  final bool loop;

  /// Shows captions in this language from the start, such as `en`.
  final String? captionLanguage;

  /// The language of YouTube's own controls, such as `en`.
  final String? interfaceLanguage;

  /// Uses `youtube-nocookie.com`, where YouTube sets no cookies until the video
  /// plays. The first video after an app is installed can take much longer to
  /// load this way.
  final bool privacyEnhanced;

  /// How the app identifies itself to YouTube, such as `com.example.app`.
  /// Defaults to the application or bundle id. Not used on web, where the
  /// browser sends the address of the page.
  final String? appId;

  /// How long the player may take to get ready before it fails with a timeout.
  /// Halfway, it is loaded again once.
  final Duration loadTimeout;

  /// How often the position updates while playing.
  final Duration progressInterval;

  /// The speed to start with.
  final double speed;

  /// The volume to start with, from 0 to 100. iOS ignores it.
  final int volume;

  /// Whether YouTube shows annotations over the video.
  final bool showAnnotations;

  /// Any other [player parameters](https://developers.google.com/youtube/player_parameters#Parameters),
  /// such as `{'color': 'white'}`. They win over what tubekit sets, except for
  /// those that identify the app.
  final Map<String, Object> parameters;

  /// Called for links tapped in the player, such as the video title. Return
  /// true when handled; otherwise the link opens outside the app. Not called
  /// on web, where the browser opens links itself.
  final bool Function(Uri url)? onLinkTap;
}
