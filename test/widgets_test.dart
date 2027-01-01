import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubekit/testing.dart';
import 'package:tubekit/tubekit.dart';

const id = 'M7lc1UVf-VE';

void main() {
  late FakePlayerEngine engine;
  late TubekitController c;

  void create([TubekitOptions options = const TubekitOptions()]) {
    engine = FakePlayerEngine();
    c = TubekitController(
      source: TubekitSource.video(id),
      options: options,
      coordinator: TubekitCoordinator(),
      engine: engine,
    );
    addTearDown(c.dispose);
  }

  setUp(create);

  Future<void> show(WidgetTester t, Widget child) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await t.pump();
  }

  void play([int seconds = 30]) {
    engine
      ..emit(const EngineStateChanged(1))
      ..emitProgress(Duration(seconds: seconds));
  }

  testWidgets('creates the player with the right controls', (t) async {
    await show(t, TubekitPlayer(controller: c));
    expect(engine.loads.single.playerVars['controls'], 1);
    expect(engine.loads.single.interactive, isTrue);
    create();
    await show(
      t,
      TubekitPlayer(controller: c, controls: TubekitControls.overlay),
    );
    expect(engine.loads.single.playerVars['controls'], 0);
    expect(engine.loads.single.interactive, isFalse);
  });

  testWidgets('fullscreen moves the player and restores the page', (t) async {
    final system = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (m) async {
        if (m.method.contains('SystemUIMode') ||
            m.method.contains('Orientations')) {
          system.add('${m.arguments}');
        }
        return null;
      },
    );
    await show(t, TubekitPlayer(controller: c));
    play();
    await t.pump();
    for (var i = 0; i < 50; i++) {
      await c.enterFullscreen();
      await t.pump();
      await t.pump();
      expect(c.value.isFullscreen, isTrue);
      await c.exitFullscreen();
      await t.pump();
      await t.pump();
      expect(c.value.isFullscreen, isFalse);
    }
    expect(engine.loads, hasLength(1));
    expect(engine.methods, isNot(contains('pauseVideo')));
    expect(system.take(4), [
      'SystemUiMode.immersiveSticky',
      '[DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]',
      'SystemUiMode.edgeToEdge',
      '[]',
    ]);
    expect(t.takeException(), isNull);
  });

  testWidgets('the back button leaves fullscreen only', (t) async {
    await show(t, TubekitPlayer(controller: c));
    await c.enterFullscreen();
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(c.value.isFullscreen, isFalse);
    expect(find.byType(TubekitPlayer), findsOneWidget);
  });

  testWidgets('removing the player closes fullscreen', (t) async {
    await show(t, TubekitPlayer(controller: c));
    await c.enterFullscreen();
    await t.pumpAndSettle();
    await show(t, const Text('other'));
    await t.pumpAndSettle();
    expect(find.text('other'), findsOneWidget);
    expect(c.value.isFullscreen, isFalse);
  });

  testWidgets('pauses when scrolled away, not before', (t) async {
    final scroll = ScrollController();
    await show(
      t,
      ListView(
        controller: scroll,
        // ignore: deprecated_member_use
        cacheExtent: 5000,
        children: [TubekitPlayer(controller: c), const SizedBox(height: 3000)],
      ),
    );
    play();
    await t.pump();
    scroll.jumpTo(100);
    await t.pump();
    expect(engine.methods, isEmpty);
    scroll.jumpTo(2000);
    await t.pump();
    expect(engine.methods, ['pauseVideo']);
  });

  testWidgets('pauses under another page but not under a dialog', (t) async {
    await show(t, TubekitPlayer(controller: c));
    play();
    await t.pump();
    final context = t.element(find.byType(TubekitPlayer));
    unawaited(
      showDialog<void>(context: context, builder: (_) => const Text('hi')),
    );
    await t.pumpAndSettle();
    expect(engine.methods, isEmpty);
    expect(engine.interactive, isFalse);
    Navigator.of(context).pop();
    await t.pumpAndSettle();
    expect(engine.interactive, isTrue);
    unawaited(
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
    );
    await t.pumpAndSettle();
    expect(engine.methods, ['pauseVideo']);
  });

  testWidgets('pauses in the background', (t) async {
    await show(t, TubekitPlayer(controller: c));
    play();
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(engine.methods, isEmpty);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(engine.methods, ['pauseVideo']);
    t.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('autoplays once visible', (t) async {
    create(const TubekitOptions(autoPlay: true));
    final scroll = ScrollController();
    await show(
      t,
      ListView(
        controller: scroll,
        // ignore: deprecated_member_use
        cacheExtent: 5000,
        children: [
          const SizedBox(height: 1500),
          TubekitPlayer(controller: c),
          const SizedBox(height: 1500),
        ],
      ),
    );
    await t.pump();
    expect(engine.methods, isEmpty);
    scroll.jumpTo(1400);
    await t.pump();
    await t.pump();
    expect(engine.methods, ['playVideo']);
  });

  testWidgets('shows errors and retries', (t) async {
    await show(t, TubekitPlayer(controller: c));
    engine.emit(const EngineErrorCode(150));
    await t.pump();
    expect(
      find.text('This video is not available in this app.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Watch on YouTube'), findsOneWidget);
    engine.emit(const EngineLoadFailed('offline'));
    await t.pump();
    await t.tap(find.text('Try again'));
    await t.pump();
    expect(engine.loads, hasLength(2));
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('bar below: play, speed, mute, seek', (t) async {
    await show(
      t,
      Center(
        child: SizedBox(
          width: 500,
          child: TubekitPlayer(controller: c, controls: TubekitControls.below),
        ),
      ),
    );
    engine.emitProgress(const Duration(seconds: 65));
    await t.pump();
    expect(find.text('1:05 / 1:40'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Play'));
    await t.tap(find.bySemanticsLabel('Playback speed, 1x'));
    await t.pump();
    expect(find.byType(TubekitSeekBar), findsNothing);
    await t.tap(find.text('1.25x'));
    await t.pump();
    await t.tap(find.bySemanticsLabel('Mute'));
    await t.pump();
    expect(find.bySemanticsLabel('Unmute'), findsOneWidget);
    expect(engine.methods, ['playVideo', 'setPlaybackRate', 'mute']);
    expect(engine.calls[1].$2, [1.25]);
    await t.tap(find.byType(TubekitSeekBar));
    expect(engine.calls.last.$1, 'seekTo');
    expect(engine.calls.last.$2.first, closeTo(50, 1));
  });

  testWidgets('dragging seeks once, at the end', (t) async {
    await show(t, Center(child: TubekitControlBar(controller: c)));
    await c.initialize();
    engine.emitProgress(Duration.zero);
    await t.pump();
    final g = await t.startGesture(t.getCenter(find.byType(TubekitSeekBar)));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(20, 0));
      await t.pump();
    }
    expect(engine.calls, isEmpty);
    await g.up();
    await t.pump();
    expect(engine.methods, ['seekTo']);
  });

  testWidgets('overlay hides while playing, and double tap seeks', (t) async {
    create(); // Inside the test, so that its timers use the fake clock.
    await show(
      t,
      TubekitPlayer(controller: c, controls: TubekitControls.overlay),
    );
    play();
    await t.pump();
    double opacity() =>
        t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    expect(opacity(), 1);
    await t.pump(const Duration(seconds: 4));
    expect(opacity(), 0);
    final box = t.getRect(find.byType(TubekitPlayer));
    final right = box.topRight + const Offset(-60, 60);
    await t.tapAt(right);
    await t.pump(const Duration(milliseconds: 100));
    await t.tapAt(right);
    await t.pump(const Duration(milliseconds: 500));
    expect(engine.calls.last, isA<(String, List<Object?>)>());
    expect(engine.calls.last.$1, 'seekTo');
    expect(engine.calls.last.$2.first, 40.0);
    engine.emit(const EngineStateChanged(2));
    await t.pump();
    expect(opacity(), 1);
  });

  testWidgets('keyboard shortcuts', (t) async {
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
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(engine.methods, ['playVideo', 'seekTo', 'mute']);
  });

  testWidgets('controls fit narrow and right-to-left layouts', (t) async {
    await show(
      t,
      Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: SizedBox(
            width: 200,
            child: TubekitPlayer(
              controller: c,
              controls: TubekitControls.below,
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    engine.emit(const EngineLoadFailed('x'));
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('a lazy player starts on tap', (t) async {
    await show(
      t,
      TubekitLazyPlayer(
        source: TubekitSource.video(id),
        createController: (_) => c,
      ),
    );
    expect(engine.loads, isEmpty);
    await t.tap(find.byType(TubekitThumbnail));
    await t.pump();
    await t.pump();
    expect(engine.loads, hasLength(1));
    expect(engine.methods, ['playVideo']);
    await show(t, const SizedBox());
    expect(engine.isDisposed, isTrue);
  });

  testWidgets('a feed of 100 keeps three players and plays one', (t) async {
    final engines = <String, FakePlayerEngine>{};
    final coordinator = TubekitCoordinator();
    var most = 0;
    int live() => engines.values.where((e) => !e.isDisposed).length;
    String idAt(int i) => 'video${'$i'.padLeft(6, '0')}';
    await show(
      t,
      TubekitFeed(
        itemCount: 100,
        sourceAt: (i) => TubekitSource.video(idAt(i)),
        createController:
            (s) => TubekitController(
              source: s,
              coordinator: coordinator,
              engine: engines[s.videoId!] = FakePlayerEngine(),
            ),
      ),
    );
    expect(engines[idAt(0)]!.methods, ['playVideo']);
    for (var i = 1; i < 100; i++) {
      await t.fling(find.byType(PageView), const Offset(0, -400), 2000);
      await t.pumpAndSettle();
      if (live() > most) most = live();
      expect(coordinator.active!.source.videoId, idAt(i));
      expect(engines[idAt(i)]!.methods.last, 'playVideo');
    }
    expect(most, 3);
    expect(engines[idAt(98)]!.methods.last, 'pauseVideo');
    expect(engines[idAt(50)]!.isDisposed, isTrue);
  });
}
