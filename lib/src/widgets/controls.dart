import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../controller.dart';
import '../value.dart';
import 'icons.dart';
import 'theme.dart';

/// Which controls a player has. Fixed once the player is created.
enum TubekitControls {
  /// YouTube's own controls. The default, and the only way for viewers to pick
  /// a quality.
  youtube,

  /// A bar below the video. The video itself stays uncovered.
  below,

  /// Controls on top of the video, with double tap to seek.
  ///
  /// YouTube's terms forbid visual elements in front of the player, so check
  /// them before using this in a published app:
  /// https://developers.google.com/youtube/terms/required-minimum-functionality
  overlay,

  /// None. Control the player with its `TubekitController`.
  none,
}

/// `1:05` or `1:02:05`.
String formatTubekitDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// A bar with play, time, position, speed, sound and fullscreen. Place it
/// anywhere: it only needs the controller.
class TubekitControlBar extends StatelessWidget {
  /// Creates a bar.
  const TubekitControlBar({
    super.key,
    required this.controller,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
    this.speeds = const [0.5, 1, 1.25, 1.5, 2],
    this.showFullscreen = true,
    this.transparent = false,
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// The speeds that the speed button goes through. Empty hides it.
  final List<double> speeds;

  /// Whether to show the fullscreen button.
  final bool showFullscreen;

  /// Whether to leave out the background.
  final bool transparent;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: transparent ? const Color(0x00000000) : theme.background,
    child: DefaultTextStyle(
      style: theme.textStyle.copyWith(color: theme.foreground),
      maxLines: 1,
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder:
            (context, v, _) => LayoutBuilder(
              builder: (context, constraints) {
                final roomy = constraints.maxWidth >= 300;
                return Row(
                  children: [
                    playButton(controller, v, theme, labels),
                    if (v.isLive)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          labels.live,
                          style: TextStyle(color: theme.accent),
                        ),
                      )
                    else if (roomy)
                      _Time(controller),
                    Expanded(
                      child:
                          v.isLive
                              ? const SizedBox()
                              : TubekitSeekBar(
                                controller: controller,
                                theme: theme,
                                labels: labels,
                              ),
                    ),
                    if (speeds.isNotEmpty && !v.isLive && roomy)
                      _SpeedButton(controller, v.speed, speeds, labels),
                    ControlButton(
                      icon: v.isMuted ? ControlIcon.muted : ControlIcon.volume,
                      label: v.isMuted ? labels.unmute : labels.mute,
                      onTap: v.isMuted ? controller.unmute : controller.mute,
                      theme: theme,
                    ),
                    if (showFullscreen)
                      ControlButton(
                        icon:
                            v.isFullscreen
                                ? ControlIcon.collapse
                                : ControlIcon.expand,
                        label:
                            v.isFullscreen
                                ? labels.exitFullscreen
                                : labels.enterFullscreen,
                        onTap: controller.toggleFullscreen,
                        theme: theme,
                      ),
                  ],
                );
              },
            ),
      ),
    ),
  );
}

/// The play button for the current state.
Widget playButton(
  TubekitController controller,
  TubekitValue v,
  TubekitTheme theme,
  TubekitLabels labels, {
  double? size,
}) {
  final (icon, label) = switch (v) {
    _ when v.isPlaying => (ControlIcon.pause, labels.pause),
    _ when v.status == TubekitStatus.ended => (
      ControlIcon.replay,
      labels.replay,
    ),
    _ => (ControlIcon.play, labels.play),
  };
  return ControlButton(
    icon: icon,
    label: label,
    onTap: controller.togglePlay,
    theme: theme,
    size: size,
  );
}

class _Time extends StatelessWidget {
  const _Time(this.controller);
  final TubekitController controller;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller.progress,
    builder:
        (_, p, __) => Text(
          '${formatTubekitDuration(p.position)} / '
          '${formatTubekitDuration(p.duration)}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
  );
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton(this.controller, this.speed, this.speeds, this.labels);
  final TubekitController controller;
  final double speed;
  final List<double> speeds;
  final TubekitLabels labels;

  @override
  Widget build(BuildContext context) {
    final text = '${speed.toString().replaceAll(RegExp(r'\.0$'), '')}x';
    return TapTarget(
      label: '${labels.speed}, $text',
      onTap: () {
        final next = speeds.where((s) => s > speed + 0.001);
        controller.setSpeed(next.isEmpty ? speeds.first : next.first);
      },
      child: Text(text),
    );
  }
}

