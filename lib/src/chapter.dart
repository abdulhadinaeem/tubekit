import 'package:flutter/foundation.dart';

/// A chapter of a video.
@immutable
class TubekitChapter {
  /// Creates a chapter.
  const TubekitChapter({required this.start, required this.title});

  /// Where it starts.
  final Duration start;

  /// Its title.
  final String title;

  static final _line = RegExp(
    r'^[^\w]*(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?!\d)[\s\-–—|:.)\]]*(.*)$',
  );

  /// Reads the chapters from a video description, as YouTube does: lines that
  /// begin with a time, in order, the first at `0:00`. Returns an empty list
  /// when there are fewer than two.
  ///
  /// The player does not give the description. Get it from your own backend or
  /// the YouTube Data API.
  static List<TubekitChapter> parse(String description) {
    final found = <TubekitChapter>[];
    for (final line in description.split('\n')) {
      final m = _line.firstMatch(line.trim());
      final title = m?.group(4)?.trim() ?? '';
      if (m == null || title.isEmpty) continue;
      final start = Duration(
        hours: int.parse(m.group(1) ?? '0'),
        minutes: int.parse(m.group(2)!),
        seconds: int.parse(m.group(3)!),
      );
      if (found.isEmpty ? start != Duration.zero : start <= found.last.start) {
        continue;
      }
      found.add(TubekitChapter(start: start, title: title));
    }
    return found.length < 2 ? const [] : found;
  }

  /// The chapter at [position], or null before the first.
  static TubekitChapter? at(List<TubekitChapter> chapters, Duration position) {
    TubekitChapter? current;
    for (final c in chapters) {
      if (c.start <= position) current = c;
    }
    return current;
  }

  @override
  bool operator ==(Object other) =>
      other is TubekitChapter && other.start == start && other.title == title;

  @override
  int get hashCode => Object.hash(start, title);

  @override
  String toString() => 'TubekitChapter($start, $title)';
}
