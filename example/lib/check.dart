// Plays real videos and reports what works on this device:
//
//   flutter run --release -t lib/check.dart
//
// Results are on screen, and in the log as "CHECK | ...".
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tubekit/tubekit.dart';

const long = 'M7lc1UVf-VE'; // 22 minutes, with captions.
const short = 'jNQXAC9IVRw'; // 19 seconds.

void main() => runApp(const MaterialApp(home: Check()));

class Check extends StatefulWidget {
  const Check({super.key});
  @override
  State<Check> createState() => _CheckState();
}

class _CheckState extends State<Check> {
  final _results = <String>[];
  final _store = MemoryResumeStore();
  TubekitController? _c;
  final _events = <TubekitEvent>[];

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  TubekitController _show(
    TubekitSource source, {
    TubekitOptions options = const TubekitOptions(autoPlay: true, mute: true),
  }) {
    final old = _c;
    final c = TubekitController(
      source: source,
      options: options,
      resumeStore: _store,
    );
    _events.clear();
    c.events.listen(_events.add);
    setState(() => _c = c);
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    return c;
  }

  Future<bool> _until(bool Function() test, [int seconds = 30]) async {
    for (var i = 0; i < seconds * 10; i++) {
      if (test()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return false;
  }

  Future<void> _check(String name, Future<(bool, Object)> Function() f) async {
    late (bool, Object) r;
    try {
      r = await f();
    } catch (e) {
      r = (false, 'threw $e');
    }
    final line = '${r.$1 ? 'PASS' : 'FAIL'} | $name | ${r.$2}';
    // ignore: avoid_print
    print('CHECK | $line');
    setState(() => _results.add(line));
  }

  Future<void> _run() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    var c = _show(TubekitSource.video(long));
    bool playing() => c.value.status == TubekitStatus.playing;
    int position() => c.progress.value.position.inMilliseconds;

    await _check('muted autoplay', () async {
      final sw = Stopwatch()..start();
      final ok = await _until(playing);
      return (ok && c.value.isMuted, '${sw.elapsedMilliseconds}ms ${c.value}');
    });
    await _check('title and length', () async {
      await _until(() => c.value.duration > Duration.zero, 5);
      return (
        c.value.title.isNotEmpty && c.value.duration.inMinutes == 22,
        '${c.value.title} ${c.value.duration}',
      );
    });
    await _check('seek and speed', () async {
      await c.seekTo(const Duration(seconds: 60));
      await c.setSpeed(1.5);
      final ok = await _until(
        () => playing() && position() > 61000 && c.value.speed == 1.5,
      );
      await c.setSpeed(1);
      return (ok, '${c.progress.value.position} ${c.value.speed}x');
    });
    if (!kIsWeb) {
      await _check('20 fullscreen changes without a reload', () async {
        final start = position();
        var last = start, back = 0;
        for (var i = 0; i < 20; i++) {
          await c.toggleFullscreen();
          await Future<void>.delayed(const Duration(milliseconds: 600));
          if (position() < last) back++;
          last = position();
        }
        final ready = _events.whereType<TubekitReady>().length;
        await _until(playing, 5);
        return (
          ready == 1 && back == 0 && last > start && playing(),
          'ready=$ready back=$back $start->$last ${c.value.status.name}',
        );
      });
    }
    await _check('captions', () async {
      final tracks = await c.captionTracks();
      await c.setCaptions(tracks.first.languageCode);
      await Future<void>.delayed(const Duration(seconds: 6));
      // ignore: avoid_print
      print('CHECK | LOOK | captions on');
      await Future<void>.delayed(const Duration(seconds: 4));
      await c.setCaptions(null);
      await Future<void>.delayed(const Duration(seconds: 2));
      // ignore: avoid_print
      print('CHECK | LOOK | captions off');
      await Future<void>.delayed(const Duration(seconds: 4));
      return (tracks.isNotEmpty, [for (final t in tracks) t.name]);
    });
    await _check('captions state and toggle', () async {
      final on = await c.toggleCaptions();
      final language = c.value.captionLanguage;
      final off = !await c.toggleCaptions();
      return (on && off && language != null, '$language');
    });
    await _check('speeds, quality and ready', () async {
      final speeds = await c.availableSpeeds();
      await _until(() => c.value.quality != null, 5);
      return (
        speeds.contains(2) && await c.waitUntilReady(),
        '$speeds quality=${c.value.quality}',
      );
    });
    await _check('repeat range', () async {
      await c.setRepeatRange(
        const Duration(seconds: 100),
        const Duration(seconds: 103),
      );
      var repeats = 0;
      for (var i = 0; i < 2; i++) {
        final near = await _until(() => position() > 102000);
        final back = await _until(() => position() < 101500);
        if (near && back && position() >= 99000) repeats++;
      }
      c.clearRepeatRange();
      final on = await _until(() => playing() && position() > 104000);
      return (repeats == 2 && on, '$repeats repeats, then ${position()}ms');
    });
    await _check('pause and resume position', () async {
      await c.pause();
      final paused = await _until(
        () => c.value.status == TubekitStatus.paused,
        5,
      );
      final at = position();
      c = _show(TubekitSource.video(long));
      final ok = await _until(() => playing() && position() > 0);
      return (
        paused && ok && (position() - at).abs() < 5000,
        '$at -> ${position()}',
      );
    });
    await _check('loop', () async {
      c = _show(
        TubekitSource.video(short),
        options: const TubekitOptions(autoPlay: true, mute: true, loop: true),
      );
      await _until(() => playing() && c.value.duration > Duration.zero);
      await c.seekTo(c.value.duration - const Duration(seconds: 3));
      final ended = await _until(
        () => _events.any((e) => e is TubekitEnded),
        60,
      );
      final again = await _until(() => playing() && position() < 10000);
      return (ended && again, 'ended=$ended at ${position()}ms');
    });
    await _check('missing video, then a good one', () async {
      c = _show(TubekitSource.video('aaaaaaaaaaa'));
      await _until(() => c.value.error != null);
      final error = c.value.error;
      await c.load(TubekitSource.video(short));
      final ok = await _until(playing);
      return (error != null && ok, '$error, then ${c.value.status.name}');
    });
    await _check('YouTube playlist', () async {
      c = _show(TubekitSource.playlist('UU_x5XG1OV2P6uZZ5FSM9Ttw'));
      await _until(() => playing() || c.value.error != null);
      if (c.value.error case final e?) return (false, e);
      final ids = await c.playlistVideoIds();
      final first = await c.playlistIndex();
      await c.nextVideo();
      var second = first;
      for (var i = 0; i < 100 && second == first; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        second = await c.playlistIndex();
      }
      return (
        ids.length > 1 && first == 0 && second == 1,
        '${ids.length} videos, $first -> $second',
      );
    });
    await _check('metadata', () async {
      final m = await TubekitMetadata.fetch(short);
      return (m != null, '${m?.title} ${m?.aspectRatio}');
    });
    await _check('done', () async => (true, '${_results.length} checks'));
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('tubekit check')),
    body: Column(
      children: [
        if (_c case final c?)
          Padding(
            padding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: TubekitPlayer(
                key: ValueKey(c),
                controller: c,
                controls: TubekitControls.below,
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (final r in _results)
                Text(r, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
    ),
  );
}
