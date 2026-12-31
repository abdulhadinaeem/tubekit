import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/tubekit.dart';

void main() {
  const id = 'M7lc1UVf-VE';

  group('finds the video in', () {
    for (final link in [
      id,
      ' $id ',
      'https://www.youtube.com/watch?v=$id',
      'http://youtube.com/watch?v=$id',
      'youtube.com/watch?v=$id',
      'https://m.youtube.com/watch?v=$id&feature=share',
      'https://music.youtube.com/watch?v=$id',
      'https://www.youtube.com/watch?feature=x&v=$id',
      'https://www.youtube.com/watch?v=$id&list=PL123456',
      'https://youtu.be/$id',
      'https://youtu.be/$id?si=abcDEF',
      'https://www.youtube.com/shorts/$id',
      'https://youtube.com/shorts/$id?feature=share',
      'https://www.youtube.com/live/$id?si=abc',
      'https://www.youtube.com/embed/$id',
      'https://www.youtube-nocookie.com/embed/$id?rel=0',
      'https://www.youtube.com/v/$id',
      'HTTPS://WWW.YOUTUBE.COM/watch?v=$id',
    ]) {
      test(link, () => expect(TubekitSource.tryParse(link)?.videoId, id));
    }
  });

  group('rejects', () {
    for (final link in [
      '',
      'hello',
      'M7lc1UVf-V',
      'https://vimeo.com/123456789',
      'https://notyoutube.com/watch?v=$id',
      'https://youtube.com.evil.com/watch?v=$id',
      'https://www.youtube.com/watch',
      'https://www.youtube.com/watch?v=short',
      'https://www.youtube.com/@channel',
      'https://www.youtube.com/embed/live_stream?channel=UC123',
      'https://www.youtube.com/watch?v=%zz',
      'javascript://youtube.com/watch?v=$id',
    ]) {
      test('"$link"', () => expect(TubekitSource.tryParse(link), isNull));
    }
  });

  test('ids may start with a dash or underscore', () {
    expect(
      TubekitSource.tryParse('https://youtu.be/-_abcdefghi')?.videoId,
      '-_abcdefghi',
    );
  });

  test('reads times', () {
    Duration? at(String t) =>
        TubekitSource.tryParse('https://youtu.be/$id?t=$t')?.startAt;
    expect(at('90'), const Duration(seconds: 90));
    expect(at('90s'), const Duration(seconds: 90));
    expect(at('1h2m3s'), const Duration(hours: 1, minutes: 2, seconds: 3));
    expect(at('2m'), const Duration(minutes: 2));
    expect(at('0'), isNull);
    expect(at('soon'), isNull);
  });

  test('knows shorts and playlists', () {
    expect(TubekitSource.url('youtube.com/shorts/$id').isShort, isTrue);
    expect(TubekitSource.url('youtube.com/watch?v=$id').isShort, isFalse);
    for (final link in [
      'https://www.youtube.com/playlist?list=PL12-_34',
      'https://www.youtube.com/embed/videoseries?list=PL12-_34',
    ]) {
      final s = TubekitSource.url(link);
      expect(s.playlistId, 'PL12-_34');
      expect(s.videoId, isNull);
    }
  });

  test('constructors check their input', () {
    expect(() => TubekitSource.video('nope'), throwsFormatException);
    expect(() => TubekitSource.url('nope'), throwsFormatException);
    expect(() => TubekitSource.playlist('a b'), throwsFormatException);
    expect(
      '${TubekitSource.video(id).watchUrl}',
      'https://www.youtube.com/watch?v=$id',
    );
  });
}
