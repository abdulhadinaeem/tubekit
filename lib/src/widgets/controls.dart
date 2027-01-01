import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../chapter.dart';
import '../controller.dart';
import '../playlist.dart';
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

/// Which buttons the controls have and how gestures behave. Used by
/// [TubekitControls.below] and [TubekitControls.overlay].
@immutable
class TubekitControlsConfig {
  /// Creates a configuration.
  const TubekitControlsConfig({
    this.speeds = const [0.5, 0.75, 1, 1.25, 1.5, 2],
    this.showTime = true,
    this.showCaptions = true,
    this.showMute = true,
    this.showFullscreen = true,
    this.showSkip = false,
    this.skipStep = const Duration(seconds: 10),
    this.hideAfter = const Duration(seconds: 3),
    this.holdSpeed = 2,
    this.chapters = const [],
    this.playlist,
    this.leading = const [],
    this.trailing = const [],
  });

  /// The speeds to choose from. Empty hides the button.
  final List<double> speeds;

  /// Whether to show the time.
  final bool showTime;

  /// Whether to show the captions button.
  final bool showCaptions;

  /// Whether to show the sound button.
  final bool showMute;

  /// Whether to show the fullscreen button.
  final bool showFullscreen;

  /// Whether to show buttons that skip by [skipStep], where there is room.
  final bool showSkip;

  /// How far skip buttons and a double tap jump.
  final Duration skipStep;

  /// How long overlay controls stay while playing.
  final Duration hideAfter;

  /// The speed while a finger is held on the video, in overlay controls. Null
  /// turns this off.
  final double? holdSpeed;

  /// Marked on the seek bar. See [TubekitChapter.parse].
  final List<TubekitChapter> chapters;

  /// Adds buttons for the next and the previous video.
  final TubekitPlaylist? playlist;

  /// Your own buttons, after the play button.
  final List<Widget> leading;

  /// Your own buttons, before the fullscreen button.
  final List<Widget> trailing;
}

enum _Choices { none, speed, captions }

/// A bar with play, time, position, captions, speed, sound and fullscreen.
/// Place it anywhere: it only needs the controller. Buttons that do not fit
/// are left out.
class TubekitControlBar extends StatefulWidget {
  /// Creates a bar.
  const TubekitControlBar({
    super.key,
    required this.controller,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
    this.config = const TubekitControlsConfig(),
    this.transparent = false,
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// Which buttons to show.
  final TubekitControlsConfig config;

  /// Whether to leave out the background.
  final bool transparent;

  @override
  State<TubekitControlBar> createState() => _TubekitControlBarState();
}

class _TubekitControlBarState extends State<TubekitControlBar> {
  var _choices = _Choices.none;
  List<TubekitCaptionTrack> _tracks = const [];

  /// The position while dragging.
  Duration? _dragged;

  TubekitController get _c => widget.controller;
  TubekitLabels get _labels => widget.labels;

  Future<void> _showCaptions() async {
    final tracks = await _c.captionTracks();
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _choices = _Choices.captions;
    });
  }

  void _close() => setState(() => _choices = _Choices.none);

  ControlButton _button(ControlIcon icon, String label, VoidCallback onTap) =>
      ControlButton(
        icon: icon,
        label: label,
        onTap: onTap,
        theme: widget.theme,
      );

