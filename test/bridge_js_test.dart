@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/src/engine/bridge.dart';
import 'package:tubekit/tubekit.dart';

/// Runs the real bridge in Node with a stand-in for YouTube's player.
const _harness = r'''
const assert = require('assert');
const sent = [], scripts = [];
globalThis.window = globalThis;
globalThis.document = {
  createElement: () => ({remove() { this.removed = true; }}),
  head: {appendChild: (s) => scripts.push(s)},
};
(0, eval)(require('fs').readFileSync(process.argv[2], 'utf8'));
const cfg = JSON.parse(require('fs').readFileSync(process.argv[3], 'utf8'));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const of = (e) => sent.filter((m) => m.e === e);
const log = [];
let player;
function Player(el, options) {
  if ('videoId' in options && !options.videoId) throw Error('Invalid video id');
  player = this;
  this.options = options;
  this.frame = {style: {}};
  this.captions = false;
  this.time = 1.5;
}
Object.assign(Player.prototype, {
  getCurrentTime() { return this.time; },
  getDuration() { return 60; },
  getVideoLoadedFraction() { return NaN; },
  getVolume() { return 80; },
  isMuted() { return true; },
  getPlaybackRate() { return 1; },
  getVideoData() { return {video_id: 'abc', title: 'T', author: 'A', isLive: false}; },
  getIframe() { return this.frame; },
  playVideo() { log.push('play'); return this; },
  seekTo(...a) { log.push(['seek', ...a]); },
  loadModule(m) { this.captions = true; log.push('load ' + m); },
  unloadModule(m) { this.captions = false; log.push('unload ' + m); },
  setOption(...a) { log.push(a); },
  getOption() { return this.captions && ++this.asked > 2 ? [{languageCode: 'en'}] : undefined; },
  asked: 0,
  destroy() { log.push('destroy'); },
});

(async () => {
  const create = () => window.tubekitCreate({}, cfg, (s) => sent.push(JSON.parse(s)));

  // The API can't be downloaded; the next attempt tries again.
  create();
  scripts[0].onerror();
  assert.equal(of('loadFailed').length, 1);
  assert(scripts[0].removed);
  sent.length = 0;
  const b = create();
  assert.equal(scripts.length, 2);

  // A call before the player exists answers with an error instead of nothing.
  b.recv(JSON.stringify({i: 1, m: 'playVideo', a: []}));
  assert(sent[0].r === 1 && sent[0].x);

  window.YT = {Player};
  window.onYouTubeIframeAPIReady();
  assert.equal(player.options.videoId, 'M7lc1UVf-VE');
  assert.equal(player.options.playerVars.origin, 'https://com.example.app');
  const on = player.options.events;
  on.onReady();
  assert.equal(of('ready').length, 1);
  assert.equal(player.frame.style.pointerEvents, 'none');
  assert.deepEqual(of('video')[0].d, ['abc', 'T', 'A', false]);
  assert.deepEqual(of('progress')[0].d, [1.5, 60, 0, 80, true, 1]);
  assert(sent.every((m) => m.g === 7));

  // Progress is sent while playing, only when something changed.
  on.onStateChange({data: 1});
  await wait(60);
  assert.equal(of('progress').length, 1);
  player.time = 2;
  await wait(60);
  assert.equal(of('progress').length, 2);
  on.onStateChange({data: 2});
  player.time = 3;
  await wait(60);
  assert.equal(of('progress').length, 2);
  assert.deepEqual(of('state').map((m) => m.d), [1, 2]);
  assert.equal(of('video').length, 1);

  on.onPlaybackQualityChange({data: 'hd720'});
  assert.equal(of('quality')[0].d, 'hd720');
  on.onError({data: 150});
  assert.equal(of('error')[0].d, 150);
  on.onAutoplayBlocked();
  assert.equal(of('autoplayBlocked').length, 1);

  // Calls.
  const call = async (i, m, a = []) => {
    b.recv(JSON.stringify({i, m, a}));
    for (let n = 0; n < 60; n++) {
      const r = sent.find((x) => x.r === i);
      if (r) return r;
      await wait(20);
    }
    throw Error('no answer to ' + m);
  };
  // playVideo returns the player, which can't be sent.
  assert.equal((await call(10, 'playVideo')).v, null);
  assert.equal((await call(11, 'getDuration')).v, 60);
  assert((await call(12, 'doesNotExist')).x);
  await call(13, 'seekTo', [5, true]);
  assert.deepEqual(log.filter((l) => l[0] === 'seek'), [['seek', 5, true]]);
  assert.deepEqual((await call(14, 'captionTracks')).v, [{languageCode: 'en'}]);
  log.length = 0;
  await call(15, 'setCaptions', ['en']);
  assert.deepEqual(log, ['load captions', ['captions', 'track', {languageCode: 'en'}]]);
  await call(16, 'setCaptions', [null]);
  assert.equal(log[log.length - 1], 'unload captions');
  await call(17, 'setInteractive', [true]);
  assert.equal(player.frame.style.pointerEvents, 'auto');

  // A playlist has no video id. YouTube throws when given an empty one.
  sent.length = 0;
  const first = player;
  window.tubekitCreate({}, {...cfg, videoId: null, vars: {list: 'PL1'}},
    (s) => sent.push(JSON.parse(s)));
  assert.notEqual(player, first);
  assert.equal(player.options.playerVars.list, 'PL1');
  assert.equal(of('error').length, 0);

  // A player that can't be created is an error, not silence.
  window.YT = {Player: function () { throw Error('no'); }};
  create();
  assert.equal(of('error')[0].d, -1);

  // Silent after destroy.
  b.destroy();
  assert.equal(log[log.length - 1], 'destroy');
  const n = sent.length;
  on.onStateChange({data: 1});
  await wait(60);
  assert.equal(sent.length, n);
  console.log('OK');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
''';

void main() {
  final node = () {
    try {
      return Process.runSync('node', ['--version']).exitCode == 0;
    } on ProcessException {
      return false;
    }
  }();

  test(
    'the JavaScript bridge works with a player',
    () async {
      final dir = Directory.systemTemp.createTempSync('tubekit');
      addTearDown(() => dir.deleteSync(recursive: true));
      File write(String name, String text) =>
          File('${dir.path}/$name')..writeAsStringSync(text);
      final result = await Process.run('node', [
        write('harness.js', _harness).path,
        write('bridge.js', bridgeScript).path,
        write(
          'config.json',
          jsonEncode(
            bridgeConfig(
              const EngineConfig(
                host: 'https://www.youtube.com',
                videoId: 'M7lc1UVf-VE',
                playerVars: {},
                interactive: false,
                progressInterval: Duration(milliseconds: 15),
              ),
              7,
              origin: 'https://com.example.app',
            ),
          ),
        ).path,
      ]);
      expect(result.stderr, isEmpty);
      expect('${result.stdout}'.trim(), 'OK');
    },
    skip: node ? false : 'needs Node.js',
  );
}
