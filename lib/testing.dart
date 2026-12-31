/// A fake player, to test apps that use tubekit without a WebView.
library;

import 'dart:async';
import 'package:flutter/widgets.dart';
import 'src/engine/engine.dart';

/// Records what the controller asks and lets a test play YouTube's part.
class FakePlayerEngine extends PlayerEngine {
  /// Creates an engine. With [autoReady] it reports ready after each load.
  FakePlayerEngine({this.autoReady = true, this.hasOwnFullscreen = false});

  /// Whether each load succeeds by itself.
  bool autoReady;

  @override
  final bool hasOwnFullscreen;

  final _events = StreamController<EngineEvent>.broadcast(sync: true);

  /// The configuration of every load.
  final loads = <EngineConfig>[];

  /// Every call, as `method` and arguments.
  final calls = <(String, List<Object?>)>[];

  /// Answers for calls, by method.
  final answers = <String, Object?>{};

  /// The last value of [setInteractive].
  bool? interactive;

  /// Whether the controller disposed this engine.
  bool isDisposed = false;

  /// The names of all calls, in order.
  List<String> get methods => [for (final c in calls) c.$1];

  /// Reports an event, as the player would.
  void emit(EngineEvent event) => _events.add(event);

  /// Reports a position, while playing.
  void emitProgress(
    Duration position, {
    Duration duration = const Duration(seconds: 100),
    double speed = 1,
  }) => emit(
    EngineProgress(
      position: position,
      duration: duration,
      buffered: 1,
      volume: 100,
      isMuted: false,
      speed: speed,
    ),
  );

  @override
  Stream<EngineEvent> get events => _events.stream;

  @override
  Future<void> load(EngineConfig config) async {
    loads.add(config);
    if (autoReady) emit(const EngineReady());
  }

  @override
  Future<Object?> call(String method, [List<Object?> args = const []]) async {
    calls.add((method, args));
    return answers[method];
  }

  @override
  void setInteractive(bool interactive) => this.interactive = interactive;

  @override
  Future<void> setOwnFullscreen(bool fullscreen) async =>
      emit(EngineOwnFullscreen(fullscreen));

  @override
  Widget buildView(BuildContext context) => const SizedBox.expand();

  @override
  Future<void> dispose() async {
    isDisposed = true;
    await _events.close();
  }
}
