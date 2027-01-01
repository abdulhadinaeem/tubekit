import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/testing.dart';
import 'package:tubekit/tubekit.dart';

const id = 'M7lc1UVf-VE';
const id2 = 'aaaaaaaaaaa';

void main() {
  late FakePlayerEngine engine;
  late TubekitCoordinator coordinator;
  setUp(() {
    engine = FakePlayerEngine();
    coordinator = TubekitCoordinator();
  });

  TubekitController make({
    TubekitOptions options = const TubekitOptions(),
    TubekitResumeStore? store,
    TubekitSource? source,
    FakePlayerEngine? on,
  }) {
    final c = TubekitController(
      source: source ?? TubekitSource.video(id),
      options: options,
      resumeStore: store,
      coordinator: coordinator,
      engine: on ?? engine,
    );
    addTearDown(c.dispose);
    return c;
  }

  test('commands wait until the player is ready', () async {
    engine.autoReady = false;
    final c = make();
    final done = c.setSpeed(2);
    await c.initialize();
    expect(engine.calls, isEmpty);
    expect(c.value.status, TubekitStatus.loading);
    engine.emit(const EngineReady());
    await done;
    expect(engine.calls.single.$1, 'setPlaybackRate');
    expect(engine.calls.single.$2, [2.0]);
    expect(c.value.isReady, isTrue);
  });

  test('is safe to use after dispose', () async {
    final c = make();
    await c.initialize();
    c.dispose();
    await c.play();
    await c.pause();
    await c.seekTo(const Duration(seconds: 3));
    await c.load(TubekitSource.video(id2));
    await c.retry();
    await c.enterFullscreen();
    c.dispose();
    expect(engine.isDisposed, isTrue);
    expect(engine.calls, isEmpty);
  });

  test('disposing before ready completes waiting commands', () async {
    engine.autoReady = false;
    final c = make();
    final done = c.play();
    await c.initialize();
    c.dispose();
    await done;
  });

  test('fails with a timeout, and can retry', () {
    fakeAsync((async) {
      engine.autoReady = false;
      final c = make();
      final events = <TubekitEvent>[];
      c.events.listen(events.add);
      c.initialize();
      async.elapse(const Duration(seconds: 39));
      expect(c.value.error, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(c.value.error?.type, TubekitErrorType.timeout);
      expect(events.single, isA<TubekitFailed>());

      engine.autoReady = true;
      c.retry();
      async.flushMicrotasks();
      expect(c.value.error, isNull);
      expect(c.value.status, TubekitStatus.ready);
      expect(engine.loads, hasLength(3));
      async.elapse(const Duration(minutes: 5));
      expect(c.value.error, isNull);
    });
  });

  test('loads once more when the first load hangs', () {
    fakeAsync((async) {
      engine.autoReady = false;
      final c = make();
      final events = <TubekitEvent>[];
      c.events.listen(events.add);
      c.initialize();
      c.play();
      async.elapse(const Duration(seconds: 19));
      expect(engine.loads, hasLength(1));
      engine.autoReady = true;
      async.elapse(const Duration(seconds: 2));
      expect(engine.loads, hasLength(2));
      expect(c.value.status, TubekitStatus.ready);
      expect(events.single, isA<TubekitReady>());
      // What was asked while it hung still happens.
      expect(engine.methods, ['playVideo']);
      async.elapse(const Duration(minutes: 5));
      expect(engine.loads, hasLength(2));
      expect(c.value.error, isNull);
    });
  });

  test('does not load again after dispose or for a replaced video', () {
    fakeAsync((async) {
      engine.autoReady = false;
      final c = make();
      c.initialize();
      async.elapse(const Duration(seconds: 15));
      c.load(TubekitSource.video('jNQXAC9IVRw'));
      async.elapse(const Duration(seconds: 15));
      expect(engine.loads, hasLength(2));
      async.elapse(const Duration(seconds: 6));
      expect(engine.loads, hasLength(3));
      expect(engine.loads.last.videoId, 'jNQXAC9IVRw');
      c.dispose();
      async.elapse(const Duration(minutes: 5));
      expect(engine.loads, hasLength(3));
    });
  });

  test('uses the standard address unless privacy mode is asked for', () async {
    await make().initialize();
    expect(engine.loads.last.host, 'https://www.youtube.com');
    final own = FakePlayerEngine();
    final c = TubekitController(
      source: TubekitSource.video('jNQXAC9IVRw'),
      options: const TubekitOptions(privacyEnhanced: true),
      engine: own,
    );
    addTearDown(c.dispose);
    await c.initialize();
    expect(own.loads.single.host, 'https://www.youtube-nocookie.com');
  });

  test('commands do not wait forever after a failed load', () async {
    engine.autoReady = false;
    final c = make();
    await c.initialize();
    engine.emit(const EngineLoadFailed('offline'));
    await c.play().timeout(const Duration(seconds: 1));
    await c.seekTo(Duration.zero).timeout(const Duration(seconds: 1));
    engine.autoReady = true;
    await c.retry();
    c.setVisibility(1);
    await pumpEventQueue();
    expect(engine.methods, ['playVideo']);
  });

  test('maps error codes', () async {
    final c = make();
    await c.initialize();
    for (final (code, type) in [
      (2, TubekitErrorType.invalidRequest),
      (5, TubekitErrorType.html5),
      (100, TubekitErrorType.notFound),
      (101, TubekitErrorType.embeddingDisabled),
      (150, TubekitErrorType.embeddingDisabled),
      (153, TubekitErrorType.identityMissing),
      (999, TubekitErrorType.unknown),
    ]) {
      engine.emit(EngineErrorCode(code));
      expect(c.value.error?.type, type);
      expect(c.value.error?.code, code);
    }
    engine.emit(const EngineStateChanged(-1));
    expect(c.value.status, TubekitStatus.error);
    engine.emit(const EngineLoadFailed('offline'));
    expect(c.value.error?.type, TubekitErrorType.network);
  });

  test('loads another video after an error', () async {
    final c = make();
    await c.initialize();
    engine.emit(const EngineErrorCode(150));
    await c.load(TubekitSource.video(id2));
    expect(c.value.error, isNull);
    expect(engine.calls.last.$1, 'loadVideoById');
    expect(engine.calls.last.$2, [
      {'videoId': id2},
    ]);
  });

  test('passes options to YouTube', () async {
    final c = make(
      source: TubekitSource.video(
        id,
        startAt: const Duration(seconds: 9),
        endAt: const Duration(minutes: 1),
      ),
      options: const TubekitOptions(
        mute: true,
        captionLanguage: 'de',
        privacyEnhanced: false,
        appId: 'com.example',
      ),
    );
    await c.initialize(youtubeControls: false, interactive: false);
    final config = engine.loads.single;
    expect(config.host, 'https://www.youtube.com');
    expect(config.appId, 'com.example');
    expect(config.interactive, isFalse);
    expect(config.playerVars, containsPair('mute', 1));
    expect(config.playerVars, containsPair('controls', 0));
    expect(config.playerVars, containsPair('start', 9));
    expect(config.playerVars, containsPair('end', 60));
    expect(config.playerVars, containsPair('cc_lang_pref', 'de'));
    expect(config.playerVars, isNot(contains('autoplay')));
    expect(c.value.isMuted, isTrue);
  });

  test('autoplay waits until more than half is visible', () async {
    final c = make(options: const TubekitOptions(autoPlay: true));
    await c.initialize();
    c.setVisibility(0.5);
    expect(engine.calls, isEmpty);
    c.setVisibility(0.6);
    await pumpEventQueue();
    expect(engine.methods, ['playVideo']);
    c.setVisibility(1);
    await pumpEventQueue();
    expect(engine.methods, ['playVideo']);
  });

  test('pausing cancels a pending autoplay', () async {
    final c = make(options: const TubekitOptions(autoPlay: true));
    await c.initialize();
    await c.pause();
    c.setVisibility(1);
    await pumpEventQueue();
    expect(engine.methods, ['pauseVideo']);
  });

  test('only one player plays', () async {
    final other = FakePlayerEngine();
    final a = make(), b = make(on: other);
    await a.initialize();
    await b.initialize();
    await a.play();
    engine.emit(const EngineStateChanged(1));
    // As when the viewer taps YouTube's own button.
    other.emit(const EngineStateChanged(1));
    await pumpEventQueue();
    expect(engine.methods, ['playVideo', 'pauseVideo']);
    expect(coordinator.active, b);
    b.dispose();
    expect(coordinator.active, isNull);
  });

  test('loops a single video', () async {
    final c = make(options: const TubekitOptions(loop: true));
    await c.initialize();
    engine
      ..emit(const EngineStateChanged(1))
      ..emit(const EngineStateChanged(0));
    await pumpEventQueue();
    expect(engine.methods, ['seekTo', 'playVideo']);
    expect(engine.calls.first.$2, [0.0, true]);
    expect(c.value.status, TubekitStatus.ended);
  });

  test('does not loop without the option', () async {
    await make().initialize();
    engine
      ..emit(const EngineStateChanged(1))
      ..emit(const EngineStateChanged(0));
    await pumpEventQueue();
    expect(engine.calls, isEmpty);
  });

  test('seeking stays inside the video and shows at once', () async {
    final c = make();
    await c.initialize();
    engine.emitProgress(const Duration(seconds: 95));
    await c.seekBy(const Duration(seconds: 10));
    expect(c.progress.value.position, const Duration(seconds: 100));
    await c.seekTo(const Duration(seconds: -4));
    expect(engine.calls.last.$2, [0.0, true]);
  });

  test('progress does not notify listeners of the value', () async {
    final c = make();
    await c.initialize();
    engine.emitProgress(const Duration(seconds: 1));
    var count = 0;
    c.addListener(() => count++);
    engine
      ..emitProgress(const Duration(seconds: 2))
      ..emitProgress(const Duration(seconds: 3));
    expect(count, 0);
    expect(c.progress.value.position, const Duration(seconds: 3));
  });

  test('reports events and video details', () async {
    final c = make();
    final events = <String>[];
    c.events.listen((e) => events.add('${e.runtimeType}'));
    await c.initialize();
    engine
      ..emit(const EngineVideoData(videoId: id, title: 'T', author: 'A'))
      ..emit(const EngineStateChanged(3))
      ..emit(const EngineStateChanged(1))
      ..emit(const EngineStateChanged(2))
      ..emit(const EngineVideoData(videoId: id2))
      ..emit(const EngineAutoplayBlocked());
    await pumpEventQueue();
    expect(events, [
      'TubekitReady',
      'TubekitPlaying',
      'TubekitPaused',
      'TubekitVideoChanged',
      'TubekitAutoplayBlocked',
    ]);
    expect(c.value.isAutoplayBlocked, isTrue);
    expect(c.value.videoId, id2);
  });

  test('reads caption tracks', () async {
    engine.answers['captionTracks'] = [
      {'languageCode': 'en', 'displayName': 'English'},
      {'languageCode': 'de'},
      'junk',
    ];
    final c = make();
    await c.initialize();
    expect(await c.captionTracks(), const [
      TubekitCaptionTrack(languageCode: 'en', name: 'English'),
      TubekitCaptionTrack(languageCode: 'de', name: 'de'),
    ]);
    await c.setCaptions(null);
    expect(engine.calls.last.$2, [null]);
    expect(() => c.setCaptionSize(9), throwsRangeError);
    expect(() => c.setVolume(101), throwsRangeError);
  });

  group('resume', () {
    test('saves, and starts there next time', () async {
      final store = MemoryResumeStore();
      final c = make(store: store);
      await c.initialize();
      engine
        ..emit(const EngineStateChanged(1))
        ..emitProgress(const Duration(seconds: 42))
        ..emit(const EngineStateChanged(2));
      expect(await store.read(id), const Duration(seconds: 42));

      final again = FakePlayerEngine();
      await make(store: store, on: again).initialize();
      expect(again.loads.single.playerVars['start'], 42);
    });

    test('forgets watched videos', () async {
      final store = MemoryResumeStore();
      await store.write(id, const Duration(seconds: 42));
      await make(store: store).initialize();
      engine
        ..emitProgress(const Duration(seconds: 100))
        ..emit(const EngineStateChanged(0));
      expect(await store.read(id), isNull);
    });

    test('saves when another video loads, under the right id', () async {
      final store = MemoryResumeStore();
      final c = make(store: store);
      await c.initialize();
      engine
        ..emit(const EngineStateChanged(1))
        ..emitProgress(const Duration(seconds: 3))
        ..emitProgress(const Duration(seconds: 7));
      await c.load(TubekitSource.video(id2));
      expect(await store.read(id), const Duration(seconds: 7));
      expect(await store.read(id2), isNull);
    });

    test('an explicit start wins', () async {
      final store = MemoryResumeStore();
      await store.write(id, const Duration(seconds: 42));
      await make(
        store: store,
        source: TubekitSource.url('https://youtu.be/$id?t=5'),
      ).initialize();
      expect(engine.loads.single.playerVars['start'], 5);
    });

    test('a broken store does not break playback', () async {
      final c = make(store: _BrokenStore());
      await c.initialize();
      engine
        ..emitProgress(const Duration(seconds: 42))
        ..emit(const EngineStateChanged(2));
      await pumpEventQueue();
      expect(c.value.status, TubekitStatus.paused);
    });
  });

  group('playlist', () {
    final a = TubekitSource.video(id), b = TubekitSource.video(id2);
    final d = TubekitSource.video('ddddddddddd');

    test('advances at the end, and stops after the last', () async {
      final c = make(source: a);
      await c.initialize();
      final list = TubekitPlaylist(controller: c, items: [a, b]);
      engine.emit(const EngineStateChanged(0));
      await pumpEventQueue();
      expect(list.index, 1);
      expect(c.source, b);
      engine
        ..emit(const EngineStateChanged(1))
        ..emit(const EngineStateChanged(0));
      await pumpEventQueue();
      expect(list.index, 1);
      list.repeat = true;
      await list.next();
      expect(list.index, 0);
      await list.previous();
      expect(list.index, 1);
      list.dispose();
    });

    test('follows the current item through edits', () async {
      final c = make(source: b);
      await c.initialize();
      final list = TubekitPlaylist(controller: c, items: [a, b, d]);
      expect(list.index, 1);
      list.move(0, 2); // b d a
      expect(list.index, 0);
      list.move(0, 1); // d b a
      expect(list.index, 1);
      list.removeAt(0); // b a
      expect(list.index, 0);
      list.removeAt(0); // a, while b still plays
      expect(list.index, -1);
      expect(list.hasPrevious, isFalse);
      await list.next();
      expect(c.source, a);
      list.dispose();
    });
  });

  group('watch tracker', () {
    test('counts watched time without seeks', () async {
      final c = make();
      await c.initialize();
      final milestones = <int>[];
      TubekitWatchReport? finished;
      final t = TubekitWatchTracker(
        c,
        onMilestone: (_, m) => milestones.add(m),
        onFinished: (r) => finished = r,
      );
      engine.emit(const EngineStateChanged(1));
      await pumpEventQueue();
      for (var s = 0; s <= 10; s++) {
        engine.emitProgress(Duration(seconds: s));
      }
      engine
        ..emitProgress(const Duration(seconds: 60))
        ..emitProgress(const Duration(seconds: 61));
      engine
        ..emitProgress(const Duration(milliseconds: 60600))
        ..emitProgress(const Duration(seconds: 61));
      expect(t.report!.watched, const Duration(seconds: 11));
      expect(milestones, [25, 50]);
      engine.emit(const EngineStateChanged(0));
      await pumpEventQueue();
      expect(milestones, [25, 50, 100]);
      t.dispose();
      expect(finished?.videoId, id);
    });
  });
}

class _BrokenStore implements TubekitResumeStore {
  @override
  Future<Duration?> read(String videoId) => throw StateError('disk');
  @override
  Future<void> remove(String videoId) => throw StateError('disk');
  @override
  Future<void> write(String videoId, Duration position) =>
      throw StateError('disk');
}
