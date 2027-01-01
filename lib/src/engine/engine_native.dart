import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'bridge.dart';
import 'engine.dart';

/// Creates the engine of this platform.
PlayerEngine createEngine() => WebViewEngine();

/// Plays in the system WebView.
class WebViewEngine extends PlayerEngine with BridgeMixin {
  WebViewController? _controller;
  String _host = '';

  WebViewController _create() {
    final isApple =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    final c = WebViewController.fromPlatformCreationParams(
      isApple
          ? WebKitWebViewControllerCreationParams(
            allowsInlineMediaPlayback: true,
            mediaTypesRequiringUserAction: const {},
          )
          : const PlatformWebViewControllerCreationParams(),
    );
    unawaited(c.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(
      c.addJavaScriptChannel(
        'Tubekit',
        onMessageReceived: (m) => receive(m.message),
      ),
    );
    unawaited(
      c.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigation,
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) {
              emit(EngineLoadFailed('${e.errorCode} ${e.description}'));
            }
          },
        ),
      ),
    );
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setMediaPlaybackRequiresUserGesture(false));
      unawaited(
        platform.setCustomWidgetCallbacks(
          onShowCustomWidget:
              (view, exit) =>
                  emit(EngineOwnFullscreen(true, view: view, exit: exit)),
          onHideCustomWidget: () => emit(const EngineOwnFullscreen(false)),
        ),
      );
    }
    return c;
  }

  /// The player page never navigates: links open outside.
  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (!request.isMainFrame ||
        uri == null ||
        uri.scheme == 'about' ||
        uri.scheme == 'data' ||
        uri.host == _host) {
      return NavigationDecision.navigate;
    }
    emit(EngineLinkTapped(uri));
    return NavigationDecision.prevent;
  }

  @override
  Future<void> load(EngineConfig config) async {
    if (WebViewPlatform.instance == null) {
      throw UnsupportedError('tubekit has no player for this platform');
    }
    final gen = nextGeneration();
    // Hosts are case-insensitive and browsers lower them, so the origin must
    // be lower case to match.
    final id =
        (config.appId ?? (await PackageInfo.fromPlatform()).packageName)
            .toLowerCase();
    if (isClosed || gen != generation) return;
    _host = id;
    final origin = 'https://$id';
    final c = _controller ??= _create();
    await c.loadHtmlString(buildPage(config, gen, origin), baseUrl: origin);
  }

  @override
  void sendToPlayer(String json) => unawaited(
    _controller?.runJavaScript('window.tubekit.recv(${scriptJson(json)})'),
  );

  @override
  void setInteractive(bool interactive) {
    // Flutter decides who gets a tap on these platforms, but the page follows
    // so that YouTube does not react to taps meant for our controls.
    unawaited(call('setInteractive', [interactive]).catchError((_) => null));
  }

  @override
  bool get hasOwnFullscreen => false;

  @override
  Future<void> setOwnFullscreen(bool fullscreen) async {}

  @override
  Widget buildView(BuildContext context) {
    final c = _controller;
    return c == null ? const SizedBox.expand() : WebViewWidget(controller: c);
  }

  @override
  Future<void> dispose() async {
    await closeBridge();
    // Stops the sound now rather than when the WebView is collected.
    await _controller?.loadHtmlString('');
  }
}
