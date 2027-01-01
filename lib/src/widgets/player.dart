import 'dart:async';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../controller.dart';
import '../error.dart';
import '../value.dart';
import 'controls.dart';
import 'floating.dart';
import 'icons.dart';
import 'theme.dart';

/// Shows a player.
class TubekitPlayer extends StatefulWidget {
  /// Creates a player.
  const TubekitPlayer({
    super.key,
    required this.controller,
    this.controls = TubekitControls.youtube,
    this.config = const TubekitControlsConfig(),
    this.aspectRatio = 16 / 9,
    this.borderRadius = BorderRadius.zero,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
    this.pauseWhenHidden = true,
    this.resumeWhenVisible = false,
    this.floatWhenScrolledAway = false,
    this.floatingWidth = 356,
    this.autofocus = false,
    this.errorBuilder,
    this.loadingBuilder,
    this.fullscreenOrientations,
    this.orientationsAfterFullscreen = const [],
    this.systemUiModeAfterFullscreen = SystemUiMode.edgeToEdge,
  });

  /// The player to show. Only one widget can show it at a time.
  final TubekitController controller;

  /// Which controls to show.
  final TubekitControls controls;

  /// Buttons and gestures of the controls below and over the video.
  final TubekitControlsConfig config;

  /// Width divided by height of the video. Use 9 / 16 for Shorts.
  final double aspectRatio;

  /// Rounds the corners of the video.
  final BorderRadius borderRadius;

  /// Colors and sizes of the controls.
  final TubekitTheme theme;

  /// Texts of the controls.
  final TubekitLabels labels;

  /// Pauses when the player is scrolled away, covered by another page, or the
  /// app is in the background. YouTube does not allow playback that the viewer
  /// can't see, so turn this off only if you pause it yourself.
  final bool pauseWhenHidden;

  /// Whether a video paused by [pauseWhenHidden] goes on when it is visible
  /// again.
  final bool resumeWhenVisible;

  /// Keeps playing in a small player in the corner when a playing video is
  /// scrolled away. Not on web, where moving the player would reload it; there
  /// it pauses.
  final bool floatWhenScrolledAway;

  /// The width of the floating player. YouTube asks for at least 200 by 200, and
  /// 356 wide gives a 16:9 video that height.
  final double floatingWidth;

  /// Whether keyboard shortcuts work without a click first.
  final bool autofocus;

  /// Shown instead of the default message when playback fails.
  final Widget Function(
    BuildContext context,
    TubekitError error,
    VoidCallback retry,
  )?
  errorBuilder;

  /// Shown while the player loads.
  final WidgetBuilder? loadingBuilder;

  /// The orientations allowed in fullscreen. By default landscape, or portrait
  /// for vertical videos.
  final List<DeviceOrientation>? fullscreenOrientations;

  /// The orientations of your app, set again after fullscreen. Flutter can't
  /// tell what they were, so pass them if your app limits them.
  final List<DeviceOrientation> orientationsAfterFullscreen;

  /// The system bars of your app, set again after fullscreen.
  final SystemUiMode systemUiModeAfterFullscreen;

  @override
  State<TubekitPlayer> createState() => _TubekitPlayerState();
}

