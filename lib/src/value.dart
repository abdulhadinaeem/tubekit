import 'package:flutter/foundation.dart';
import 'error.dart';

/// What the player is doing.
enum TubekitStatus {
  /// Not started: no widget shows the player yet.
  idle,

  /// The player is being created.
  loading,

  /// Ready, and not started.
  ready,

  /// Playing.
  playing,

  /// Paused.
  paused,

  /// Waiting for data.
  buffering,

  /// Reached the end.
  ended,

  /// Failed. See [TubekitValue.error].
  error,
}

/// The state of a player, without the position, which changes far more often.
/// See [TubekitProgress] for that.
@immutable
class TubekitValue {
  /// Creates a value.
  const TubekitValue({
    this.status = TubekitStatus.idle,
    this.error,
    this.videoId,
    this.title = '',
    this.author = '',
    this.duration = Duration.zero,
    this.volume = 100,
    this.isMuted = false,
    this.speed = 1,
    this.isLive = false,
    this.isFullscreen = false,
    this.isAutoplayBlocked = false,
    this.captionLanguage,
    this.quality,
  });

  /// What the player is doing.
  final TubekitStatus status;

  /// The failure, when [status] is [TubekitStatus.error].
  final TubekitError? error;

  /// The current video.
  final String? videoId;

  /// The title, empty until YouTube reports it.
  final String title;

  /// The channel name, empty until YouTube reports it.
  final String author;

  /// The length, zero until known.
  final Duration duration;

  /// From 0 to 100.
  final int volume;

  /// Whether the player is muted.
  final bool isMuted;

  /// The playback speed.
  final double speed;

  /// Whether this is a live stream, as far as YouTube tells.
  final bool isLive;

  /// Whether the player is in fullscreen.
  final bool isFullscreen;

  /// Whether the browser refused to start without a tap.
  final bool isAutoplayBlocked;

  /// The language of the captions, or null when they are off.
  final String? captionLanguage;

  /// The quality YouTube plays now, such as `hd720`. Null until it tells.
  /// It can be read but not chosen: only viewers can, in YouTube's own controls.
  final String? quality;

  /// Whether commands reach the player right away.
  bool get isReady => switch (status) {
    TubekitStatus.idle || TubekitStatus.loading || TubekitStatus.error => false,
    _ => true,
  };

  /// Whether the video plays, or will as soon as it has data.
  bool get isPlaying =>
      status == TubekitStatus.playing || status == TubekitStatus.buffering;

  /// A copy with some fields replaced. [error] is always replaced.
  /// [captionLanguage] is a function, so that it can be set to null.
  TubekitValue copyWith({
    TubekitStatus? status,
    TubekitError? error,
    String? videoId,
    String? title,
    String? author,
    Duration? duration,
    int? volume,
    bool? isMuted,
    double? speed,
    bool? isLive,
    bool? isFullscreen,
    bool? isAutoplayBlocked,
    String? Function()? captionLanguage,
    String? quality,
  }) => TubekitValue(
    status: status ?? this.status,
    error: error,
    videoId: videoId ?? this.videoId,
    title: title ?? this.title,
    author: author ?? this.author,
    duration: duration ?? this.duration,
    volume: volume ?? this.volume,
    isMuted: isMuted ?? this.isMuted,
    speed: speed ?? this.speed,
    isLive: isLive ?? this.isLive,
    isFullscreen: isFullscreen ?? this.isFullscreen,
    isAutoplayBlocked: isAutoplayBlocked ?? this.isAutoplayBlocked,
    captionLanguage:
        captionLanguage == null ? this.captionLanguage : captionLanguage(),
    quality: quality ?? this.quality,
  );

  List<Object?> get _fields => [
    status, error, videoId, title, author, duration, volume, //
    isMuted, speed, isLive, isFullscreen, isAutoplayBlocked,
    captionLanguage, quality,
  ];

  @override
  bool operator ==(Object other) =>
      other is TubekitValue && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);

  @override
  String toString() => 'TubekitValue(${status.name}, $videoId, error: $error)';
}

/// How far playback is.
@immutable
class TubekitProgress {
  /// Creates a progress.
  const TubekitProgress({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = 0,
  });

  /// The current position.
  final Duration position;

  /// The length of the video.
  final Duration duration;

  /// The buffered part, from 0 to 1.
  final double buffered;

  /// The time left.
  Duration get remaining =>
      duration > position ? duration - position : Duration.zero;

  /// The played part, from 0 to 1.
  double get fraction =>
      duration > Duration.zero
          ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
          : 0;

  @override
  bool operator ==(Object other) =>
      other is TubekitProgress &&
      other.position == position &&
      other.duration == duration &&
      other.buffered == buffered;

  @override
  int get hashCode => Object.hash(position, duration, buffered);
}

/// A caption track of a video.
@immutable
class TubekitCaptionTrack {
  /// Creates a track.
  const TubekitCaptionTrack({required this.languageCode, required this.name});

  /// Such as `en`.
  final String languageCode;

  /// Such as `English`.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is TubekitCaptionTrack &&
      other.languageCode == languageCode &&
      other.name == name;

  @override
  int get hashCode => Object.hash(languageCode, name);
}
