import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/testing.dart';
import 'package:tubekit/tubekit.dart';

const id = 'M7lc1UVf-VE', other = 'jNQXAC9IVRw';

void main() {
  late FakePlayerEngine engine;
  late TubekitController c;

  void create({bool web = false}) {
    engine = FakePlayerEngine(hasOwnFullscreen: web);
    c = TubekitController(
      source: TubekitSource.video(id),
      coordinator: TubekitCoordinator(),
      engine: engine,
    );
    addTearDown(c.dispose);
  }

  Future<void> show(WidgetTester t, Widget child) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await t.pump();
  }

  void play([int seconds = 30]) {
    engine
      ..emit(const EngineStateChanged(1))
      ..emitProgress(Duration(seconds: seconds));
  }

  Widget below(double width, TubekitControlsConfig config) => Center(
    child: SizedBox(
      width: width,
      child: TubekitPlayer(
        controller: c,
        controls: TubekitControls.below,
        config: config,
      ),
    ),
  );

  testWidgets('captions menu', (t) async {
    create();
    engine.answers['captionTracks'] = [
      {'languageCode': 'en', 'displayName': 'English'},
    ];
    await show(t, below(400, const TubekitControlsConfig()));
    await t.tap(find.bySemanticsLabel('Captions'));
    await t.pump();
    await t.tap(find.text('English'));
    await t.pump();
    expect(c.value.captionLanguage, 'en');
    await t.tap(find.bySemanticsLabel('Captions'));
    await t.pump();
    await t.tap(find.text('Off'));
    await t.pump();
    expect(c.value.captionLanguage, isNull);
    // Closing chooses nothing.
    await t.tap(find.bySemanticsLabel('Captions'));
    await t.pump();
    final calls = engine.calls.length;
    await t.tap(find.bySemanticsLabel('Close'));
    await t.pump();
    expect(engine.calls, hasLength(calls));
    expect(find.byType(TubekitSeekBar), findsOneWidget);
  });

  testWidgets('every width and text size fits, with every button', (t) async {
    create();
    final playlist = TubekitPlaylist(controller: c, items: [c.source]);
    addTearDown(playlist.dispose);
    for (final live in [false, true]) {
      for (final controls in [TubekitControls.below, TubekitControls.overlay]) {
        for (final width in [200.0, 300.0, 328.0, 390.0, 440.0, 560.0, 780.0]) {
          await t.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(3)),
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: width,
                      child: TubekitPlayer(
                        controller: c,
                        controls: controls,
                        config: TubekitControlsConfig(
                          showSkip: true,
                          playlist: playlist,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          engine
            ..emit(EngineVideoData(videoId: id, isLive: live))
            ..emitProgress(
              const Duration(hours: 1),
              duration: const Duration(hours: 10),
            );
          await t.pump();
          expect(t.takeException(), isNull, reason: '$controls $width $live');
        }
      }
    }
  });

  testWidgets('skip, playlist and own buttons', (t) async {
    create();
    final playlist = TubekitPlaylist(
      controller: c,
      items: [c.source, TubekitSource.video(other)],
    );
    addTearDown(playlist.dispose);
    await show(
      t,
      below(
        700,
        TubekitControlsConfig(
          showSkip: true,
          playlist: playlist,
          showMute: false,
          trailing: const [Text('mine')],
        ),
      ),
    );
    engine.emitProgress(const Duration(seconds: 30));
    await t.pump();
    await t.tap(find.bySemanticsLabel('Skip forward'));
    expect(engine.calls.last.$2.first, 40.0);
    await t.tap(find.bySemanticsLabel('Skip back'));
    expect(engine.calls.last.$2.first, 30.0);
    expect(find.text('mine'), findsOneWidget);
    expect(find.bySemanticsLabel('Mute'), findsNothing);
    await t.tap(find.bySemanticsLabel('Next video'));
    await t.pump();
    expect(playlist.index, 1);
    await t.tap(find.bySemanticsLabel('Previous video'));
    await t.pump();
    expect(playlist.index, 0);
  });

  testWidgets('shows the time under the finger while dragging', (t) async {
    create();
    await show(
      t,
      below(
        500,
        const TubekitControlsConfig(
          chapters: [
            TubekitChapter(start: Duration.zero, title: 'a'),
            TubekitChapter(start: Duration(seconds: 50), title: 'b'),
          ],
        ),
      ),
    );
    engine.emitProgress(Duration.zero);
    await t.pump();
    final bar = t.getRect(find.byType(TubekitSeekBar));
    final g = await t.startGesture(bar.centerLeft + const Offset(15, 0));
    await g.moveBy(const Offset(40, 0));
    await g.moveTo(bar.center);
    await t.pump();
    expect(find.text('0:50 / 1:40'), findsOneWidget);
    await g.up();
    await t.pump();
    expect(engine.calls.single.$2.first, closeTo(50, 1));
  });

  testWidgets('the live mark jumps to the newest moment', (t) async {
    create();
    await show(t, below(400, const TubekitControlsConfig()));
    engine.emit(const EngineVideoData(videoId: id, isLive: true));
    await t.pump();
    await t.tap(find.text('LIVE'));
    expect(engine.methods.first, 'seekTo');
  });

  testWidgets('holding plays faster until released', (t) async {
    create();
    await show(
      t,
      TubekitPlayer(controller: c, controls: TubekitControls.overlay),
    );
    play();
    await t.pump();
    final at =
        t.getRect(find.byType(TubekitPlayer)).topLeft + const Offset(60, 60);
    final g = await t.startGesture(at);
    await t.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect('${engine.calls.single}', '(setPlaybackRate, [2.0])');
    await g.up();
    await t.pump();
    expect('${engine.calls.last}', '(setPlaybackRate, [1.0])');
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a mouse brings the overlay back', (t) async {
    create();
    await show(
      t,
      TubekitPlayer(controller: c, controls: TubekitControls.overlay),
    );
    play();
    await t.pump();
    double opacity() =>
        t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    await t.pump(const Duration(seconds: 4));
    expect(opacity(), 0);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(find.byType(TubekitPlayer)));
    await t.pump();
    expect(opacity(), 1);
    await t.pump(const Duration(seconds: 4));
    expect(opacity(), 0);
    await mouse.removePointer();
  });

  testWidgets('the keys of youtube.com', (t) async {
    create();
    await show(
      t,
      TubekitPlayer(
        controller: c,
        controls: TubekitControls.overlay,
        autofocus: true,
      ),
    );
    engine.emitProgress(const Duration(seconds: 30));
    await t.pump();
    Future<String> press(LogicalKeyboardKey k, {String? character}) async {
      engine.calls.clear();
      await t.sendKeyEvent(k, character: character);
      await t.pump();
      return '${engine.calls.firstOrNull}';
    }

    expect(await press(LogicalKeyboardKey.keyL), '(seekTo, [40.0, true])');
    expect(await press(LogicalKeyboardKey.keyJ), '(seekTo, [30.0, true])');
    expect(await press(LogicalKeyboardKey.digit7), '(seekTo, [70.0, true])');
    expect(await press(LogicalKeyboardKey.arrowDown), '(setVolume, [95])');
    expect(await press(LogicalKeyboardKey.keyC), '(captionTracks, [])');
    expect(
      await press(LogicalKeyboardKey.period, character: '>'),
      '(setPlaybackRate, [1.25])',
    );
  });

  testWidgets('volume slider', (t) async {
    create();
    await c.initialize();
    await show(t, Center(child: TubekitVolumeSlider(controller: c)));
    await t.tap(find.byType(TubekitVolumeSlider));
    await t.pump();
    expect(c.value.volume, 50);
    await c.mute();
    await t.tap(find.byType(TubekitVolumeSlider));
    await t.pump();
    expect(c.value.isMuted, isFalse);
  });

  group('scrolled away', () {
    late ScrollController scroll;
    Future<void> page(
      WidgetTester t, {
      bool float = false,
      bool resume = false,
      TubekitControls controls = TubekitControls.youtube,
    }) async {
      scroll = ScrollController();
      await show(
        t,
        ListView.builder(
          controller: scroll,
          itemCount: 50,
          itemBuilder:
              (_, i) =>
                  i == 0
                      ? TubekitPlayer(
                        controller: c,
                        floatWhenScrolledAway: float,
                        resumeWhenVisible: resume,
                        controls: controls,
                      )
                      : const SizedBox(height: 200, child: Text('row')),
        ),
      );
      play();
      await t.pump();
    }

    Finder back() => find.bySemanticsLabel('Back to the page');

    testWidgets('pauses, and resumes if asked', (t) async {
      for (final resume in [false, true]) {
        create();
        await page(t, resume: resume);
        scroll.jumpTo(600);
        await t.pump();
        expect(engine.methods, ['pauseVideo']);
        engine.emit(const EngineStateChanged(2));
        scroll.jumpTo(0);
        await t.pump();
        await t.pump();
        expect(engine.methods, ['pauseVideo', if (resume) 'playVideo']);
        await show(t, const SizedBox());
      }
    });

    testWidgets('does not resume what the viewer paused', (t) async {
      create();
      await page(t, resume: true);
      engine.emit(const EngineStateChanged(2));
      scroll.jumpTo(600);
      await t.pump();
      scroll.jumpTo(0);
      await t.pump();
      await t.pump();
      expect(engine.methods, isEmpty);
    });

    testWidgets('floats without a reload, even after a long jump', (t) async {
      create();
      await page(t, float: true, controls: TubekitControls.below);
      for (final to in [700.0, 5000.0]) {
        scroll.jumpTo(to);
        await t.pump();
        await t.pump();
        expect(back(), findsOneWidget, reason: '$to');
        expect(t.takeException(), isNull);
        engine.emitProgress(const Duration(seconds: 31));
        await t.pump();
        await t.tap(back());
        await t.pumpAndSettle();
        expect(back(), findsNothing);
        expect(scroll.offset, lessThan(450));
      }
      expect(engine.loads, hasLength(1));
      expect(engine.methods, isEmpty);
      expect(engine.isDisposed, isFalse);
    });

    testWidgets('floating can be dragged, paused and closed', (t) async {
      create();
      await page(t, float: true);
      scroll.jumpTo(5000);
      await t.pump();
      await t.pump();
      final before = t.getTopLeft(back());
      await t.drag(find.bySemanticsLabel('Pause'), const Offset(-60, -50));
      await t.pump();
      expect((t.getTopLeft(back()) - before).dx, lessThan(-20));
      await t.drag(find.bySemanticsLabel('Pause'), const Offset(-5000, -5000));
      await t.pump();
      expect(t.getTopLeft(find.bySemanticsLabel('Pause')).dx, greaterThan(0));
      await t.tap(find.bySemanticsLabel('Pause'));
      engine.emit(const EngineStateChanged(2));
      await t.pump();
      expect(back(), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Close'));
      await t.pump();
      await t.pump();
      expect(back(), findsNothing);
      scroll.jumpTo(5100);
      await t.pump();
      expect(back(), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('floating ends with another page or the page itself', (
      t,
    ) async {
      create();
      await page(t, float: true);
      scroll.jumpTo(5000);
      await t.pump();
      await t.pump();
      expect(back(), findsOneWidget);
      final context = t.element(find.text('row').first);
      unawaited(
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
      );
      await t.pumpAndSettle();
      expect(back(), findsNothing);
      expect(engine.methods, ['pauseVideo']);
      Navigator.of(context).pop();
      await t.pumpAndSettle();

      create();
      await show(t, const SizedBox());
      await page(t, float: true);
      scroll.jumpTo(5000);
      await t.pump();
      await t.pump();
      expect(back(), findsOneWidget);
      await show(t, const Text('gone'));
      await t.pump();
      expect(back(), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('does not float in the background or on web', (t) async {
      create();
      await page(t, float: true);
      scroll.jumpTo(5000);
      await t.pump();
      await t.pump();
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(engine.methods, ['pauseVideo']);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(t.takeException(), isNull);

      create(web: true);
      await show(t, const SizedBox());
      await page(t, float: true);
      scroll.jumpTo(600);
      await t.pump();
      await t.pump();
      expect(back(), findsNothing);
      expect(engine.methods, ['pauseVideo']);
    });
  });

  group('feed', () {
    late Map<String, FakePlayerEngine> engines;
    String idAt(int i) => 'video${'$i'.padLeft(6, '0')}';
    Widget feed({
      int count = 10,
      bool autoAdvance = false,
      VoidCallback? onNearEnd,
      ValueChanged<int>? onPage,
    }) => TubekitFeed(
      itemCount: count,
      autoAdvance: autoAdvance,
      onNearEnd: onNearEnd,
      onPageChanged: onPage,
      sourceAt: (i) => TubekitSource.video(idAt(i)),
      createController:
          (s) => TubekitController(
            source: s,
            options: const TubekitOptions(loop: true),
            engine: engines[s.videoId!] = FakePlayerEngine(),
            coordinator: TubekitCoordinator(),
          ),
    );
    setUp(() => engines = {});

    testWidgets('a tap pauses and plays', (t) async {
      await show(t, feed());
      engines[idAt(0)]!.emit(const EngineStateChanged(1));
      await t.pump();
      await t.tapAt(t.getCenter(find.byType(TubekitFeed)));
      expect(engines[idAt(0)]!.methods.last, 'pauseVideo');
    });

    testWidgets('moves on at the end of a video', (t) async {
      var page = 0;
      await show(t, feed(autoAdvance: true, onPage: (i) => page = i));
      // The neighbour that ends is not on screen.
      engines[idAt(1)]!
        ..emit(const EngineStateChanged(1))
        ..emit(const EngineStateChanged(0));
      await t.pumpAndSettle();
      expect(page, 0);
      engines[idAt(0)]!
        ..emit(const EngineStateChanged(1))
        ..emit(const EngineStateChanged(0));
      await t.pumpAndSettle();
      expect(page, 1);
      expect(engines[idAt(0)]!.methods.last, 'pauseVideo');
      expect(engines[idAt(1)]!.methods.last, 'playVideo');
    });

    testWidgets('asks for more once near the end', (t) async {
      var asked = 0;
      await show(t, feed(count: 6, onNearEnd: () => asked++));
      for (final expected in [0, 1, 1]) {
        await t.fling(find.byType(PageView), const Offset(0, -400), 2000);
        await t.pumpAndSettle();
        expect(asked, expected);
      }
      await show(t, feed(count: 12, onNearEnd: () => asked++));
      expect(asked, 1);
    });
  });

  testWidgets('a lazy player hands over its controller', (t) async {
    create();
    TubekitController? got;
    await show(
      t,
      TubekitLazyPlayer(
        source: c.source,
        thumbnailFileName: 'maxresdefault',
        createController: (_) => c,
        onCreated: (c) => got = c,
      ),
    );
    await t.pump();
    await t.tap(find.byType(TubekitThumbnail));
    await t.pump();
    expect(got, c);
    await show(t, const SizedBox());
  });
}