class _TubekitPlayerState extends State<TubekitPlayer>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  /// Moves the same platform view between the page and fullscreen.
  final _viewKey = GlobalKey();
  final _positions = <ScrollPosition>[];
  final _scrollBoxes = <BuildContext>[];
  PageRoute<void>? _route;
  NavigatorState? _navigator;
  bool _checkScheduled = false;
  bool _wasVisible = false;
  bool _appHidden = false;
  bool _pausedByUs = false;

  OverlayEntry? _floating;
  bool _floatingClosed = false;

  /// Where the page was scrolled to when the video was last visible.
  double? _scrolledTo;

  bool get _canFloat =>
      widget.floatWhenScrolledAway && !_c.engine.hasOwnFullscreen;

  /// A list must not drop the player while it floats, or is about to.
  @override
  bool get wantKeepAlive =>
      _canFloat && (_floating != null || _c.value.isPlaying);

  TubekitController get _c => widget.controller;
  bool get _youtube => widget.controls == TubekitControls.youtube;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attach();
  }

  void _attach() {
    _c
      ..attach()
      ..addListener(_onChange);
    // After the frame, as it notifies listeners.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _c.initialize(
          youtubeControls: _youtube,
          interactive: _youtube || widget.controls == TubekitControls.below,
        ),
      );
    });
  }

  void _detach(TubekitController c) {
    if (c.isDisposed) return;
    c
      ..removeListener(_onChange)
      ..detach();
  }

  @override
  void didUpdateWidget(TubekitPlayer old) {
    super.didUpdateWidget(old);
    if (old.controller != _c) {
      _detach(old.controller);
      _stopFloating();
      _wasVisible = false;
      _pausedByUs = false;
      _attach();
    }
    _scheduleCheck();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Changes when another page covers this one. The replacement needs a newer
    // Flutter than this package does.
    // ignore: deprecated_member_use
    TickerMode.of(context);
    _stopFollowingScroll();
    var state = context.findAncestorStateOfType<ScrollableState>();
    while (state != null) {
      _positions.add(state.position..addListener(_scheduleCheck));
      _scrollBoxes.add(state.context);
      state = state.context.findAncestorStateOfType<ScrollableState>();
    }
    _c.setCovered(!(ModalRoute.of(context)?.isCurrent ?? true));
    _scheduleCheck();
  }

  void _stopFollowingScroll() {
    for (final p in _positions) {
      p.removeListener(_scheduleCheck);
    }
    _positions.clear();
    _scrollBoxes.clear();
  }

  @override
  void didChangeMetrics() => _scheduleCheck();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appHidden =
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    // No frames are drawn in the background, so check now.
    _check();
  }

  // Visibility ---------------------------------------------------------------

  void _scheduleCheck() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _checkScheduled = false;
        _check();
      })
      ..ensureVisualUpdate();
  }

  void _check() {
    if (!mounted || _c.isDisposed) return;
    final fraction = _visibleFraction();
    if (fraction > 0) {
      _scrolledTo = _positions.firstOrNull?.pixels;
      _floatingClosed = false;
      if (_floating != null) _stopFloating();
    } else if (_shouldFloat()) {
      _startFloating();
      _c.setVisibility(1);
      return;
    } else {
      _stopFloating();
    }
    if (widget.pauseWhenHidden &&
        _wasVisible &&
        fraction == 0 &&
        _c.value.isPlaying) {
      _pausedByUs = true;
      unawaited(_c.pause());
    }
    if (fraction > 0.5 && _pausedByUs) {
      _pausedByUs = false;
      if (widget.resumeWhenVisible) unawaited(_c.play());
    }
    _wasVisible = fraction > 0;
    _c.setVisibility(fraction);
  }

  // Floating -----------------------------------------------------------------

  /// Only when it was scrolled away, not under another page or in the
  /// background.
  bool _shouldFloat() =>
      _canFloat &&
      !_floatingClosed &&
      !_appHidden &&
      _positions.isNotEmpty &&
      _pageShown &&
      (_floating != null || (_wasVisible && _c.value.isPlaying));

  /// Whether no other page covers this one.
  // ignore: deprecated_member_use
  bool get _pageShown => TickerMode.getNotifier(context).value;

  void _startFloating() {
    if (_floating != null) return;
    final entry =
        _floating = OverlayEntry(
          builder:
              (context) => FloatingPlayer(
                controller: _c,
                video: _video(context),
                aspectRatio: widget.aspectRatio,
                width: widget.floatingWidth,
                theme: widget.theme,
                labels: widget.labels,
                onRestore: _scrollBack,
                onClose: () {
                  _floatingClosed = true;
                  _stopFloating();
                  unawaited(_c.pause());
                },
              ),
        );
    setState(() {});
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  void _stopFloating({bool disposing = false}) {
    final entry = _floating;
    if (entry == null) return;
    _floating = null;
    entry
      ..remove()
      ..dispose();
    if (!disposing) {
      setState(() {});
      updateKeepAlive();
    }
  }

  void _scrollBack() {
    final to = _scrolledTo, position = _positions.firstOrNull;
    if (to == null || position == null) return;
    unawaited(
      position.animateTo(
        to,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      ),
    );
  }

  double _visibleFraction() {
    if (_appHidden) return 0;
    if (_c.value.isFullscreen) return 1;
    if (!_pageShown) return 0;
    final own = _rect(context);
    // A list gives a child it keeps but does not show no finite place.
    if (own == null || !own.isFinite || own.isEmpty) return 0;
    final view = View.of(context);
    var seen = own.intersect(
      Offset.zero & (view.physicalSize / view.devicePixelRatio),
    );
    for (final box in _scrollBoxes) {
      final r = box.mounted ? _rect(box) : null;
      if (r != null) seen = seen.intersect(r);
    }
    if (seen.width <= 0 || seen.height <= 0) return 0;
    return (seen.width * seen.height) / (own.width * own.height);
  }

  static Rect? _rect(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  // Fullscreen ---------------------------------------------------------------

  void _onChange() {
    if (!mounted) return;
    if (!_c.engine.hasOwnFullscreen) {
      if (_c.value.isFullscreen && _route == null) _enter();
      if (!_c.value.isFullscreen && _route != null) _leave();
    }
    // Only a tap or a call starts a video that is paused, so it is not ours now.
    if (_c.value.isPlaying) _pausedByUs = false;
    updateKeepAlive();
    _floating?.markNeedsBuild();
    setState(() {});
  }

  void _enter() {
    final navigator = _navigator = Navigator.of(context, rootNavigator: true);
    final route =
        _route = PageRouteBuilder<void>(
          // The platform view can't be in two places, so there is nothing to
          // animate between.
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, __) => _fullscreenPage(),
        );
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    unawaited(
      SystemChrome.setPreferredOrientations(
        widget.fullscreenOrientations ??
            (widget.aspectRatio >= 1
                ? const [
                  DeviceOrientation.landscapeLeft,
                  DeviceOrientation.landscapeRight,
                ]
                : const [DeviceOrientation.portraitUp]),
      ),
    );
    unawaited(
      navigator.push(route).then((_) {
        // The back button or gesture closed it.
        if (_route == route) {
          _route = null;
          _restoreSystem();
          unawaited(_c.exitFullscreen());
        }
      }),
    );
  }

  void _leave() {
    final route = _route;
    _route = null;
    _restoreSystem();
    if (route == null) return;
    if (route.isCurrent) {
      _navigator?.pop();
    } else if (route.isActive) {
      _navigator?.removeRoute(route);
    }
  }

  void _restoreSystem() {
    unawaited(
      SystemChrome.setEnabledSystemUIMode(widget.systemUiModeAfterFullscreen),
    );
    unawaited(
      SystemChrome.setPreferredOrientations(widget.orientationsAfterFullscreen),
    );
  }

  Widget _fullscreenPage() => ColoredBox(
    color: widget.theme.background,
    child: ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        if (!_c.value.isFullscreen) return const SizedBox.expand();
        final android = _c.androidFullscreenView;
        if (android != null) return android;
        final video = Center(
          child: AspectRatio(
            aspectRatio: widget.aspectRatio,
            child: _video(context),
          ),
        );
        return SafeArea(
          child: switch (widget.controls) {
            TubekitControls.below => Column(
              children: [Expanded(child: video), _bar()],
            ),
            TubekitControls.overlay || TubekitControls.none => video,
            // YouTube's controls can't close this page, and nothing may cover
            // them, so the button gets its own space.
            TubekitControls.youtube => Flex(
              direction:
                  MediaQuery.orientationOf(context) == Orientation.landscape
                      ? Axis.horizontal
                      : Axis.vertical,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ControlButton(
                  icon: ControlIcon.collapse,
                  label: widget.labels.exitFullscreen,
                  onTap: _c.exitFullscreen,
                  theme: widget.theme,
                ),
                Expanded(child: SizedBox.expand(child: video)),
              ],
            ),
          },
        );
      },
    ),
  );

  // Building -----------------------------------------------------------------

  Widget _bar() => TubekitControlBar(
    controller: _c,
    theme: widget.theme,
    labels: widget.labels,
    config: widget.config,
  );

  Widget _video(BuildContext context) {
    final v = _c.value;
    final error = v.error;
    return CallbackShortcuts(
      bindings:
          _youtube
              ? const {}
              : playerShortcuts(_c, speeds: widget.config.speeds),
      child: Focus(
        autofocus: widget.autofocus,
        canRequestFocus: !_youtube,
        child: Stack(
          fit: StackFit.expand,
          children: [
            KeyedSubtree(key: _viewKey, child: _c.engine.buildView(context)),
            if (error != null)
              widget.errorBuilder?.call(context, error, _c.retry) ??
                  _ErrorMessage(
                    controller: _c,
                    error: error,
                    theme: widget.theme,
                    labels: widget.labels,
                  )
            else if (v.status == TubekitStatus.idle ||
                v.status == TubekitStatus.loading)
              Semantics(
                label: widget.labels.loading,
                child: widget.loadingBuilder?.call(context) ?? const SizedBox(),
              )
            else if (widget.controls == TubekitControls.overlay &&
                _floating == null)
              OverlayControls(
                controller: _c,
                theme: widget.theme,
                labels: widget.labels,
                config: widget.config,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final elsewhere =
        _floating != null ||
        (_c.value.isFullscreen && !_c.engine.hasOwnFullscreen);
    final video = AspectRatio(
      aspectRatio: widget.aspectRatio,
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: elsewhere ? const SizedBox.expand() : _video(context),
        ),
      ),
    );
    if (widget.controls != TubekitControls.below) return video;
    return Column(
      mainAxisSize: MainAxisSize.min,
      // The bar keeps its place while floating, or the page would jump.
      children: [video, if (!elsewhere || _floating != null) _bar()],
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopFollowingScroll();
    _stopFloating(disposing: true);
    final c = _c;
    final route = _route;
    _route = null;
    if (route != null) {
      _restoreSystem();
      final navigator = _navigator;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) navigator?.removeRoute(route);
        if (!c.isDisposed) unawaited(c.exitFullscreen());
      });
    }
    _detach(c);
    super.dispose();
  }
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({
    required this.controller,
    required this.error,
    required this.theme,
    required this.labels,
  });

  final TubekitController controller;
  final TubekitError error;
  final TubekitTheme theme;
  final TubekitLabels labels;

  Widget _button(String text, VoidCallback onTap) => TapTarget(
    label: text,
    onTap: onTap,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.foreground),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(text),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: theme.background,
    child: DefaultTextStyle(
      style: theme.textStyle.copyWith(color: theme.foreground),
      textAlign: TextAlign.center,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(labels.errorText(error)),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  if (error.canRetry) _button(labels.retry, controller.retry),
                  _button(labels.openInYoutube, controller.openInYoutube),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
