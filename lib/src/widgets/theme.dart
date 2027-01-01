import 'package:flutter/widgets.dart';
import '../error.dart';

/// Colors and sizes of the controls.
@immutable
class TubekitTheme {
  /// Creates a theme.
  const TubekitTheme({
    this.foreground = const Color(0xFFFFFFFF),
    this.background = const Color(0xFF000000),
    this.accent = const Color(0xFFFF0033),
    this.track = const Color(0x55FFFFFF),
    this.scrim = const Color(0x66000000),
    this.iconSize = 24,
    this.textStyle = const TextStyle(fontSize: 13),
  });

  /// Icons and text.
  final Color foreground;

  /// Behind the control bar and around the video in fullscreen.
  final Color background;

  /// The played part, and the live mark.
  final Color accent;

  /// The part not played yet.
  final Color track;

  /// Behind overlay controls.
  final Color scrim;

  /// The size of icons. The area to tap is at least 44.
  final double iconSize;

  /// The style of text, without color.
  final TextStyle textStyle;
}

/// Every text the widgets show or announce. Replace them to translate.
@immutable
class TubekitLabels {
  /// Creates labels.
  const TubekitLabels({
    this.play = 'Play',
    this.pause = 'Pause',
    this.replay = 'Replay',
    this.mute = 'Mute',
    this.unmute = 'Unmute',
    this.enterFullscreen = 'Enter fullscreen',
    this.exitFullscreen = 'Exit fullscreen',
    this.speed = 'Playback speed',
    this.seekBar = 'Position',
    this.live = 'LIVE',
    this.showControls = 'Show controls',
    this.loading = 'Loading',
    this.retry = 'Try again',
    this.openInYoutube = 'Watch on YouTube',
    this.captions = 'Captions',
    this.off = 'Off',
    this.close = 'Close',
    this.next = 'Next video',
    this.previous = 'Previous video',
    this.skipForward = 'Skip forward',
    this.skipBack = 'Skip back',
    this.goToLive = 'Go to live',
    this.volume = 'Volume',
    this.backToPage = 'Back to the page',
    this.errorText = _defaultErrorText,
  });

  /// Play button.
  final String play;

  /// Pause button.
  final String pause;

  /// Play button at the end.
  final String replay;

  /// Mute button.
  final String mute;

  /// Unmute button.
  final String unmute;

  /// Fullscreen button.
  final String enterFullscreen;

  /// Fullscreen button, in fullscreen.
  final String exitFullscreen;

  /// Speed button.
  final String speed;

  /// Seek bar.
  final String seekBar;

  /// Mark of a live stream.
  final String live;

  /// Announced for the video while the controls are hidden.
  final String showControls;

  /// Announced while loading.
  final String loading;

  /// Retry button.
  final String retry;

  /// Button that opens YouTube.
  final String openInYoutube;

  /// Captions button.
  final String captions;

  /// Choice that turns captions off.
  final String off;

  /// Closes the choices, or the floating player.
  final String close;

  /// Next button of a playlist.
  final String next;

  /// Previous button of a playlist.
  final String previous;

  /// Skip button.
  final String skipForward;

  /// Skip back button.
  final String skipBack;

  /// Announced for the live mark, which jumps to the newest moment.
  final String goToLive;

  /// Volume slider.
  final String volume;

  /// Button of the floating player that returns to its place.
  final String backToPage;

  /// The message for an error.
  final String Function(TubekitError error) errorText;

  static String _defaultErrorText(TubekitError error) => switch (error.type) {
    TubekitErrorType.network => 'Check your internet connection.',
    TubekitErrorType.timeout => 'The video took too long to load.',
    TubekitErrorType.notFound => 'This video was removed or is private.',
    TubekitErrorType.embeddingDisabled =>
      'This video is not available in this app.',
    TubekitErrorType.unsupportedPlatform =>
      'Videos can\'t be played on this device.',
    _ => 'This video can\'t be played.',
  };
}
