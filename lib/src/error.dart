/// Why a video could not be played.
enum TubekitErrorType {
  /// YouTube rejected the video id or a player parameter (code 2).
  invalidRequest,

  /// The WebView or browser could not play the video (code 5).
  html5,

  /// The video was removed or is private (code 100).
  notFound,

  /// The owner does not allow embedding (codes 101 and 150). YouTube also
  /// reports this for some videos that do not exist.
  embeddingDisabled,

  /// The app did not identify itself to YouTube (code 153). See
  /// `TubekitOptions.appId`.
  identityMissing,

  /// The player could not be downloaded.
  network,

  /// The player was not ready in time.
  timeout,

  /// tubekit has no player for this platform, such as Windows or Linux.
  unsupportedPlatform,

  /// Anything else. See [TubekitError.code].
  unknown,
}

/// A playback failure.
class TubekitError implements Exception {
  /// Creates an error.
  const TubekitError(this.type, {this.code, this.details});

  /// Maps an error code of the IFrame API.
  factory TubekitError.fromCode(int code) => TubekitError(switch (code) {
    2 => TubekitErrorType.invalidRequest,
    5 => TubekitErrorType.html5,
    100 => TubekitErrorType.notFound,
    101 || 150 => TubekitErrorType.embeddingDisabled,
    153 => TubekitErrorType.identityMissing,
    _ => TubekitErrorType.unknown,
  }, code: code);

  /// The kind of failure.
  final TubekitErrorType type;

  /// The IFrame API code, when YouTube reported the error.
  final int? code;

  /// Technical details, for logs.
  final String? details;

  /// Whether trying the same video again may work.
  bool get canRetry => switch (type) {
    TubekitErrorType.network ||
    TubekitErrorType.timeout ||
    TubekitErrorType.html5 ||
    TubekitErrorType.unknown => true,
    _ => false,
  };

  @override
  String toString() =>
      'TubekitError(${type.name}'
      '${code == null ? '' : ', code $code'}'
      '${details == null ? '' : ', $details'})';
}
