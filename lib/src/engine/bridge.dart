import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'engine.dart';

/// Defines `window.tubekitCreate(element, config, send)`, which returns an
/// object with `recv(json)` and `destroy()`. Used inside the native WebView
/// and directly in the page on web, so both speak the same messages.
const bridgeScript = r'''
(() => {
  'use strict';
  if (window.tubekitCreate) return;
  const waiting = [];
  let loading = false;
  const withApi = (ok, fail) => {
    if (window.YT && window.YT.Player) return ok();
    waiting.push({ok, fail});
    if (loading) return;
    loading = true;
    const previous = window.onYouTubeIframeAPIReady;
    window.onYouTubeIframeAPIReady = () => {
      if (typeof previous === 'function') previous();
      loading = false;
      waiting.splice(0).forEach((w) => w.ok());
    };
    const s = document.createElement('script');
    s.src = 'https://www.youtube.com/iframe_api';
    s.onerror = () => {
      s.remove();
      loading = false;
      window.onYouTubeIframeAPIReady = previous;
      waiting.splice(0).forEach((w) => w.fail());
    };
    document.head.appendChild(s);
  };

  window.tubekitCreate = (el, cfg, send) => {
    let p = null, timer = 0, last = '', lastVideo = '', dead = false;
    const post = (m) => { if (!dead) { m.g = cfg.gen; send(JSON.stringify(m)); } };
    const get = (name, fallback) => {
      try {
        const v = typeof p[name] === 'function' ? p[name]() : fallback;
        return v === undefined || v === null || v !== v ? fallback : v;
      } catch (_) { return fallback; }
    };
    const tick = () => {
      if (dead || !p) return;
      const d = [get('getCurrentTime', 0), get('getDuration', 0),
        get('getVideoLoadedFraction', 0), get('getVolume', 100),
        !!get('isMuted', false), get('getPlaybackRate', 1)];
      const key = d.join();
      if (key !== last) { last = key; post({e: 'progress', d}); }
    };
    const run = (on) => {
      if (on && !timer) timer = setInterval(tick, cfg.tick);
      if (!on && timer) { clearInterval(timer); timer = 0; }
      tick();
    };
    const video = () => {
      const v = get('getVideoData', null);
      if (!v || !v.video_id) return;
      const d = [v.video_id, v.title || '', v.author || '', !!v.isLive];
      const key = d.join('\n');
      if (key !== lastVideo) { lastVideo = key; post({e: 'video', d}); }
    };
    const interactive = (on) => {
      const f = p && p.getIframe && p.getIframe();
      if (f) f.style.pointerEvents = on ? 'auto' : 'none';
    };
    const extra = {
      setInteractive: interactive,
      captionTracks: () => {
        p.loadModule('captions');
        return new Promise((done) => {
          let n = 0;
          const look = () => {
            const t = p.getOption('captions', 'tracklist');
            if ((t && t.length) || ++n > 10) return done(t || []);
            setTimeout(look, 200);
          };
          look();
        });
      },
      setCaptions: (code) => {
        if (code) {
          p.loadModule('captions');
          p.setOption('captions', 'track', {languageCode: code});
        } else {
          p.setOption('captions', 'track', {});
          p.unloadModule('captions');
        }
      },
      setCaptionSize: (n) => p.setOption('captions', 'fontSize', n),
    };

    withApi(() => {
      if (dead) return;
      const options = {
        width: '100%', height: '100%', host: cfg.host, playerVars: cfg.vars,
        events: {
          onReady: () => {
            interactive(cfg.interactive);
            post({e: 'ready'}); video(); tick();
          },
          onStateChange: (x) => {
            video(); post({e: 'state', d: x.data});
            run(x.data === 1 || x.data === 3);
          },
          onPlaybackRateChange: tick,
          onPlaybackQualityChange: (x) => post({e: 'quality', d: x.data}),
          onError: (x) => post({e: 'error', d: x.data}),
          onAutoplayBlocked: () => post({e: 'autoplayBlocked'}),
        },
      };
      // YouTube refuses an empty id, which a playlist has.
      if (cfg.videoId) options.videoId = cfg.videoId;
      try {
        p = new YT.Player(el, options);
      } catch (_) { post({e: 'error', d: -1}); }
    }, () => post({e: 'loadFailed', d: 'The IFrame API did not load'}));

    return {
      recv(json) {
        const {i, m, a} = JSON.parse(json);
        const reply = (v) => post({r: i, v: v === undefined ? null : v});
        const fail = (x) => post({r: i, x: String(x)});
        try {
          const f = extra[m] || p[m];
          // Some functions return the player itself, which is not JSON.
          Promise.resolve(f.apply(p, a)).then((v) => reply(v === p ? null : v))
            .catch(fail);
          if (!timer) [50, 300, 1000].forEach((t) => setTimeout(tick, t));
        } catch (x) { fail(x); }
      },
      destroy() {
        dead = true;
        if (timer) clearInterval(timer);
        try { if (p) p.destroy(); } catch (_) {}
      },
    };
  };
})();
''';

