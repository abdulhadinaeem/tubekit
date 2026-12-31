import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/src/engine/bridge.dart';
import 'package:tubekit/tubekit.dart';

class _Engine extends PlayerEngine with BridgeMixin {
  final sent = <Map<String, Object?>>[];
  @override
  void sendToPlayer(String json) =>
      sent.add(jsonDecode(json) as Map<String, Object?>);
  @override
  Future<void> load(EngineConfig config) async => nextGeneration();
  @override
  void setInteractive(bool interactive) {}
  @override
  bool get hasOwnFullscreen => false;
  @override
  Future<void> setOwnFullscreen(bool fullscreen) async {}
  @override
  Widget buildView(BuildContext context) => const SizedBox();
  @override
  Future<void> dispose() => closeBridge();
}

void main() {
  const config = EngineConfig(
    host: 'https://www.youtube-nocookie.com',
    videoId: 'M7lc1UVf-VE',
    playerVars: {'cc_lang_pref': '</script><script>alert(1)'},
  );

  test('decodes every message', () {
    expect(decodeEvent('ready', null), isA<EngineReady>());
    expect((decodeEvent('state', 1)! as EngineStateChanged).state, 1);
    expect((decodeEvent('error', 150)! as EngineErrorCode).code, 150);
    // youtube_player_flutter#1008: the code is sometimes text.
    expect((decodeEvent('error', '153')! as EngineErrorCode).code, 153);
    final p =
        decodeEvent('progress', [1.5, 60, 0.5, 80, true, 2])! as EngineProgress;
    expect(p.position, const Duration(milliseconds: 1500));
    expect(p.duration, const Duration(minutes: 1));
    expect((p.volume, p.isMuted, p.speed), (80, true, 2.0));
    final v = decodeEvent('video', ['id', 'T', 'A', true])! as EngineVideoData;
    expect((v.videoId, v.title, v.author, v.isLive), ('id', 'T', 'A', true));
  });

  test('ignores anything malformed', () async {
    expect(decodeEvent('progress', [1]), isNull);
    expect(decodeEvent('nonsense', 1), isNull);
    final e = _Engine();
    await e.load(config);
    final seen = <EngineEvent>[];
    e.events.listen(seen.add);
    for (final m in ['', 'x', '[]', '1', 'null', '{}', '{"g":1,"e":"zz"}']) {
      e.receive(m);
    }
    await pumpEventQueue();
    expect(seen, isEmpty);
  });

  test('answers calls, and reports their errors', () async {
    final e = _Engine();
    await e.load(config);
    final ok = e.call('getDuration');
    final bad = expectLater(e.call('nope', [1]), throwsStateError);
    expect(e.sent.map((m) => m['m']), ['getDuration', 'nope']);
    e
      ..receive('{"g":1,"r":0,"v":12}')
      ..receive('{"g":1,"r":1,"x":"TypeError"}');
    expect(await ok, 12);
    await bad;
  });

  test('ignores a player that was replaced', () async {
    final e = _Engine();
    await e.load(config);
    final pending = e.call('getDuration');
    await e.load(config);
    expect(await pending, isNull);
    final seen = <EngineEvent>[];
    e.events.listen(seen.add);
    e
      ..receive('{"g":1,"e":"ready"}')
      ..receive('{"g":2,"e":"ready"}');
    await pumpEventQueue();
    expect(seen, hasLength(1));
  });

  test('disposing ends pending calls and silences the player', () async {
    final e = _Engine();
    await e.load(config);
    final pending = e.call('getDuration');
    await e.dispose();
    expect(await pending, isNull);
    e.receive('{"g":1,"e":"ready"}');
    expect(await e.call('playVideo'), isNull);
  });

  test('the page identifies the app and is safe to embed', () {
    final page = buildPage(config, 3, 'https://com.example.app');
    expect(page, contains('"origin":"https://com.example.app"'));
    expect(page, contains('"widget_referrer":"https://com.example.app"'));
    expect(page, contains('"gen":3'));
    expect(page, contains('strict-origin-when-cross-origin'));
    expect(page, isNot(contains('</script><script>alert')));
    expect('</script>'.allMatches(page), hasLength(1));
  });
}
