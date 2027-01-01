import 'dart:async';
import 'package:flutter/widgets.dart';
import '../controller.dart';
import '../event.dart';
import '../options.dart';
import '../source.dart';
import 'controls.dart';
import 'player.dart';
import 'thumbnail.dart';

/// A swipeable feed that plays the page on screen, like Shorts.
///
/// Only the current page and [preload] pages on each side have a player; the
/// others show a thumbnail.
class TubekitFeed extends StatefulWidget {
  /// Creates a feed.
  const TubekitFeed({
    super.key,
    required this.itemCount,
    required this.sourceAt,
    this.pageController,
    this.preload = 1,
    this.scrollDirection = Axis.vertical,
    this.aspectRatio = 9 / 16,
    this.options = const TubekitOptions(loop: true),
    this.controls = TubekitControls.none,
    this.createController,
    this.pageBuilder,
    this.onPageChanged,
    this.tapToPause = true,
    this.autoAdvance = false,
    this.onNearEnd,
    this.nearEnd = 3,
  }) : assert(preload >= 0);

  /// How many videos there are.
  final int itemCount;

  /// The video of a page.
  final TubekitSource Function(int index) sourceAt;

  /// Moves between pages.
  final PageController? pageController;

  /// How many pages to prepare on each side. Each costs a WebView.
  final int preload;

  /// The direction to swipe.
  final Axis scrollDirection;

  /// Width divided by height of the videos.
  final double aspectRatio;

  /// Settings of every player. The current page always plays.
  final TubekitOptions options;

  /// Which controls to show. YouTube's own controls take the swipes that start
  /// on the video on some platforms.
  final TubekitControls controls;

  /// Creates the controllers yourself. The feed still disposes them.
  final TubekitController Function(TubekitSource source)? createController;

  /// Lays out a page around [player], for example with a caption below it.
  /// [controller] is null while the page shows a thumbnail.
  final Widget Function(
    BuildContext context,
    int index,
    Widget player,
    TubekitController? controller,
  )?
  pageBuilder;

  /// Called when another page is on screen.
  final ValueChanged<int>? onPageChanged;

  /// Whether a tap on the video pauses or plays it. Only with
  /// [TubekitControls.none].
  final bool tapToPause;

  /// Moves to the next page when a video ends, rather than repeating it.
  final bool autoAdvance;

  /// Called when only [nearEnd] pages are left, to load more. Called once for
  /// each [itemCount].
  final VoidCallback? onNearEnd;

  /// When [onNearEnd] is called.
  final int nearEnd;

  @override
  State<TubekitFeed> createState() => _TubekitFeedState();
}

class _TubekitFeedState extends State<TubekitFeed> {
  late final PageController _pages = widget.pageController ?? PageController();
  final _controllers = <int, TubekitController>{};
  late int _current = _pages.initialPage;
  int _askedAt = -1;

  @override
  void initState() {
    super.initState();
    _update();
    _play();
    _checkEnd();
  }

  void _checkEnd() {
    final count = widget.itemCount;
    if (widget.onNearEnd == null ||
        _askedAt == count ||
        count - 1 - _current > widget.nearEnd) {
      return;
    }
    _askedAt = count;
    // Not while building, as it will likely call setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onNearEnd?.call();
    });
  }

  void _onEnded(TubekitController c) {
    if (!widget.autoAdvance ||
        _controllers[_current] != c ||
        _current >= widget.itemCount - 1) {
      return;
    }
    unawaited(
      _pages.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      ),
    );
  }

  /// Not on every rebuild, or a video paused by the viewer would start again.
  void _play() => unawaited(_controllers[_current]?.play());

  @override
  void didUpdateWidget(TubekitFeed old) {
    super.didUpdateWidget(old);
    _controllers.removeWhere((i, c) {
      final keep = i < widget.itemCount && c.source == widget.sourceAt(i);
      if (!keep) _disposeLater(c);
      return !keep;
    });
    _update();
    _checkEnd();
  }

  /// The player widget still uses it in this frame.
  void _disposeLater(TubekitController c) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());

  /// Creates and disposes players so that only the pages nearby have one.
  void _update() {
    bool near(int i) =>
        i >= 0 &&
        i < widget.itemCount &&
        (i - _current).abs() <= widget.preload;
    _controllers.removeWhere((i, c) {
      if (!near(i)) _disposeLater(c);
      return !near(i);
    });
    for (
      var i = _current - widget.preload;
      i <= _current + widget.preload;
      i++
    ) {
      if (!near(i) || _controllers.containsKey(i)) continue;
      final source = widget.sourceAt(i);
      final c =
          _controllers[i] =
              widget.createController?.call(source) ??
              TubekitController(source: source, options: widget.options);
      c.events.listen((e) {
        if (e is TubekitEnded) _onEnded(c);
      });
    }
  }

  void _onPageChanged(int index) {
    unawaited(_controllers[_current]?.pause());
    setState(() {
      _current = index;
      _update();
    });
    _play();
    _checkEnd();
    widget.onPageChanged?.call(index);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    if (widget.pageController == null) _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _pages,
    scrollDirection: widget.scrollDirection,
    // Builds the neighbours, so that they can load.
    allowImplicitScrolling: widget.preload > 0,
    itemCount: widget.itemCount,
    onPageChanged: _onPageChanged,
    itemBuilder: (context, i) {
      final c = _controllers[i];
      final id = widget.sourceAt(i).videoId;
      final player = Center(
        child:
            c != null
                ? GestureDetector(
                  key: ValueKey(c),
                  onTap:
                      widget.tapToPause &&
                              widget.controls == TubekitControls.none
                          ? c.togglePlay
                          : null,
                  child: TubekitPlayer(
                    controller: c,
                    controls: widget.controls,
                    aspectRatio: widget.aspectRatio,
                  ),
                )
                : id != null
                ? TubekitThumbnail(videoId: id, aspectRatio: widget.aspectRatio)
                : const SizedBox(),
      );
      return widget.pageBuilder?.call(context, i, player, c) ?? player;
    },
  );
}