/// A seek bar with the buffered part. Always runs from left to right, as video
/// timelines do in every language.
class TubekitSeekBar extends StatefulWidget {
  /// Creates a seek bar.
  const TubekitSeekBar({
    super.key,
    required this.controller,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  @override
  State<TubekitSeekBar> createState() => _TubekitSeekBarState();
}

class _TubekitSeekBarState extends State<TubekitSeekBar> {
  static const _padding = 10.0;

  /// The dragged position, from 0 to 1.
  double? _drag;

  TubekitController get _c => widget.controller;

  double _at(double dx) {
    final width = context.size!.width - 2 * _padding;
    return width <= 0 ? 0 : ((dx - _padding) / width).clamp(0.0, 1.0);
  }

  void _seek(double fraction) {
    final duration = _c.progress.value.duration;
    if (duration > Duration.zero) unawaited(_c.seekTo(duration * fraction));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _c.progress,
    builder: (context, p, _) {
      const step = Duration(seconds: 10);
      return Semantics(
        slider: true,
        label: widget.labels.seekBar,
        value: formatTubekitDuration(p.position),
        increasedValue: formatTubekitDuration(p.position + step),
        decreasedValue: formatTubekitDuration(
          p.position > step ? p.position - step : Duration.zero,
        ),
        onIncrease: () => _c.seekBy(step),
        onDecrease: () => _c.seekBy(-step),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _seek(_at(d.localPosition.dx)),
          onHorizontalDragStart:
              (d) => setState(() => _drag = _at(d.localPosition.dx)),
          onHorizontalDragUpdate:
              (d) => setState(() => _drag = _at(d.localPosition.dx)),
          onHorizontalDragEnd: (_) {
            final to = _drag;
            setState(() => _drag = null);
            if (to != null) _seek(to);
          },
          onHorizontalDragCancel: () => setState(() => _drag = null),
          child: SizedBox(
            height: 44,
            child: CustomPaint(
              painter: _SeekPainter(
                played: _drag ?? p.fraction,
                buffered: p.buffered,
                dragging: _drag != null,
                theme: widget.theme,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SeekPainter extends CustomPainter {
  const _SeekPainter({
    required this.played,
    required this.buffered,
    required this.dragging,
    required this.theme,
  });

  final double played;
  final double buffered;
  final bool dragging;
  final TubekitTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = _TubekitSeekBarState._padding;
    final width = size.width - 2 * pad;
    if (width <= 0) return;
    final y = size.height / 2;
    void bar(double to, Color color) => canvas.drawRRect(
      RRect.fromLTRBR(
        pad,
        y - 2,
        pad + width * to,
        y + 2,
        const Radius.circular(2),
      ),
      Paint()..color = color,
    );
    bar(1, theme.track);
    bar(buffered.clamp(0, 1), theme.track);
    bar(played, theme.accent);
    canvas.drawCircle(
      Offset(pad + width * played, y),
      dragging ? 9 : 6,
      Paint()..color = theme.accent,
    );
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.played != played ||
      old.buffered != buffered ||
      old.dragging != dragging ||
      old.theme != theme;
}

/// Controls on top of the video. See [TubekitControls.overlay].
class OverlayControls extends StatefulWidget {
  /// Creates the controls.
  const OverlayControls({
    super.key,
    required this.controller,
    required this.theme,
    required this.labels,
    this.seekStep = const Duration(seconds: 10),
    this.hideAfter = const Duration(seconds: 3),
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// How far a double tap jumps.
  final Duration seekStep;

  /// How long the controls stay while playing.
  final Duration hideAfter;

  @override
  State<OverlayControls> createState() => _OverlayControlsState();
}

class _OverlayControlsState extends State<OverlayControls> {
  bool _visible = true;
  Timer? _timer;
  bool _wasPlaying = false;

  TubekitController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    _wasPlaying = _c.value.isPlaying;
    _restart();
  }

  void _onChange() {
    final playing = _c.value.isPlaying;
    if (playing == _wasPlaying) return;
    _wasPlaying = playing;
    if (!playing) setState(() => _visible = true);
    _restart();
  }

  /// Hides after a while, but only while playing.
  void _restart() {
    _timer?.cancel();
    if (!_visible || !_c.value.isPlaying) return;
    _timer = Timer(widget.hideAfter, () => setState(() => _visible = false));
  }

  void _toggle() {
    setState(() => _visible = !_visible);
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_c.isDisposed) _c.removeListener(_onChange);
    super.dispose();
  }

  Widget _side(Duration step) => Expanded(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      onDoubleTap: () => _c.seekBy(step),
    ),
  );

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _restart(),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          label: _visible ? null : widget.labels.showControls,
          button: !_visible,
          onTap: _visible ? null : _toggle,
          excludeSemantics: true,
          child: Row(
            textDirection: TextDirection.ltr,
            children: [_side(-widget.seekStep), _side(widget.seekStep)],
          ),
        ),
        IgnorePointer(
          ignoring: !_visible,
          child: ExcludeSemantics(
            excluding: !_visible,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(color: widget.theme.scrim),
                    ),
                  ),
                  Center(
                    child: ValueListenableBuilder(
                      valueListenable: _c,
                      builder:
                          (_, v, __) =>
                              v.isReady
                                  ? playButton(
                                    _c,
                                    v,
                                    widget.theme,
                                    widget.labels,
                                    size: widget.theme.iconSize * 2,
                                  )
                                  : const SizedBox(),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: TubekitControlBar(
                      controller: _c,
                      theme: widget.theme,
                      labels: widget.labels,
                      transparent: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Space or K plays, arrows seek, M mutes, F toggles fullscreen.
Map<ShortcutActivator, VoidCallback> playerShortcuts(TubekitController c) => {
  const SingleActivator(LogicalKeyboardKey.space): c.togglePlay,
  const SingleActivator(LogicalKeyboardKey.keyK): c.togglePlay,
  const SingleActivator(LogicalKeyboardKey.arrowRight):
      () => c.seekBy(const Duration(seconds: 5)),
  const SingleActivator(LogicalKeyboardKey.arrowLeft):
      () => c.seekBy(const Duration(seconds: -5)),
  const SingleActivator(LogicalKeyboardKey.keyM):
      () => c.value.isMuted ? c.unmute() : c.mute(),
  const SingleActivator(LogicalKeyboardKey.keyF): c.toggleFullscreen,
};
