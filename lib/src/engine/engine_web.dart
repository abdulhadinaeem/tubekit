import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;
import 'bridge.dart';
import 'engine.dart';

/// Creates the engine of this platform.
PlayerEngine createEngine() => WebEngine();

@JS('tubekitCreate')
external _Player _tubekitCreate(web.Element el, JSAny? config, JSFunction send);

@JS('JSON.parse')
external JSAny? _parse(String json);

extension type _Player(JSObject _) implements JSObject {
  external void recv(String json);
  external void destroy();
}

/// Plays in an iframe of the page.
class WebEngine extends PlayerEngine with BridgeMixin {
  /// Creates the engine.
  WebEngine() {
    _box.style
      ..width = '100%'
      ..height = '100%'
      ..backgroundColor = '#000';
    ui_web.platformViewRegistry.registerViewFactory(_type, (int _) => _box);
    web.document.addEventListener('fullscreenchange', _onFullscreen);
  }

  static int _count = 0;

  final _type = 'tubekit-${_count++}';
  final _box = web.HTMLDivElement();
  late final _onFullscreen =
      ((web.Event _) {
        final now = web.document.fullscreenElement == _box;
        if (now != _wasFullscreen) {
          _wasFullscreen = now;
          emit(EngineOwnFullscreen(now));
        }
      }).toJS;
  bool _wasFullscreen = false;
  _Player? _player;

  @override
  Future<void> load(EngineConfig config) async {
    final gen = nextGeneration();
    _player?.destroy();
    _player = null;
    // An iframe only loads once it is in the document.
    while (!_box.isConnected) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      if (isClosed || gen != generation) return;
    }
    if (web.document.getElementById('tubekit-bridge') == null) {
      web.document.head!.appendChild(
        web.HTMLScriptElement()
          ..id = 'tubekit-bridge'
          ..text = bridgeScript,
      );
    }
    _box.textContent = '';
    final el = web.HTMLDivElement();
    _box.appendChild(el);
    final json = jsonEncode(
      bridgeConfig(config, gen, origin: web.window.location.origin),
    );
    _player = _tubekitCreate(
      el,
      _parse(json),
      ((JSString s) => receive(s.toDart)).toJS,
    );
  }

  @override
  void sendToPlayer(String json) => _player?.recv(json);

  @override
  void setInteractive(bool interactive) =>
      unawaited(call('setInteractive', [interactive]).catchError((_) => null));

  @override
  bool get hasOwnFullscreen => true;

  @override
  Future<void> setOwnFullscreen(bool fullscreen) async {
    if (fullscreen) {
      await _box.requestFullscreen().toDart;
    } else if (web.document.fullscreenElement != null) {
      await web.document.exitFullscreen().toDart;
    }
  }

  @override
  Widget buildView(BuildContext context) => HtmlElementView(viewType: _type);

  @override
  Future<void> dispose() async {
    web.document.removeEventListener('fullscreenchange', _onFullscreen);
    _player?.destroy();
    _player = null;
    await closeBridge();
  }
}
