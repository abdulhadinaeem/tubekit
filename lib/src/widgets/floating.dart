import 'dart:math';
import 'package:flutter/widgets.dart';
import '../controller.dart';
import 'controls.dart';
import 'icons.dart';
import 'theme.dart';

/// The small player in a corner, above the page. It can be dragged. Its buttons
/// are below the video, as nothing may cover it.
class FloatingPlayer extends StatefulWidget {
  /// Creates the player.
  const FloatingPlayer({
    super.key,
    required this.controller,
    required this.video,
    required this.aspectRatio,
    required this.width,
    required this.theme,
    required this.labels,
    required this.onRestore,
    required this.onClose,
  });

  /// The player.
  final TubekitController controller;

  /// The video itself.
  final Widget video;

  /// Width divided by height.
  final double aspectRatio;

  /// The width, if the screen has room for it.
  final double width;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// Goes back to the page.
  final VoidCallback onRestore;

  /// Closes it.
  final VoidCallback onClose;

  @override
  State<FloatingPlayer> createState() => _FloatingPlayerState();
}

class _FloatingPlayerState extends State<FloatingPlayer> {
  static const _margin = 12.0;
  static const _barHeight = 44.0;

  /// From the bottom right corner.
  Offset _offset = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = inset.deflateSize(constraints.biggest);
        // YouTube asks for at least 200 by 200, so it does not shrink further
        // than the screen demands.
        var width = min(widget.width, screen.width - 2 * _margin);
        final tallest = screen.height - 2 * _margin - _barHeight;
        width = max(0, min(width, tallest * widget.aspectRatio));
        final height = width / widget.aspectRatio + _barHeight;
        final free = Offset(
          max(0, screen.width - width - 2 * _margin),
          max(0, screen.height - height - 2 * _margin),
        );
        Offset inside(Offset o) =>
            Offset(o.dx.clamp(0, free.dx), o.dy.clamp(0, free.dy));
        final at = inside(_offset);
        return Stack(
          children: [
            Positioned(
              right: inset.right + _margin + at.dx,
              bottom: inset.bottom + _margin + at.dy,
              width: width,
              height: height,
              child: GestureDetector(
                onPanUpdate:
                    (d) => setState(() => _offset = inside(at - d.delta)),
                child: ColoredBox(
                  color: widget.theme.background,
                  child: Column(
                    children: [
                      Expanded(child: widget.video),
                      SizedBox(height: _barHeight, child: _bar()),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _bar() => ValueListenableBuilder(
    valueListenable: widget.controller,
    builder:
        (_, v, __) => Row(
          children: [
            playButton(widget.controller, v, widget.theme, widget.labels),
            Expanded(
              child: Text(
                v.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: widget.theme.textStyle.copyWith(
                  color: widget.theme.foreground,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            ControlButton(
              icon: ControlIcon.restore,
              label: widget.labels.backToPage,
              onTap: widget.onRestore,
              theme: widget.theme,
            ),
            ControlButton(
              icon: ControlIcon.close,
              label: widget.labels.close,
              onTap: widget.onClose,
              theme: widget.theme,
            ),
          ],
        ),
  );
}