/// JSON that is safe inside a `<script>` element.
String scriptJson(Object? value) => jsonEncode(value)
    .replaceAll('<', r'\u003c')
    .replaceAll('\u2028', r'\u2028')
    .replaceAll('\u2029', r'\u2029');

/// The third argument of `tubekitCreate`'s configuration.
Map<String, Object?> bridgeConfig(
  EngineConfig config,
  int generation, {
  required String origin,
}) => {
  'gen': generation,
  'host': config.host,
  'videoId': config.videoId,
  'tick': config.progressInterval.inMilliseconds,
  'interactive': config.interactive,
  'vars': {
    ...config.playerVars,
    'enablejsapi': 1,
    'origin': origin,
    'widget_referrer': origin,
  },
};

/// The page shown in the native WebView.
String buildPage(EngineConfig config, int generation, String origin) => '''
<!doctype html>
<html><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<meta name="referrer" content="strict-origin-when-cross-origin">
<link rel="preconnect" href="https://www.youtube.com">
<link rel="preconnect" href="https://i.ytimg.com">
<style>
html,body,#player{margin:0;padding:0;border:0;width:100%;height:100%;overflow:hidden;background:#000}
</style>
</head><body><div id="player"></div>
<script>$bridgeScript
window.tubekit = window.tubekitCreate(
  document.getElementById('player'),
  ${scriptJson(bridgeConfig(config, generation, origin: origin))},
  (s) => Tubekit.postMessage(s));
</script></body></html>
''';

/// The Dart side of the bridge, shared by the native and web engines.
mixin BridgeMixin on PlayerEngine {
  final _events = StreamController<EngineEvent>.broadcast();
  final _calls = <int, Completer<Object?>>{};
  int _nextCall = 0;

  /// Goes up with each load, so messages of a replaced player are ignored.
  int generation = 0;

  /// Whether [closeBridge] was called.
  bool get isClosed => _events.isClosed;

  @override
  Stream<EngineEvent> get events => _events.stream;

  /// Sends a JSON message to the player.
  void sendToPlayer(String json);

  /// Reports an event.
  void emit(EngineEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Starts a new generation and drops the calls of the previous one.
  int nextGeneration() {
    _dropCalls();
    return ++generation;
  }

  @override
  Future<Object?> call(String method, [List<Object?> args = const []]) {
    if (_events.isClosed) return Future.value();
    final id = _nextCall++;
    final completer = _calls[id] = Completer<Object?>();
    sendToPlayer(jsonEncode({'i': id, 'm': method, 'a': args}));
    return completer.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _calls.remove(id);
        throw TimeoutException('$method did not answer');
      },
    );
  }

  /// Handles a message of the player. Anything malformed is ignored.
  void receive(String json) {
    final Object? m;
    try {
      m = jsonDecode(json);
    } on FormatException {
      return;
    }
    if (m is! Map || m['g'] != generation) return;
    final id = m['r'];
    if (id is int) {
      final completer = _calls.remove(id);
      if (m['x'] != null) {
        completer?.completeError(StateError('${m['x']}'));
      } else {
        completer?.complete(m['v']);
      }
      return;
    }
    final event = decodeEvent(m['e'], m['d']);
    if (event != null) emit(event);
  }

  void _dropCalls() {
    for (final c in _calls.values) {
      c.complete(null);
    }
    _calls.clear();
  }

  /// Ends the bridge.
  Future<void> closeBridge() {
    _dropCalls();
    return _events.close();
  }
}

/// Turns a message of the player into an event, or null if it is not one.
@visibleForTesting
EngineEvent? decodeEvent(Object? name, Object? data) {
  Duration time(Object? s) =>
      Duration(milliseconds: s is num && s.isFinite ? (s * 1000).round() : 0);
  return switch ((name, data)) {
    ('ready', _) => const EngineReady(),
    ('state', final num s) => EngineStateChanged(s.toInt()),
    ('error', final num c) => EngineErrorCode(c.toInt()),
    ('error', final Object? c) => EngineErrorCode(int.tryParse('$c') ?? -1),
    ('quality', final String q) => EngineQualityChanged(q),
    ('autoplayBlocked', _) => const EngineAutoplayBlocked(),
    ('loadFailed', final Object? d) => EngineLoadFailed('$d'),
    (
      'progress',
      [
        final Object? t,
        final Object? d,
        final num b,
        final num v,
        final bool m,
        final num r,
      ],
    ) =>
      EngineProgress(
        position: time(t),
        duration: time(d),
        buffered: b.toDouble().clamp(0, 1),
        volume: v.round().clamp(0, 100),
        isMuted: m,
        speed: r.toDouble(),
      ),
    (
      'video',
      [final String id, final Object? t, final Object? a, final Object? live],
    ) =>
      EngineVideoData(
        videoId: id,
        title: '$t',
        author: '$a',
        isLive: live == true,
      ),
    _ => null,
  };
}
