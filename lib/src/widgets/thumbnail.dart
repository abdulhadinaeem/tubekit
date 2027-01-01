import 'package:flutter/widgets.dart';
import '../controller.dart';
import '../metadata.dart';
import '../options.dart';
import '../source.dart';
import 'controls.dart';
import 'icons.dart';
import 'player.dart';
import 'theme.dart';

/// A video's thumbnail with a play button. Costs no more than an image, so use
/// it in lists.
class TubekitThumbnail extends StatelessWidget {
  /// Creates a thumbnail.
  const TubekitThumbnail({
    super.key,
    required this.videoId,
    this.onTap,
    this.aspectRatio = 16 / 9,
    this.borderRadius = BorderRadius.zero,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
    this.fileName = 'hqdefault',
  });

  /// The video.
  final String videoId;

  /// Called when tapped.
  final VoidCallback? onTap;

  /// Width divided by height.
  final double aspectRatio;

  /// Rounds the corners.
  final BorderRadius borderRadius;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// The file at YouTube, such as `maxresdefault`. `hqdefault` is used when the
  /// video does not have it.
  final String fileName;

  Widget _image(String name) => Image.network(
    '${TubekitMetadata.thumbnailOf(videoId, name: name)}',
    fit: BoxFit.cover,
    // YouTube's image server does not allow reading the pixels on web, where an
    // <img> element is needed instead.
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
    errorBuilder:
        (_, __, ___) =>
            name == 'hqdefault' ? const SizedBox() : _image('hqdefault'),
  );

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspectRatio,
    child: ClipRRect(
      borderRadius: borderRadius,
      child: TapTarget(
        label: labels.play,
        onTap: onTap ?? () {},
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF000000)),
            _image(fileName),
            if (onTap != null)
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.scrim,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: ExcludeSemantics(
                      child: IgnorePointer(
                        child: ControlButton(
                          icon: ControlIcon.play,
                          label: '',
                          onTap: () {},
                          theme: theme,
                          size: theme.iconSize * 1.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// A thumbnail that becomes a player when tapped, for lists with many videos.
/// The player is disposed when it scrolls out of the list.
class TubekitLazyPlayer extends StatefulWidget {
  /// Creates a lazy player. [source] must be a video, not a playlist.
  const TubekitLazyPlayer({
    super.key,
    required this.source,
    this.options = const TubekitOptions(),
    this.controls = TubekitControls.youtube,
    this.aspectRatio = 16 / 9,
    this.borderRadius = BorderRadius.zero,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
    this.createController,
    this.config = const TubekitControlsConfig(),
    this.thumbnailFileName = 'hqdefault',
    this.onCreated,
  });

  /// What to play.
  final TubekitSource source;

  /// Settings of the player. It always starts after the tap.
  final TubekitOptions options;

  /// Which controls to show.
  final TubekitControls controls;

  /// Width divided by height.
  final double aspectRatio;

  /// Rounds the corners.
  final BorderRadius borderRadius;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// Creates the controller yourself, for example with a resume store. This
  /// widget still disposes it.
  final TubekitController Function(TubekitSource source)? createController;

  /// Buttons and gestures of the controls.
  final TubekitControlsConfig config;

  /// See [TubekitThumbnail.fileName].
  final String thumbnailFileName;

  /// Gives you the controller after the tap.
  final ValueChanged<TubekitController>? onCreated;

  @override
  State<TubekitLazyPlayer> createState() => _TubekitLazyPlayerState();
}

class _TubekitLazyPlayerState extends State<TubekitLazyPlayer> {
  TubekitController? _controller;

  void _start() {
    setState(_create);
    widget.onCreated?.call(_controller!);
  }

  void _create() {
    _controller =
        (widget.createController?.call(widget.source) ??
              TubekitController(source: widget.source, options: widget.options))
          ..play();
  }

  @override
  void didUpdateWidget(TubekitLazyPlayer old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) {
      _controller?.dispose();
      _controller = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return c == null
        ? TubekitThumbnail(
          videoId: widget.source.videoId!,
          onTap: _start,
          fileName: widget.thumbnailFileName,
          aspectRatio: widget.aspectRatio,
          borderRadius: widget.borderRadius,
          theme: widget.theme,
          labels: widget.labels,
        )
        : TubekitPlayer(
          controller: c,
          controls: widget.controls,
          config: widget.config,
          aspectRatio: widget.aspectRatio,
          borderRadius: widget.borderRadius,
          theme: widget.theme,
          labels: widget.labels,
        );
  }
}
