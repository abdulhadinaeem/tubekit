// ignore_for_file: public_member_api_docs
import 'package:flutter/widgets.dart';
import 'theme.dart';

/// The icons, drawn here so that the package needs no icon font.
enum ControlIcon { play, pause, replay, volume, muted, expand, collapse }

/// A button with an icon.
class ControlButton extends StatelessWidget {
  /// Creates a button.
  const ControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.theme,
    this.size,
  });

  final ControlIcon icon;
  final String label;
  final VoidCallback onTap;
  final TubekitTheme theme;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final s = size ?? theme.iconSize;
    return TapTarget(
      label: label,
      onTap: onTap,
      child: CustomPaint(
        size: Size.square(s),
        painter: _IconPainter(icon, theme.foreground),
      ),
    );
  }
}

/// An area of at least 44 by 44 that works by touch, keyboard and screen
/// reader.
class TapTarget extends StatelessWidget {
  /// Creates a target.
  const TapTarget({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        ),
      ),
    ),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.color);

  final ControlIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a grid of 24.
    canvas.scale(size.width / 24, size.height / 24);
    final fill = Paint()..color = color;
    final line =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
    Path lines(List<List<Offset>> parts) {
      final path = Path();
      for (final p in parts) {
        path.addPolygon(p, false);
      }
      return path;
    }

    switch (icon) {
      case ControlIcon.play:
        canvas.drawPath(
          Path()..addPolygon(const [
            Offset(7, 4),
            Offset(20, 12),
            Offset(7, 20),
          ], true),
          fill,
        );
      case ControlIcon.pause:
        canvas
          ..drawRect(const Rect.fromLTWH(6, 4, 4, 16), fill)
          ..drawRect(const Rect.fromLTWH(14, 4, 4, 16), fill);
      case ControlIcon.replay:
        canvas
          ..drawArc(const Rect.fromLTWH(4, 5, 16, 16), -1.2, 5, false, line)
          ..drawPath(
            Path()..addPolygon(const [
              Offset(15, 1),
              Offset(15, 10),
              Offset(9, 5.5),
            ], true),
            fill,
          );
      case ControlIcon.volume || ControlIcon.muted:
        canvas.drawPath(
          Path()..addPolygon(const [
            Offset(3, 9),
            Offset(7, 9),
            Offset(12, 4),
            Offset(12, 20),
            Offset(7, 15),
            Offset(3, 15),
          ], true),
          fill,
        );
        if (icon == ControlIcon.muted) {
          canvas.drawPath(
            lines(const [
              [Offset(16, 9), Offset(22, 15)],
              [Offset(22, 9), Offset(16, 15)],
            ]),
            line,
          );
        } else {
          canvas
            ..drawArc(const Rect.fromLTWH(10, 8, 7, 8), -1, 2, false, line)
            ..drawArc(const Rect.fromLTWH(8, 4, 13, 16), -1, 2, false, line);
        }
      case ControlIcon.expand:
        canvas.drawPath(
          lines(const [
            [Offset(4, 9), Offset(4, 4), Offset(9, 4)],
            [Offset(15, 4), Offset(20, 4), Offset(20, 9)],
            [Offset(20, 15), Offset(20, 20), Offset(15, 20)],
            [Offset(9, 20), Offset(4, 20), Offset(4, 15)],
          ]),
          line,
        );
      case ControlIcon.collapse:
        canvas.drawPath(
          lines(const [
            [Offset(4, 9), Offset(9, 9), Offset(9, 4)],
            [Offset(15, 4), Offset(15, 9), Offset(20, 9)],
            [Offset(20, 15), Offset(15, 15), Offset(15, 20)],
            [Offset(9, 20), Offset(9, 15), Offset(4, 15)],
          ]),
          line,
        );
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}
