import 'package:flutter/foundation.dart';

final _idPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');
final _listPattern = RegExp(r'^[A-Za-z0-9_-]{2,}$');
final _timePattern = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?$');

/// What to play: a video, or a YouTube playlist.
@immutable
class TubekitSource {
  /// A single video, by its 11-character id.
  ///
  /// Throws a [FormatException] when [id] is not a valid id.
  factory TubekitSource.video(String id, {Duration? startAt, Duration? endAt}) {
    if (!_idPattern.hasMatch(id)) {
      throw FormatException('Not a YouTube video id', id);
    }
    return TubekitSource._(videoId: id, startAt: startAt, endAt: endAt);
  }

  /// A YouTube playlist, by its id.
  factory TubekitSource.playlist(String id) {
    if (!_listPattern.hasMatch(id)) {
      throw FormatException('Not a YouTube playlist id', id);
    }
    return TubekitSource._(playlistId: id);
  }

  /// Any YouTube link, or a bare video id.
  ///
  /// Throws a [FormatException] when nothing playable is found. Use [tryParse]
  /// for input typed by a user.
  factory TubekitSource.url(String url) =>
      tryParse(url) ??
      (throw FormatException('Not a YouTube video or playlist link', url));

  const TubekitSource._({
    this.videoId,
    this.playlistId,
    this.startAt,
    this.endAt,
    this.isShort = false,
  });

  /// The video id, or null for a playlist.
  final String? videoId;

  /// The playlist id, or null for a single video.
  final String? playlistId;

  /// Where playback starts.
  final Duration? startAt;

  /// Where playback stops.
  final Duration? endAt;

  /// Whether the link was a `/shorts/` link, so probably a vertical video.
  final bool isShort;

  /// The page of this source on youtube.com.
  Uri get watchUrl =>
      videoId != null
          ? Uri.https('www.youtube.com', '/watch', {'v': videoId})
          : Uri.https('www.youtube.com', '/playlist', {'list': playlistId});

  /// A short link to share, such as `https://youtu.be/M7lc1UVf-VE?t=90`.
  Uri shareUrl({Duration? at}) {
    if (videoId == null) return watchUrl;
    final seconds = at?.inSeconds ?? 0;
    return Uri.https(
      'youtu.be',
      '/$videoId',
      seconds > 0 ? {'t': '$seconds'} : null,
    );
  }

  /// Reads a watch, short, live, embed, music or `youtu.be` link, or a bare id.
  /// Returns null when [input] is none of these.
  ///
  /// A link with both a video and a playlist gives the video.
  static TubekitSource? tryParse(String input) {
    final text = input.trim();
    if (_idPattern.hasMatch(text)) return TubekitSource._(videoId: text);

    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final Map<String, String> query;
    try {
      query = uri.queryParameters;
    } on ArgumentError {
      return null; // Malformed percent encoding.
    } on FormatException {
      return null;
    }

    String? id;
    var short = false;
    if (host == 'youtu.be' || host == 'www.youtu.be') {
      id = segments.firstOrNull;
    } else if (_isYoutube(host)) {
      if (segments.firstOrNull == 'watch') {
        id = query['v'] ?? (segments.length > 1 ? segments[1] : null);
      } else if (segments.length > 1 &&
          const {'shorts', 'live', 'embed', 'v', 'e'}.contains(segments[0])) {
        id = segments[1];
        short = segments[0] == 'shorts';
      }
    } else {
      return null;
    }

    // These words of embed links happen to look like video ids.
    const words = {'videoseries', 'live_stream'};
    if (id != null && _idPattern.hasMatch(id) && !words.contains(id)) {
      return TubekitSource._(
        videoId: id,
        startAt: _time(query['t'] ?? query['start']),
        endAt: _time(query['end']),
        isShort: short,
      );
    }
    final list = query['list'];
    if (list != null && _listPattern.hasMatch(list)) {
      return TubekitSource._(playlistId: list);
    }
    return null;
  }

  static bool _isYoutube(String host) => const [
    'youtube.com',
    'youtube-nocookie.com',
  ].any((d) => host == d || host.endsWith('.$d'));

  static Duration? _time(String? value) {
    if (value == null || value.isEmpty) return null;
    final m = _timePattern.firstMatch(value);
    if (m == null) return null;
    int part(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
    final d = Duration(hours: part(1), minutes: part(2), seconds: part(3));
    return d == Duration.zero ? null : d;
  }

  @override
  bool operator ==(Object other) =>
      other is TubekitSource &&
      other.videoId == videoId &&
      other.playlistId == playlistId &&
      other.startAt == startAt &&
      other.endAt == endAt &&
      other.isShort == isShort;

  @override
  int get hashCode => Object.hash(videoId, playlistId, startAt, endAt, isShort);

  @override
  String toString() => 'TubekitSource(${videoId ?? 'playlist $playlistId'})';
}
