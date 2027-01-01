import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Widget;
// Newer Flutter versions export this, 3.29 does not.
// ignore: unnecessary_import
import 'package:meta/meta.dart' show internal;
import 'package:url_launcher/url_launcher.dart';
import 'coordinator.dart';
import 'engine/create.dart';
import 'engine/engine.dart';
import 'error.dart';
import 'event.dart';
import 'options.dart';
import 'resume.dart';
import 'source.dart';
import 'value.dart';

typedef _Command =
    ({String method, List<Object?> args, Completer<Object?> done});

/// Controls one player.
///
/// Commands may be called at any time: before the player is ready they wait,
/// and after [dispose] they do nothing.
class TubekitController extends ChangeNotifier
    implements ValueListenable<TubekitValue> {
  /// Creates a controller. The player itself is created when a `TubekitPlayer`
  /// first shows it.
  TubekitController({
    required TubekitSource source,
    this.options = const TubekitOptions(),
    this.resumeStore,
    TubekitCoordinator? coordinator,
    PlayerEngine? engine,
  }) : _source = source,
       _coordinator = coordinator ?? TubekitCoordinator.instance,
       engine = engine ?? createEngine(),
       _speed = options.speed,
       _value = TubekitValue(
         videoId: source.videoId,
         isMuted: options.mute,
         volume: options.volume,
         speed: options.speed,
         captionLanguage: options.captionLanguage,
       ),
       _autoPlayPending = options.autoPlay {
    _subscription = this.engine.events.listen(_onEvent);
  }

  /// The settings.
  final TubekitOptions options;

  /// Where positions are kept, if they are.
  final TubekitResumeStore? resumeStore;

  /// What talks to the player.
  final PlayerEngine engine;

  final TubekitCoordinator _coordinator;
  final _progress = ValueNotifier(const TubekitProgress());
  final _events = StreamController<TubekitEvent>.broadcast();
  final _queue = <_Command>[];
  late final StreamSubscription<EngineEvent> _subscription;

  TubekitSource _source;
  TubekitValue _value;
  Timer? _loadTimer;
  int _load = 0;
  int _attached = 0;
  bool _engineReady = false;
  bool _youtubeControls = true;
  bool _interactive = true;
  bool _autoPlayPending;
  bool _disposed = false;
  double _visibility = 0;
  Duration _lastSaved = Duration.zero;
  EngineOwnFullscreen? _androidFullscreen;

  /// The speed asked for. YouTube may go back to 1 with the next video.
  double _speed;
  String? _lastCaptions;
  final _waiting = <Completer<bool>>[];
  ({Duration start, Duration end})? _repeat;
  bool _repeatJumped = false;
  Timer? _sleepTimer;
  DateTime? _sleepAt;

  @override
  TubekitValue get value => _value;

  /// The position, which updates several times a second while playing.
  ValueListenable<TubekitProgress> get progress => _progress;

  /// What happens in the player.
  Stream<TubekitEvent> get events => _events.stream;

  /// What is loaded.
  TubekitSource get source => _source;

  /// Whether [dispose] was called.
  bool get isDisposed => _disposed;

  /// On Android, the view of YouTube's own fullscreen button.
  @internal
  Widget? get androidFullscreenView => _androidFullscreen?.view;

  set _state(TubekitValue next) {
    if (_disposed || next == _value) return;
    final fullscreen = next.isFullscreen != _value.isFullscreen;
    _value = next;
    notifyListeners();
    if (fullscreen) _emit(TubekitFullscreenChanged(next.isFullscreen));
  }

  void _emit(TubekitEvent event) {
    if (!_disposed) _events.add(event);
  }

  // Loading ------------------------------------------------------------------

  /// Creates the player. `TubekitPlayer` calls this, so there is usually no
  /// need to. [youtubeControls] shows YouTube's own controls, and
  /// [interactive] lets taps reach them.
  Future<void> initialize({
    bool youtubeControls = true,
    bool interactive = true,
  }) async {
    if (_disposed || _value.status != TubekitStatus.idle) return;
    _youtubeControls = youtubeControls;
    _interactive = interactive;
    await _start();
  }

  Future<void> _start() async {
    final load = ++_load;
    _engineReady = false;
    _loadTimer?.cancel();
    _state = _value.copyWith(
      status: TubekitStatus.loading,
      isAutoplayBlocked: false,
    );
    final startAt = await _startOf(_source);
    if (_disposed || load != _load) return;
    await _loadEngine(load, _config(startAt));
  }

  /// YouTube's page sometimes hangs, mostly on the first load after an app is
  /// installed, and then only loading it again helps. So that happens once, at
  /// half the time limit.
  Future<void> _loadEngine(
    int load,
    EngineConfig config, {
    bool again = false,
  }) async {
    try {
      await engine.load(config);
    } catch (e) {
      if (load == _load) {
        _fail(
          TubekitError(
            e is UnsupportedError
                ? TubekitErrorType.unsupportedPlatform
                : TubekitErrorType.unknown,
            details: '$e',
          ),
        );
      }
      return;
    }
    if (_disposed || load != _load || _engineReady) return;
    if (_value.status != TubekitStatus.loading) return;
    _loadTimer = Timer(
      options.loadTimeout ~/ 2,
      () =>
          again
              ? _fail(const TubekitError(TubekitErrorType.timeout))
              : unawaited(_loadEngine(load, config, again: true)),
    );
    // The view exists only once the engine loaded.
    notifyListeners();
  }

  /// Completes with true once the player is ready, or with false when it fails
  /// or is disposed first. Needs a `TubekitPlayer` on screen, or [initialize].
  Future<bool> waitUntilReady() {
    if (_engineReady && !_disposed) return Future.value(true);
    if (_disposed || _value.status == TubekitStatus.error) {
      return Future.value(false);
    }
    final done = Completer<bool>();
    _waiting.add(done);
    return done.future;
  }

  void _answerWaiting(bool ready) {
    for (final c in _waiting) {
      c.complete(ready);
    }
    _waiting.clear();
  }

  Future<Duration?> _startOf(TubekitSource source) async {
    final id = source.videoId;
    if (source.startAt != null || id == null) return source.startAt;
    try {
      return await resumeStore?.read(id);
    } catch (e) {
      debugPrint('tubekit: could not read the resume position: $e');
      return null;
    }
  }

  EngineConfig _config(Duration? startAt) {
    final o = options;
    return EngineConfig(
      host:
          o.privacyEnhanced
              ? 'https://www.youtube-nocookie.com'
              : 'https://www.youtube.com',
      videoId: _source.videoId,
      appId: o.appId,
      interactive: _interactive,
      progressInterval: o.progressInterval,
      playerVars: {
        'playsinline': 1,
        'rel': 0,
        'controls': _youtubeControls ? 1 : 0,
        if (!_youtubeControls) ...{'fs': 0, 'disablekb': 1},
        if (o.mute) 'mute': 1,
        if (o.interfaceLanguage != null) 'hl': o.interfaceLanguage!,
        if (o.captionLanguage != null) ...{
          'cc_load_policy': 1,
          'cc_lang_pref': o.captionLanguage!,
        },
        if (startAt != null) 'start': startAt.inSeconds,
        if (_source.endAt != null) 'end': _source.endAt!.inSeconds,
        if (_source.playlistId != null) ...{
          'listType': 'playlist',
          'list': _source.playlistId!,
        },
        if (!o.showAnnotations) 'iv_load_policy': 3,
        ...o.parameters,
      },
    );
  }

  /// Plays another video in the same player. With [autoPlay] false it waits
  /// for [play].
  Future<void> load(TubekitSource source, {bool autoPlay = true}) async {
    if (_disposed) return;
    _savePosition();
    _source = source;
    _repeat = null;
    _progress.value = const TubekitProgress();
    _lastSaved = Duration.zero;
    _autoPlayPending = false;
    _state = TubekitValue(
      status: _value.status,
      videoId: source.videoId,
      volume: _value.volume,
      isMuted: _value.isMuted,
      speed: _value.speed,
      isFullscreen: _value.isFullscreen,
      captionLanguage: _value.captionLanguage,
      error: _value.error,
    );
    if (!_engineReady) {
      _autoPlayPending = autoPlay;
      if (_value.status != TubekitStatus.idle) await _start();
      return;
    }
    final load = ++_load;
    final startAt = await _startOf(source);
    if (_disposed || load != _load) return;
    // The player survives an error, so it can load the next video.
    if (_value.status == TubekitStatus.error) {
      _state = _value.copyWith(status: TubekitStatus.ready);
    }
    if (autoPlay) _coordinator.claim(this);
    if (source.playlistId != null) {
      await _call(autoPlay ? 'loadPlaylist' : 'cuePlaylist', [
        {'listType': 'playlist', 'list': source.playlistId},
      ]);
      return;
    }
    await _call(autoPlay ? 'loadVideoById' : 'cueVideoById', [
      {
        'videoId': source.videoId,
        if (startAt != null) 'startSeconds': startAt.inSeconds,
        if (source.endAt != null) 'endSeconds': source.endAt!.inSeconds,
      },
    ]);
  }

  /// Creates the player again, after an error.
  Future<void> retry() async {
    if (_disposed) return;
    _autoPlayPending = true;
    // The new player starts with the captions of the options.
    _state = _value.copyWith(
      captionLanguage: () => options.captionLanguage,
      error: _value.error,
    );
    await _start();
  }

  // Commands -----------------------------------------------------------------

  Future<Object?> _call(String method, [List<Object?> args = const []]) {
    if (_disposed) return Future.value();
    if (!_engineReady) {
      // Nothing will get ready after a failure until retry() or load().
      if (_value.status == TubekitStatus.error) return Future.value();
      final done = Completer<Object?>();
      _queue.add((method: method, args: args, done: done));
      return done.future;
    }
    return engine
        .call(method, args)
        .then<Object?>(
          (v) => v,
          onError: (Object e) {
            debugPrint('tubekit: $method failed: $e');
            return null;
          },
        );
  }

  void _dropQueue() {
    for (final c in _queue) {
      c.done.complete(null);
    }
    _queue.clear();
  }

  /// Plays, and pauses any other player of the same coordinator.
  Future<void> play() async {
    if (_disposed) return;
    _autoPlayPending = false;
    _coordinator.claim(this);
    await _call('playVideo');
  }

  /// Pauses.
  Future<void> pause() async {
    _autoPlayPending = false;
    await _call('pauseVideo');
  }

  /// Plays when paused, pauses when playing.
  Future<void> togglePlay() => _value.isPlaying ? pause() : play();

  /// Stops and unloads the video.
  Future<void> stop() async {
    _autoPlayPending = false;
    await _call('stopVideo');
  }

  /// Jumps to [position]. While dragging a slider pass [allowSeekAhead] false,
  /// so YouTube does not load every point on the way.
  Future<void> seekTo(Duration position, {bool allowSeekAhead = true}) async {
    if (_disposed) return;
    final end = _progress.value.duration;
    var target = position < Duration.zero ? Duration.zero : position;
    if (end > Duration.zero && target > end) target = end;
    // Shows the new position at once instead of jumping back until the
    // player confirms it.
    _progress.value = TubekitProgress(
      position: target,
      duration: end,
      buffered: _progress.value.buffered,
    );
    await _call('seekTo', [target.inMilliseconds / 1000, allowSeekAhead]);
  }

  /// Jumps forward, or back with a negative [offset].
  Future<void> seekBy(Duration offset) =>
      seekTo(_progress.value.position + offset);

  /// Sets the volume, from 0 to 100. iOS ignores it: only the hardware buttons
  /// change the volume there.
  Future<void> setVolume(int volume) async {
    RangeError.checkValueInInterval(volume, 0, 100, 'volume');
    await _call('setVolume', [volume]);
  }

  /// Mutes.
  Future<void> mute() async {
    _state = _value.copyWith(isMuted: true, error: _value.error);
    await _call('mute');
  }

  /// Turns the sound on.
  Future<void> unmute() async {
    _state = _value.copyWith(isMuted: false, error: _value.error);
    await _call('unMute');
  }

  /// Sets the speed. YouTube supports 0.25 to 2.
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _call('setPlaybackRate', [speed]);
  }

  /// The speeds YouTube offers for this video.
  Future<List<double>> availableSpeeds() async {
    final speeds = await _call('getAvailablePlaybackRates');
    return [
      if (speeds is List)
        for (final s in speeds)
          if (s is num) s.toDouble(),
    ];
  }

  /// Sets the volume relative to now, for example for volume keys.
  Future<void> changeVolumeBy(int difference) async {
    final volume = (_value.volume + difference).clamp(0, 100);
    _state = _value.copyWith(volume: volume, error: _value.error);
    await setVolume(volume);
  }

  /// Jumps to the newest moment of a live stream, and plays.
  Future<void> goToLive() async {
    await _call('seekTo', [_progress.value.duration.inSeconds + 3600, true]);
    await play();
  }

  /// The part that repeats, or null.
  ({Duration start, Duration end})? get repeatRange => _repeat;

  /// Repeats one part of the video, for practising music or a language.
  /// Loading another video ends it.
  Future<void> setRepeatRange(Duration start, Duration end) async {
    if (start.isNegative || end <= start) {
      throw ArgumentError(
        'The range must have a length and start at 0 or later',
      );
    }
    if (_disposed) return;
    _repeat = (start: start, end: end);
    _repeatJumped = false;
    notifyListeners();
    final p = _progress.value.position;
    if (p < start || p >= end) await seekTo(start);
  }

  /// Stops repeating.
  void clearRepeatRange() {
    if (_disposed || _repeat == null) return;
    _repeat = null;
    notifyListeners();
  }

  /// When the sleep timer pauses the video, or null.
  DateTime? get sleepAt => _sleepAt;

  /// Pauses after a while. Null cancels it.
  void setSleepTimer(Duration? after) {
    if (_disposed) return;
    _sleepTimer?.cancel();
    _sleepAt = after == null ? null : DateTime.now().add(after);
    _sleepTimer =
        after == null
            ? null
            : Timer(after, () {
              _sleepAt = null;
              notifyListeners();
              unawaited(pause());
            });
    notifyListeners();
  }

  /// A link to share, by default to the current position.
  Uri shareUrl({bool atPosition = true}) {
    final id = _value.videoId;
    final source = id == null ? _source : TubekitSource.video(id);
    return source.shareUrl(at: atPosition ? _progress.value.position : null);
  }

  /// The caption tracks of the video. Empty before playback starts.
  Future<List<TubekitCaptionTrack>> captionTracks() async {
    final tracks = await _call('captionTracks');
    return [
      if (tracks is List)
        for (final t in tracks)
          if (t is Map && t['languageCode'] is String)
            TubekitCaptionTrack(
              languageCode: t['languageCode'] as String,
              name: '${t['displayName'] ?? t['languageCode']}',
            ),
    ];
  }

  /// Shows captions in a language, or hides them with null.
  Future<void> setCaptions(String? languageCode) async {
    if (languageCode != null) _lastCaptions = languageCode;
    _state = _value.copyWith(
      captionLanguage: () => languageCode,
      error: _value.error,
    );
    await _call('setCaptions', [languageCode]);
  }

  /// Hides the captions, or shows them in the language used last, in
  /// [TubekitOptions.captionLanguage] or in the first there is. Returns whether
  /// they are shown now.
  Future<bool> toggleCaptions() async {
    if (_value.captionLanguage != null) {
      await setCaptions(null);
      return false;
    }
    final tracks = await captionTracks();
    if (tracks.isEmpty) return false;
    final codes = [for (final t in tracks) t.languageCode];
    final wanted = _lastCaptions ?? options.captionLanguage;
    await setCaptions(codes.contains(wanted) ? wanted : codes.first);
    return true;
  }

  /// Sets the caption size, from -1 (small) to 3 (largest). 0 is normal.
  Future<void> setCaptionSize(int size) async {
    RangeError.checkValueInInterval(size, -1, 3, 'size');
    await _call('setCaptionSize', [size]);
  }

  /// Next video of a YouTube playlist.
  Future<void> nextVideo() async => _call('nextVideo');

  /// Previous video of a YouTube playlist.
  Future<void> previousVideo() async => _call('previousVideo');

  /// Plays the video at [index] of a YouTube playlist.
  Future<void> playVideoAt(int index) async => _call('playVideoAt', [index]);

  /// The video ids of a YouTube playlist. Empty for a single video.
  Future<List<String>> playlistVideoIds() async {
    final ids = await _call('getPlaylist');
    return [
      if (ids is List)
        for (final id in ids)
          if (id is String) id,
    ];
  }

  /// The place of the current video in a YouTube playlist, or -1.
  Future<int> playlistIndex() async {
    final index = await _call('getPlaylistIndex');
    return index is num ? index.toInt() : -1;
  }

  /// Shuffles a YouTube playlist.
  Future<void> setShuffle(bool shuffle) async => _call('setShuffle', [shuffle]);

  /// The camera of a 360° video, with `yaw`, `pitch`, `roll` and `fov`. Empty
  /// for other videos.
  Future<Map<String, double>> sphericalView() async {
    final v = await _call('getSphericalProperties');
    return {
      if (v is Map)
        for (final e in v.entries)
          if (e.value is num) '${e.key}': (e.value as num).toDouble(),
    };
  }

  /// Turns the camera of a 360° video. Values left out stay as they are.
  Future<void> setSphericalView({
    double? yaw,
    double? pitch,
    double? roll,
    double? fov,
  }) async {
    await _call('setSphericalProperties', [
      {
        if (yaw != null) 'yaw': yaw,
        if (pitch != null) 'pitch': pitch,
        if (roll != null) 'roll': roll,
        if (fov != null) 'fov': fov,
      },
    ]);
  }

  /// Calls any other function of the IFrame API.
  Future<Object?> callIframeApi(
    String method, [
    List<Object?> args = const [],
  ]) => _call(method, args);

  /// Opens the video in the YouTube app or the browser.
  Future<bool> openInYoutube() => launchUrl(
    _value.videoId == null
        ? _source.watchUrl
        : TubekitSource.video(_value.videoId!).watchUrl,
    mode: LaunchMode.externalApplication,
  );

  // Fullscreen ---------------------------------------------------------------

  /// Enters fullscreen. Needs a `TubekitPlayer` on screen. Browsers allow it
  /// only right after a tap or key press.
  Future<void> enterFullscreen() async {
    if (_disposed || _value.isFullscreen || _attached == 0) return;
    if (engine.hasOwnFullscreen) {
      try {
        await engine.setOwnFullscreen(true);
      } catch (e) {
        debugPrint('tubekit: fullscreen was refused: $e');
      }
      return;
    }
    _state = _value.copyWith(isFullscreen: true, error: _value.error);
  }

  /// Leaves fullscreen.
  Future<void> exitFullscreen() async {
    if (_disposed || !_value.isFullscreen) return;
    if (engine.hasOwnFullscreen) {
      await engine.setOwnFullscreen(false);
      return;
    }
    final android = _androidFullscreen;
    _androidFullscreen = null;
    _state = _value.copyWith(isFullscreen: false, error: _value.error);
    android?.exit?.call();
  }

  /// Enters or leaves fullscreen.
  Future<void> toggleFullscreen() =>
      _value.isFullscreen ? exitFullscreen() : enterFullscreen();

  // Used by the widgets ------------------------------------------------------

  /// Called by the player widget.
  @internal
  void attach() => _attached++;

  /// Called by the player widget.
  @internal
  void detach() => _attached--;

  /// Called by the player widget with the visible part, from 0 to 1.
  @internal
  void setVisibility(double fraction) {
    _visibility = fraction;
    _maybeAutoPlay();
  }

  /// Called by the player widget while a dialog covers it.
  @internal
  void setCovered(bool covered) {
    if (_engineReady && _interactive) engine.setInteractive(!covered);
  }

  void _maybeAutoPlay() {
    if (_autoPlayPending && _engineReady && _visibility > 0.5) {
      unawaited(play());
    }
  }

  // Engine events ------------------------------------------------------------

  void _onEvent(EngineEvent event) {
    if (_disposed) return;
    switch (event) {
      case EngineReady():
        _onReady();
      case EngineStateChanged(:final state):
        _onState(state);
      case EngineProgress():
        _onProgress(event);
      case EngineVideoData():
        final changed = event.videoId != _value.videoId;
        _state = _value.copyWith(
          videoId: event.videoId,
          title: event.title,
          author: event.author,
          isLive: event.isLive,
          error: _value.error,
        );
        if (changed) _emit(TubekitVideoChanged(event.videoId));
        if (changed && _speed != 1) {
          unawaited(_call('setPlaybackRate', [_speed]));
        }
      case EngineQualityChanged(:final quality):
        _state = _value.copyWith(quality: quality, error: _value.error);
      case EngineErrorCode(:final code):
        _fail(TubekitError.fromCode(code));
      case EngineLoadFailed(:final details):
        _fail(TubekitError(TubekitErrorType.network, details: details));
      case EngineAutoplayBlocked():
        _state = _value.copyWith(isAutoplayBlocked: true, error: _value.error);
        _emit(const TubekitAutoplayBlocked());
      case EngineLinkTapped(:final url):
        if (!(options.onLinkTap?.call(url) ?? false)) {
          unawaited(launchUrl(url, mode: LaunchMode.externalApplication));
        }
      case EngineOwnFullscreen(:final isFullscreen):
        _androidFullscreen = isFullscreen ? event : null;
        _state = _value.copyWith(
          isFullscreen: isFullscreen,
          error: _value.error,
        );
    }
  }

  void _onReady() {
    // A late answer after a timeout is still good news.
    _loadTimer?.cancel();
    _engineReady = true;
    _state = _value.copyWith(status: TubekitStatus.ready);
    if (options.loop && _source.playlistId != null) {
      unawaited(_call('setLoop', [true]));
    }
    bool asked(String method) => _queue.any((c) => c.method == method);
    if (_speed != 1 && !asked('setPlaybackRate')) {
      unawaited(_call('setPlaybackRate', [_speed]));
    }
    if (_value.volume != 100 && !asked('setVolume')) {
      unawaited(_call('setVolume', [_value.volume]));
    }
    final waiting = [..._queue];
    _queue.clear();
    for (final c in waiting) {
      unawaited(_call(c.method, c.args).then(c.done.complete));
    }
    _answerWaiting(true);
    _emit(const TubekitReady());
    _maybeAutoPlay();
  }

  void _onState(int state) {
    // YouTube reports "not started" after an error; keep showing the error.
    if (_value.status == TubekitStatus.error && state != 1) return;
    final status = switch (state) {
      0 => TubekitStatus.ended,
      1 => TubekitStatus.playing,
      2 => TubekitStatus.paused,
      3 => TubekitStatus.buffering,
      _ => TubekitStatus.ready,
    };
    final previous = _value.status;
    _state = _value.copyWith(
      status: status,
      isAutoplayBlocked: status == TubekitStatus.playing ? false : null,
    );
    if (status == previous) return;
    switch (status) {
      case TubekitStatus.playing:
        // Also covers a tap on YouTube's own play button.
        _autoPlayPending = false;
        _coordinator.claim(this);
        _emit(const TubekitPlaying());
      case TubekitStatus.paused:
        _savePosition();
        _emit(const TubekitPaused());
      case TubekitStatus.ended:
        _lastSaved = Duration.zero;
        final id = _value.videoId;
        if (id != null) _store((s) => s.remove(id));
        _emit(const TubekitEnded());
        // Looping here keeps working after load(), unlike the loop parameter.
        final repeat = _repeat;
        if (repeat != null || (options.loop && _source.playlistId == null)) {
          unawaited(seekTo(repeat?.start ?? _source.startAt ?? Duration.zero));
          unawaited(play());
        }
      default:
    }
  }

  void _onProgress(EngineProgress p) {
    _progress.value = TubekitProgress(
      position: p.position,
      duration: p.duration,
      buffered: p.buffered,
    );
    _state = _value.copyWith(
      duration: p.duration,
      volume: p.volume,
      isMuted: p.isMuted,
      speed: p.speed,
      error: _value.error,
    );
    final repeat = _repeat;
    if (repeat != null) {
      // Positions from before the jump may still arrive after it.
      if (p.position < repeat.end) _repeatJumped = false;
      if (p.position >= repeat.end && _value.isPlaying && !_repeatJumped) {
        _repeatJumped = true;
        unawaited(seekTo(repeat.start));
        return;
      }
    }
    if (_value.isPlaying &&
        (p.position - _lastSaved).abs() >= const Duration(seconds: 5)) {
      _savePosition();
    }
  }

  void _fail(TubekitError error) {
    if (_disposed) return;
    _loadTimer?.cancel();
    if (!_engineReady) {
      _dropQueue();
      _answerWaiting(false);
    }
    _state = _value.copyWith(status: TubekitStatus.error, error: error);
    _emit(TubekitFailed(error));
  }

  // Resume -------------------------------------------------------------------

  void _savePosition() {
    final id = _value.videoId;
    final p = _progress.value;
    if (id == null ||
        _value.isLive ||
        _value.status == TubekitStatus.ended ||
        p.duration == Duration.zero) {
      return;
    }
    _lastSaved = p.position;
    if (p.fraction > 0.95) {
      _store((s) => s.remove(id));
    } else if (p.position >= const Duration(seconds: 5)) {
      _store((s) => s.write(id, p.position));
    }
  }

  void _store(Future<void> Function(TubekitResumeStore store) action) {
    final store = resumeStore;
    if (store == null) return;
    unawaited(
      Future.sync(() => action(store)).catchError((Object e) {
        debugPrint('tubekit: could not save the resume position: $e');
      }),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _savePosition();
    _disposed = true;
    _loadTimer?.cancel();
    _sleepTimer?.cancel();
    _dropQueue();
    _answerWaiting(false);
    _coordinator.release(this);
    unawaited(_subscription.cancel());
    unawaited(_events.close());
    unawaited(engine.dispose());
    _progress.dispose();
    super.dispose();
  }
}
