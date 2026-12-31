import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tubekit/tubekit.dart';

void main() {
  test('reads details', () async {
    final client = MockClient((r) async {
      expect(r.url.host, 'www.youtube.com');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'title': 'Größe',
            'author_name': 'A',
            'width': 113,
            'height': 200,
          }),
        ),
        200,
      );
    });
    final m = await TubekitMetadata.fetch('M7lc1UVf-VE', client: client);
    expect(m!.title, 'Größe');
    expect(m.aspectRatio, lessThan(1));
    expect(
      '${m.thumbnailUrl}',
      'https://i.ytimg.com/vi/M7lc1UVf-VE/hqdefault.jpg',
    );
  });

  test('gives null for a missing video', () async {
    final client = MockClient((_) async => http.Response('Not Found', 404));
    expect(await TubekitMetadata.fetch('aaaaaaaaaaa', client: client), isNull);
  });
}