  /// Replaces the bar, so that nothing has to cover the video.
  Widget _choiceRow(TubekitValue v) {
    Widget choice(String text, bool selected, VoidCallback onTap) => TapTarget(
      label: text,
      selected: selected,
      onTap: () {
        onTap();
        _close();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Text(
          text,
          style: TextStyle(
            color: selected ? widget.theme.accent : null,
            fontWeight: selected ? FontWeight.bold : null,
          ),
        ),
      ),
    );
    return Row(
      children: [
        _button(ControlIcon.close, _labels.close, _close),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (_choices == _Choices.speed)
                  for (final s in widget.config.speeds)
                    choice(
                      _speedText(s),
                      (s - v.speed).abs() < 0.01,
                      () => _c.setSpeed(s),
                    )
                else ...[
                  choice(
                    _labels.off,
                    v.captionLanguage == null,
                    () => _c.setCaptions(null),
                  ),
                  for (final t in _tracks)
                    choice(
                      t.name,
                      v.captionLanguage == t.languageCode,
                      () => _c.setCaptions(t.languageCode),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Shrinks long text, so that the buttons always fit.
  Widget _fit(double width, Widget text) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: width),
    child: FittedBox(fit: BoxFit.scaleDown, child: text),
  );

  Widget _bar(TubekitValue v, double width) {
    final config = widget.config;
    // The overlay has these two in the middle of the video.
    final playlist = widget.transparent ? null : config.playlist;
    final hasPlaylist = playlist != null && width >= 300;
    final hasSkip =
        config.showSkip && !v.isLive && width >= (hasPlaylist ? 560 : 440);
    final hasMenus = width >= (hasPlaylist ? 390 : 300);
    final fullTime = width >= 420 + (hasPlaylist ? 88 : 0) + (hasSkip ? 88 : 0);
    return Row(
      children: [
        if (hasPlaylist)
          _button(ControlIcon.previous, _labels.previous, playlist.previous),
        playButton(_c, v, widget.theme, _labels),
        if (hasPlaylist) _button(ControlIcon.next, _labels.next, playlist.next),
        if (hasSkip) ...[
          _button(
            ControlIcon.back,
            _labels.skipBack,
            () => _c.seekBy(-config.skipStep),
          ),
          _button(
            ControlIcon.forward,
            _labels.skipForward,
            () => _c.seekBy(config.skipStep),
          ),
        ],
        ...config.leading,
        if (v.isLive)
          TapTarget(
            label: _labels.goToLive,
            onTap: _c.goToLive,
            child: _fit(
              80,
              Text(_labels.live, style: TextStyle(color: widget.theme.accent)),
            ),
          )
        else if (config.showTime && width >= 300)
          _fit(
            fullTime ? 150 : 62,
            _Time(_c, dragged: _dragged, full: fullTime),
          ),
        Expanded(
          child:
              v.isLive
                  ? const SizedBox()
                  : TubekitSeekBar(
                    controller: _c,
                    theme: widget.theme,
                    labels: _labels,
                    chapters: config.chapters,
                    onDrag: (p) => setState(() => _dragged = p),
                  ),
        ),
        if (config.showCaptions && hasMenus)
          ControlButton(
            icon: ControlIcon.captions,
            label: _labels.captions,
            onTap: _showCaptions,
            theme: widget.theme,
            color: v.captionLanguage == null ? null : widget.theme.accent,
          ),
        if (config.speeds.isNotEmpty && !v.isLive && hasMenus)
          TapTarget(
            label: '${_labels.speed}, ${_speedText(v.speed)}',
            onTap: () => setState(() => _choices = _Choices.speed),
            child: _fit(44, Text(_speedText(v.speed))),
          ),
        if (config.showMute)
          _button(
            v.isMuted ? ControlIcon.muted : ControlIcon.volume,
            v.isMuted ? _labels.unmute : _labels.mute,
            v.isMuted ? _c.unmute : _c.mute,
          ),
        ...config.trailing,
        if (config.showFullscreen)
          _button(
            v.isFullscreen ? ControlIcon.collapse : ControlIcon.expand,
            v.isFullscreen ? _labels.exitFullscreen : _labels.enterFullscreen,
            _c.toggleFullscreen,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3, // The bar has one line.
    child: ColoredBox(
      color:
          widget.transparent
              ? const Color(0x00000000)
              : widget.theme.background,
      child: DefaultTextStyle(
        style: widget.theme.textStyle.copyWith(color: widget.theme.foreground),
        maxLines: 1,
        child: ValueListenableBuilder(
          valueListenable: _c,
          builder:
              (context, v, _) =>
                  _choices == _Choices.none
                      ? LayoutBuilder(
                        builder: (_, size) => _bar(v, size.maxWidth),
                      )
                      : _choiceRow(v),
        ),
      ),
    ),
  );
}

String _speedText(double speed) =>
    '${speed.toString().replaceAll(RegExp(r'\.0$'), '')}x';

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
  const _Time(this.controller, {required this.dragged, required this.full});
  final TubekitController controller;
  final Duration? dragged;
  final bool full;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller.progress,
    builder: (_, p, __) {
      final at = formatTubekitDuration(dragged ?? p.position);
      return Text(
        full ? '$at / ${formatTubekitDuration(p.duration)}' : at,
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      );
    },
  );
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
    this.chapters = const [],
    this.onDrag,
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// Marked on the bar.
  final List<TubekitChapter> chapters;

  /// The position under the finger while dragging, then null.
  final ValueChanged<Duration?>? onDrag;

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

  void _dragTo(double? fraction) {
    setState(() => _drag = fraction);
    widget.onDrag?.call(
      fraction == null ? null : _c.progress.value.duration * fraction,
    );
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
          onHorizontalDragStart: (d) => _dragTo(_at(d.localPosition.dx)),
          onHorizontalDragUpdate: (d) => _dragTo(_at(d.localPosition.dx)),
          onHorizontalDragEnd: (_) {
            final to = _drag;
            _dragTo(null);
            if (to != null) _seek(to);
          },
          onHorizontalDragCancel: () => _dragTo(null),
          child: SizedBox(
            height: 44,
            child: CustomPaint(
              painter: _SeekPainter(
                played: _drag ?? p.fraction,
                buffered: p.buffered,
                dragging: _drag != null,
                theme: widget.theme,
                marks: [
                  if (p.duration > Duration.zero)
                    for (final c in widget.chapters)
                      if (c.start > Duration.zero && c.start < p.duration)
                        c.start.inMilliseconds / p.duration.inMilliseconds,
                ],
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
    this.marks = const [],
  });

  final double played;
  final double buffered;
  final bool dragging;
  final TubekitTheme theme;
  final List<double> marks;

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
    for (final m in marks) {
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(pad + width * m, y),
          width: 2,
          height: 8,
        ),
        Paint()..color = theme.foreground,
      );
    }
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
      !listEquals(old.marks, marks) ||
      old.theme != theme;
}

/// A slider for the volume. iOS does not let apps change the volume of a
/// player, so leave it out there.
class TubekitVolumeSlider extends StatelessWidget {
  /// Creates a slider.
  const TubekitVolumeSlider({
    super.key,
    required this.controller,
    this.theme = const TubekitTheme(),
    this.labels = const TubekitLabels(),
    this.width = 120,
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// The width.
  final double width;

  void _set(double dx) {
    const pad = _TubekitSeekBarState._padding;
    final to = ((dx - pad) / (width - 2 * pad)).clamp(0.0, 1.0);
    final c = controller;
    if (c.value.isMuted && to > 0) unawaited(c.unmute());
    unawaited(c.changeVolumeBy((to * 100).round() - c.value.volume));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, v, _) {
      final volume = v.isMuted ? 0 : v.volume;
      return Semantics(
        slider: true,
        label: labels.volume,
        value: '$volume%',
        increasedValue: '${(volume + 10).clamp(0, 100)}%',
        decreasedValue: '${(volume - 10).clamp(0, 100)}%',
        onIncrease: () => controller.changeVolumeBy(10),
        onDecrease: () => controller.changeVolumeBy(-10),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _set(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => _set(d.localPosition.dx),
          child: SizedBox(
            width: width,
            height: 44,
            child: CustomPaint(
              painter: _SeekPainter(
                played: volume / 100,
                buffered: 0,
                dragging: false,
                theme: theme,
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Controls on top of the video. See [TubekitControls.overlay].
class OverlayControls extends StatefulWidget {
  /// Creates the controls.
  const OverlayControls({
    super.key,
    required this.controller,
    required this.theme,
    required this.labels,
    this.config = const TubekitControlsConfig(),
  });

  /// The player.
  final TubekitController controller;

  /// Colors and sizes.
  final TubekitTheme theme;

  /// Texts.
  final TubekitLabels labels;

  /// Buttons and gestures.
  final TubekitControlsConfig config;

  @override
  State<OverlayControls> createState() => _OverlayControlsState();
}

class _OverlayControlsState extends State<OverlayControls> {
  bool _visible = true;
  Timer? _timer;
  bool _wasPlaying = false;

  /// The jump of a double tap, shown for a moment.
  Duration? _jump;
  Timer? _jumpTimer;

  /// The speed to go back to when the finger is lifted.
  double? _speedBefore;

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
    _timer = Timer(
      widget.config.hideAfter,
      () => setState(() => _visible = false),
    );
  }

  void _toggle() {
    setState(() => _visible = !_visible);
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _jumpTimer?.cancel();
    _release();
    if (!_c.isDisposed) _c.removeListener(_onChange);
    super.dispose();
  }

  void _skip(Duration step) {
    unawaited(_c.seekBy(step));
    _jumpTimer?.cancel();
    setState(() => _jump = step);
    _jumpTimer = Timer(
      const Duration(milliseconds: 600),
      () => setState(() => _jump = null),
    );
  }

  void _hold() {
    final speed = widget.config.holdSpeed;
    if (speed == null || !_c.value.isPlaying || _c.value.isLive) return;
    _speedBefore = _c.value.speed;
    unawaited(_c.setSpeed(speed));
  }

  void _release() {
    final speed = _speedBefore;
    _speedBefore = null;
    if (speed != null) unawaited(_c.setSpeed(speed));
  }

  /// A mouse that moves over the video shows the controls.
  void _hover() {
    if (!_visible) setState(() => _visible = true);
    _restart();
  }

  Widget _side(Duration step) => Expanded(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      onDoubleTap: () => _skip(step),
      onLongPressStart: (_) => _hold(),
      onLongPressEnd: (_) => _release(),
      onLongPressCancel: _release,
    ),
  );

  Widget _center(TubekitValue v) {
    if (!v.isReady) return const SizedBox();
    final playlist = widget.config.playlist;
    final size = widget.theme.iconSize;
    ControlButton button(ControlIcon icon, String label, VoidCallback onTap) =>
        ControlButton(
          icon: icon,
          label: label,
          onTap: onTap,
          theme: widget.theme,
          size: size * 1.3,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 20,
      children: [
        if (playlist != null)
          button(
            ControlIcon.previous,
            widget.labels.previous,
            playlist.previous,
          ),
        playButton(_c, v, widget.theme, widget.labels, size: size * 2),
        if (playlist != null)
          button(ControlIcon.next, widget.labels.next, playlist.next),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _restart(),
    onPointerHover: (_) => _hover(),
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
            children: [
              _side(-widget.config.skipStep),
              _side(widget.config.skipStep),
            ],
          ),
        ),
        if (_jump case final jump?)
          IgnorePointer(
            child: Align(
              // Time runs from left to right in every language.
              alignment: Alignment(jump.isNegative ? -0.7 : 0.7, 0),
              child: Text(
                '${jump.isNegative ? '-' : '+'}${jump.inSeconds.abs()}',
                style: widget.theme.textStyle.copyWith(
                  color: widget.theme.foreground,
                  fontSize: 22,
                ),
              ),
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
                      builder: (_, v, __) => _center(v),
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
                      config: widget.config,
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

/// The shortcuts of youtube.com: space or K plays, the arrows and J and L seek,
/// up and down change the volume, 0 to 9 jump, M mutes, C shows captions,
/// < and > change the speed, F toggles fullscreen and Escape leaves it.
Map<ShortcutActivator, VoidCallback> playerShortcuts(
  TubekitController c, {
  List<double> speeds = const [0.5, 0.75, 1, 1.25, 1.5, 2],
}) {
  VoidCallback seek(int seconds) => () => c.seekBy(Duration(seconds: seconds));
  void speed(bool faster) {
    final now = c.value.speed;
    final next =
        faster
            ? speeds.where((s) => s > now + 0.01).firstOrNull
            : speeds.where((s) => s < now - 0.01).lastOrNull;
    if (next != null) unawaited(c.setSpeed(next));
  }

  const digits = [
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  return {
    const SingleActivator(LogicalKeyboardKey.space): c.togglePlay,
    const SingleActivator(LogicalKeyboardKey.keyK): c.togglePlay,
    const SingleActivator(LogicalKeyboardKey.arrowRight): seek(5),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): seek(-5),
    const SingleActivator(LogicalKeyboardKey.keyL): seek(10),
    const SingleActivator(LogicalKeyboardKey.keyJ): seek(-10),
    const SingleActivator(LogicalKeyboardKey.arrowUp):
        () => c.changeVolumeBy(5),
    const SingleActivator(LogicalKeyboardKey.arrowDown):
        () => c.changeVolumeBy(-5),
    const SingleActivator(LogicalKeyboardKey.keyM):
        () => c.value.isMuted ? c.unmute() : c.mute(),
    const SingleActivator(LogicalKeyboardKey.keyC): c.toggleCaptions,
    const SingleActivator(LogicalKeyboardKey.keyF): c.toggleFullscreen,
    const SingleActivator(LogicalKeyboardKey.escape): c.exitFullscreen,
    const CharacterActivator('>'): () => speed(true),
    const CharacterActivator('<'): () => speed(false),
    for (final (i, key) in digits.indexed)
      SingleActivator(key):
          () => c.seekTo(c.progress.value.duration * (i / 10)),
  };
}
