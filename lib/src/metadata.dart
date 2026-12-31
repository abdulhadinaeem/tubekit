import 'dart:convert';
import 'package:http/http.dart' as http;

/// Details of a video, without an API key and without creating a player.
class TubekitMetadata {
  /// Creates metadata.
  const TubekitMetadata({
    required this.videoId,
    required this.title,
    required this.author,
    required this.aspectRatio,
  });

  /// The video id.
  final String videoId;

  /// The title.
  final String title;

  /// The channel name.
  final String author;

  /// Width divided by height. Below 1 for vertical videos.
  final double aspectRatio;

  /// The address of the thumbnail.
  Uri get thumbnailUrl => thumbnailOf(videoId);

  /// The address of a video's thumbnail. [name] is a file name of YouTube, such
  /// as `maxresdefault`, which some videos do not have.
  static Uri thumbnailOf(String videoId, {String name = 'hqdefault'}) =>
      Uri.https('i.ytimg.com', '/vi/$videoId/$name.jpg');

  /// Asks YouTube's oEmbed service. Returns null when the video does not exist,
  /// is private, or can't be embedded. Throws when there is no connection.
  static Future<TubekitMetadata?> fetch(
    String videoId, {
    http.Client? client,
  }) async {
    final url = Uri.https('www.youtube.com', '/oembed', {
      // The /shorts/ form also reports the true shape of vertical videos.
      'url': 'https://www.youtube.com/shorts/$videoId',
      'format': 'json',
    });
    final response = await (client?.get(url) ?? http.get(url)).timeout(
      const Duration(seconds: 10),
    );
    if (response.statusCode != 200) return null;
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map) return null;
    final width = json['width'], height = json['height'];
    return TubekitMetadata(
      videoId: videoId,
      title: '${json['title'] ?? ''}',
      author: '${json['author_name'] ?? ''}',
      aspectRatio:
          width is num && height is num && width > 0 && height > 0
              ? width / height
              : 16 / 9,
    );
  }
}
