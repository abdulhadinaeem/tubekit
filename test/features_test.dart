import 'dart:async';
import 'dart:math';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/testing.dart';
import 'package:tubekit/tubekit.dart';

const id = 'M7lc1UVf-VE', other = 'jNQXAC9IVRw', third = 'aqz-KE-bpKQ';

class _Unsupported extends FakePlayerEngine {
  @override
  Future<void> load(EngineConfig config) => throw UnsupportedError('windows');
}

void main() {
  late FakePlayerEngine engine;
  setUp(() => engine = FakePlayerEngine());

  TubekitController make({
    TubekitOptions options = const TubekitOptions(),
    PlayerEngine? own,
  }) {
    final c = TubekitController(
      source: TubekitSource.video(id),
      options: options,
      coordinator: TubekitCoordinator(),
      engine: own ?? engine,
    );
    addTearDown(c.dispose);
    return c;
  }

  Duration s(int seconds) => Duration(seconds: seconds);

  group('options', () {
    test('speed and volume are set once the player is ready', () async {
      await make(
        options: const TubekitOptions(speed: 1.5, volume: 40),
      ).initialize();
      expect(engine.calls.map((c) => '$c'), [
        '(setPlaybackRate, [1.5])',
        '(setVolume, [40])',
      ]);
    });

    test('a command before ready wins over the options', () async {
      final c = make(options: const TubekitOptions(speed: 1.5, volume: 40));
      unawaited(c.setSpeed(2));
      unawaited(c.setVolume(10));
      await c.initialize();
      expect(engine.calls.map((c) => '$c'), [
        '(setPlaybackRate, [2.0])',
        '(setVolume, [10])',
      ]);
    });

    test('the speed is set again for the next video', () async {
      final c = make();
      await c.initialize();
      await c.setSpeed(2);
      engine.calls.clear();
      engine.emit(const EngineVideoData(videoId: id));
      expect(engine.calls, isEmpty);
      engine.emit(const EngineVideoData(videoId: other));
      await pumpEventQueue();
      expect('${engine.calls.single}', '(setPlaybackRate, [2.0])');
    });

    test('parameters of the app win', () async {
      await make(
        options: const TubekitOptions(
          showAnnotations: false,
          parameters: {'color': 'white', 'rel': 1},
        ),
      ).initialize();
      final vars = engine.loads.single.playerVars;
      expect(vars, containsPair('iv_load_policy', 3));
      expect(vars, containsPair('color', 'white'));
      expect(vars, containsPair('rel', 1));
    });
  });

  group('waitUntilReady', () {
    test('tells success, failure and dispose', () async {
      engine.autoReady = false;
      final c = make();
      await c.initialize();
      final failed = c.waitUntilReady();
      engine.emit(const EngineLoadFailed('offline'));
      expect(await failed, isFalse);
      expect(await c.waitUntilReady(), isFalse);
      engine.autoReady = true;
      await c.retry();
      expect(await c.waitUntilReady(), isTrue);

      final gone = make(own: FakePlayerEngine(autoReady: false));
      final pending = gone.waitUntilReady();
      gone.dispose();
      expect(await pending, isFalse);
    });
  });

  test('an unsupported platform is a clear error without retry', () async {
    final c = make(own: _Unsupported());
    await c.initialize();
    expect(c.value.error?.type, TubekitErrorType.unsupportedPlatform);
    expect(c.value.error?.canRetry, isFalse);
    expect(
      const TubekitLabels().errorText(c.value.error!),
      contains('on this device'),
    );
  });

  group('repeat range', () {
    test('jumps back once at the end, and continues after loading', () async {
      final c = make();
      await c.initialize();
      engine
        ..emit(const EngineStateChanged(1))
        ..emitProgress(s(5));
      await c.setRepeatRange(s(10), s(20));
      expect('${engine.calls.last}', '(seekTo, [10.0, true])');
      engine.calls.clear();
      engine.emitProgress(s(15));
      expect(engine.calls, isEmpty);
      engine
        ..emitProgress(s(20))
        ..emitProgress(s(21)); // Sent before the jump took effect.
      await pumpEventQueue();
      expect(engine.methods, ['seekTo']);
      engine
        ..emitProgress(s(10))
        ..emitProgress(s(20));
      await pumpEventQueue();
      expect(engine.methods, ['seekTo', 'seekTo']);

      c.clearRepeatRange();
      engine.calls.clear();
      engine.emitProgress(s(25));
      expect(engine.calls, isEmpty);
    });

    test('works up to the very end, and another video ends it', () async {
      final c = make();
      await c.initialize();
      await c.setRepeatRange(s(90), s(100));
      engine.calls.clear();
      engine
        ..emit(const EngineStateChanged(1))
        ..emit(const EngineStateChanged(0));
      await pumpEventQueue();
      expect(engine.methods, ['seekTo', 'playVideo']);
      await c.load(TubekitSource.video(other));
      expect(c.repeatRange, isNull);
      expect(() => c.setRepeatRange(s(5), s(5)), throwsArgumentError);
    });
  });

  test('the sleep timer pauses, can be cancelled, and ends with dispose', () {
    fakeAsync((async) {
      final c = make();
      c.initialize();
      async.flushMicrotasks();
      c.setSleepTimer(const Duration(minutes: 10));
      expect(c.sleepAt, isNotNull);
      async.elapse(const Duration(minutes: 9));
      expect(engine.methods, isEmpty);
      async.elapse(const Duration(minutes: 1));
      expect(engine.methods, ['pauseVideo']);
      expect(c.sleepAt, isNull);
      c.setSleepTimer(const Duration(minutes: 10));
      c.setSleepTimer(null);
      async.elapse(const Duration(hours: 1));
      expect(engine.methods, ['pauseVideo']);
      c.setSleepTimer(const Duration(minutes: 10));
      c.dispose();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('captions toggle and remember the language', () async {
    final c = make(options: const TubekitOptions());
    await c.initialize();
    expect(await c.toggleCaptions(), isFalse); // There are none.
    engine.answers['captionTracks'] = [
      {'languageCode': 'en', 'displayName': 'English'},
      {'languageCode': 'de', 'displayName': 'Deutsch'},
    ];
    expect(await c.toggleCaptions(), isTrue);
    expect(c.value.captionLanguage, 'en');
    await c.setCaptions('de');
    expect(await c.toggleCaptions(), isFalse);
    expect(c.value.captionLanguage, isNull);
    expect('${engine.calls.last}', '(setCaptions, [null])');
    await c.toggleCaptions();
    expect(c.value.captionLanguage, 'de');
  });

  test('quality, playlist details and speeds are read', () async {
    final c = make();
    await c.initialize();
    engine.emit(const EngineQualityChanged('hd720'));
    expect(c.value.quality, 'hd720');
    expect(await c.playlistVideoIds(), isEmpty);
    expect(await c.playlistIndex(), -1);
    engine.answers.addAll({
      'getPlaylist': [id, other],
      'getPlaylistIndex': 1,
      'getAvailablePlaybackRates': [0.5, 1, 2],
    });
    expect(await c.playlistVideoIds(), [id, other]);
    expect(await c.playlistIndex(), 1);
    expect(await c.availableSpeeds(), [0.5, 1.0, 2.0]);
  });

  test('volume steps stay in range; live jumps past the end', () async {
    final c = make();
    await c.initialize();
    await c.changeVolumeBy(20);
    expect(engine.calls.last.$2, [100]);
    await c.changeVolumeBy(-130);
    expect(engine.calls.last.$2, [0]);
    engine.emitProgress(s(50));
    engine.calls.clear();
    await c.goToLive();
    expect(engine.methods, ['seekTo', 'playVideo']);
    expect(engine.calls.first.$2.first, greaterThan(100));
  });

  test('links to share', () async {
    final c = make();
    await c.initialize();
    expect('${c.shareUrl()}', 'https://youtu.be/$id');
    engine.emitProgress(s(90));
    expect('${c.shareUrl()}', 'https://youtu.be/$id?t=90');
    expect('${c.shareUrl(atPosition: false)}', 'https://youtu.be/$id');
    final back = TubekitSource.url('${c.shareUrl()}');
    expect((back.videoId, back.startAt), (id, s(90)));
    expect(
      '${TubekitSource.playlist('PL123').shareUrl()}',
      'https://www.youtube.com/playlist?list=PL123',
    );
  });

  test('tells when fullscreen changes', () async {
    final c = make();
    await c.initialize();
    final seen = <bool>[];
    c.events.listen((e) {
      if (e is TubekitFullscreenChanged) seen.add(e.isFullscreen);
    });
    c.attach();
    await c.enterFullscreen();
    await c.exitFullscreen();
    await pumpEventQueue();
    expect(seen, [true, false]);
  });

  test('nothing throws after dispose', () async {
    final c = make();
    await c.initialize();
    c.dispose();
    await c.setRepeatRange(s(1), s(2));
    c.clearRepeatRange();
    c.setSleepTimer(s(1));
    await c.changeVolumeBy(5);
    await c.goToLive();
    await c.toggleCaptions();
    await c.playlistVideoIds();
    expect(await c.waitUntilReady(), isFalse);
  });

  group('chapters', () {
    test('are read from a description', () {
      final chapters = TubekitChapter.parse('''
Thanks for watching!
0:00 Intro
1:05 - First part
12:30 | Second: the 2nd one
[1:02:03] Last
Recorded at 5:00 with friends
''');
      expect(chapters, [
        TubekitChapter(start: Duration.zero, title: 'Intro'),
        TubekitChapter(start: s(65), title: 'First part'),
        TubekitChapter(start: s(750), title: 'Second: the 2nd one'),
        TubekitChapter(start: s(3723), title: 'Last'),
      ]);
      expect(TubekitChapter.at(chapters, s(70))?.title, 'First part');
      expect(TubekitChapter.at(chapters, s(5000))?.title, 'Last');
      expect(TubekitChapter.at(const [], s(1)), isNull);
    });

    test('need a start at zero and at least two', () {
      expect(TubekitChapter.parse('0:00 Only one'), isEmpty);
      expect(TubekitChapter.parse('1:00 A\n2:00 B'), isEmpty);
      expect(TubekitChapter.parse(''), isEmpty);
    });
  });

  group('playlist', () {
    late TubekitController c;
    TubekitPlaylist list({bool repeat = false}) {
      c = make();
      final p = TubekitPlaylist(
        controller: c,
        repeat: repeat,
        items: [
          for (final v in [id, other, third]) TubekitSource.video(v),
        ],
      );
      addTearDown(p.dispose);
      return p;
    }

    test('skips videos that cannot be played', () async {
      final p = list();
      await c.initialize();
      engine.emit(const EngineErrorCode(150));
      await pumpEventQueue();
      expect(p.index, 1);
      // A bad connection is not the fault of the video.
      engine.emit(const EngineErrorCode(5));
      await pumpEventQueue();
      expect(p.index, 1);
    });

    test('stops when every video fails', () async {
      final p = list(repeat: true);
      await c.initialize();
      for (var i = 0; i < 10; i++) {
        engine.emit(const EngineErrorCode(150));
        await pumpEventQueue();
      }
      expect(engine.methods, ['loadVideoById', 'loadVideoById']);
      expect(p.index, 2);
    });

    test('shuffle keeps the current item playing', () async {
      final p = list();
      await c.initialize();
      await p.jumpTo(1);
      engine.calls.clear();
      p.shuffle(Random(1));
      expect(p.index, 0);
      expect(p.current?.videoId, other);
      expect(p.items.map((i) => i.videoId).toSet(), {id, other, third});
      expect(engine.calls, isEmpty);
    });

    test('insert keeps the current item', () {
      final p = list();
      p.insert(0, TubekitSource.video(third));
      expect((p.index, p.current?.videoId), (1, id));
      p.insert(4, TubekitSource.video(third));
      expect((p.index, p.items.length), (1, 5));
    });
  });

  test('values compare by every field', () {
    const v = TubekitValue();
    expect(v.copyWith(captionLanguage: () => 'en'), isNot(v));
    expect(v.copyWith(quality: 'hd720'), isNot(v));
    expect(
      v
          .copyWith(captionLanguage: () => 'en')
          .copyWith(captionLanguage: () => null),
      v,
    );
    expect(
      const TubekitProgress(
        position: Duration(seconds: 3),
        duration: Duration(seconds: 10),
      ).remaining,
      s(7),
    );
    expect(kDebugMode, isTrue);
  });
}
