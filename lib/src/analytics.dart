import 'dart:async';
import 'controller.dart';
import 'event.dart';

/// What was watched of one video.
class TubekitWatchReport {
  TubekitWatchReport._(this.videoId);

  /// The video.
  final String videoId;

  /// The time really watched, without skipped parts, in video time.
  Duration get watched => _watched;
  Duration _watched = Duration.zero;

  /// The milestones reached: 25, 50, 75 and 100 percent of the length.
  Set<int> get milestones => Set.unmodifiable(_milestones);
  final _milestones = <int>{};
}

/// Follows a controller and reports what is watched, for your own analytics.
/// Nothing is sent anywhere.
class TubekitWatchTracker {
  /// Starts following [controller]. [onMilestone] is called once for each of
  /// 25, 50, 75 and 100 percent, by position. [onFinished] is called when the
  /// video changes, and by [dispose].
  TubekitWatchTracker(
    this.controller, {
    this.onStarted,
    this.onMilestone,
    this.onFinished,
  }) {
    controller.progress.addListener(_onProgress);
    _subscription = controller.events.listen((e) {
      if (e is TubekitPlaying) _begin();
      if (e is TubekitEnded) _reach(100);
      if (e is TubekitVideoChanged) _finish();
    });
  }

  /// The player.
  final TubekitController controller;

  /// Playback of a video started for the first time.
  final void Function(TubekitWatchReport report)? onStarted;

  /// A milestone was reached.
  final void Function(TubekitWatchReport report, int percent)? onMilestone;

  /// The viewer is done with a video.
  final void Function(TubekitWatchReport report)? onFinished;

  late final StreamSubscription<TubekitEvent> _subscription;
  TubekitWatchReport? _report;
  Duration? _last;
  bool _disposed = false;

  /// The report of the current video, or null before it plays.
  TubekitWatchReport? get report => _report;

  void _begin() {
    final id = controller.value.videoId;
    if (id == null || _report?.videoId == id) return;
    _finish();
    final report = _report = TubekitWatchReport._(id);
    onStarted?.call(report);
  }

  void _onProgress() {
    final report = _report;
    final p = controller.progress.value;
    final last = _last;
    _last = p.position;
    if (report == null || last == null || !controller.value.isPlaying) return;
    final step = p.position - last;
    // YouTube's position sometimes slips back a little while buffering. Wait
    // until it is past the old one, so that nothing counts twice.
    if (step.isNegative && step > const Duration(seconds: -1)) {
      _last = last;
      return;
    }
    // A larger step than playback can make is a seek.
    final limit =
        controller.options.progressInterval * (controller.value.speed * 2) +
        const Duration(seconds: 1);
    if (step <= Duration.zero || step > limit) return;
    report._watched += step;
    for (final m in const [25, 50, 75]) {
      if (p.fraction * 100 >= m) _reach(m);
    }
  }

  void _reach(int percent) {
    final report = _report;
    if (report != null && report._milestones.add(percent)) {
      onMilestone?.call(report, percent);
    }
  }

  void _finish() {
    final report = _report;
    _report = null;
    _last = null;
    if (report != null) onFinished?.call(report);
  }

  /// Stops following and reports the last video. Call it before disposing the
  /// controller.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _finish();
    if (!controller.isDisposed) {
      controller.progress.removeListener(_onProgress);
    }
    unawaited(_subscription.cancel());
  }
}
