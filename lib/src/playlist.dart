import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'controller.dart';
import 'event.dart';
import 'source.dart';

/// Plays a list of your own videos in one player. For a playlist made on
/// YouTube use [TubekitSource.playlist] instead.
class TubekitPlaylist extends ChangeNotifier {
  /// Creates a playlist. [controller] should already have the first item as its
  /// source.
  TubekitPlaylist({
    required this.controller,
    required Iterable<TubekitSource> items,
    this.autoAdvance = true,
    this.repeat = false,
    this.skipUnplayable = true,
  }) : _items = [...items] {
    final at = _items.indexOf(controller.source);
    _index = at < 0 ? 0 : at;
    _subscription = controller.events.listen((e) {
      if (e is TubekitPlaying) _failures = 0;
      if (e is TubekitEnded && autoAdvance) unawaited(next());
      if (e is TubekitFailed && skipUnplayable && !e.error.canRetry) {
        // Stops once every item failed, or repeat would go on forever.
        if (++_failures < _items.length) unawaited(next());
      }
    });
  }

  /// The player.
  final TubekitController controller;

  /// Whether the next item starts when one ends.
  bool autoAdvance;

  /// Whether the first item follows the last.
  bool repeat;

  /// Whether to go on when a video was removed or can't be embedded.
  bool skipUnplayable;

  int _failures = 0;
  final List<TubekitSource> _items;
  late final StreamSubscription<TubekitEvent> _subscription;
  late int _index;

  /// The items, in order.
  List<TubekitSource> get items => List.unmodifiable(_items);

  /// The item that plays, or -1 when the list is empty or its first item was
  /// removed while playing.
  int get index => _items.isEmpty ? -1 : _index;

  /// The item that plays, or null.
  TubekitSource? get current =>
      _index >= 0 && _index < _items.length ? _items[_index] : null;

  /// Whether [next] does something.
  bool get hasNext =>
      _items.isNotEmpty && (repeat || _index < _items.length - 1);

  /// Whether [previous] does something.
  bool get hasPrevious => _items.isNotEmpty && (repeat || _index > 0);

  /// Plays the item at [index].
  Future<void> jumpTo(int index) async {
    RangeError.checkValidIndex(index, _items);
    _index = index;
    notifyListeners();
    await controller.load(_items[index]);
  }

  /// Plays the next item.
  Future<void> next() async {
    if (hasNext) await jumpTo((_index + 1) % _items.length);
  }

  /// Plays the previous item.
  Future<void> previous() async {
    if (hasPrevious) await jumpTo((_index > 0 ? _index : _items.length) - 1);
  }

  /// Adds an item at the end.
  void add(TubekitSource item) {
    _items.add(item);
    notifyListeners();
  }

  /// Adds an item at [index]. The current item keeps playing.
  void insert(int index, TubekitSource item) {
    _items.insert(index, item);
    if (index <= _index && _items.length > 1) _index++;
    notifyListeners();
  }

  /// Puts the items in random order, the current one first. It keeps playing.
  void shuffle([Random? random]) {
    final playing = current;
    if (playing != null) _items.removeAt(_index);
    _items.shuffle(random);
    if (playing != null) {
      _items.insert(0, playing);
      _index = 0;
    }
    notifyListeners();
  }

  /// Removes an item. Removing the one that plays does not stop it; [next]
  /// continues with the item that followed.
  void removeAt(int index) {
    _items.removeAt(index);
    // May become -1, so that next() gives the item now in first place.
    if (index <= _index) _index--;
    notifyListeners();
  }

  /// Moves an item from one place to another. The current item keeps playing.
  void move(int from, int to) {
    RangeError.checkValidIndex(from, _items);
    RangeError.checkValidIndex(to, _items);
    _items.insert(to, _items.removeAt(from));
    if (from == _index) {
      _index = to;
    } else if (from < _index && to >= _index) {
      _index--;
    } else if (from > _index && to <= _index) {
      _index++;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
