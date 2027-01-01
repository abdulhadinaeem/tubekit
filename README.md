# tubekit

A YouTube player for Flutter, built on YouTube's official
[IFrame Player API](https://developers.google.com/youtube/iframe_api_reference).

> **Preview.** Not ready for production, and the API may change. Tested with
> Flutter 3.29 on web, an iPhone 11 and an Android emulator. macOS, Android
> phones and browser fullscreen are not tested yet. On a slow emulator, playback
> stalled during quick fullscreen changes; this is being looked into.

- Fullscreen that never reloads the video
- YouTube's own controls, a bar below the video, controls over it, or none
- Lists and Shorts-style feeds in which only one video plays
- Typed errors with a load timeout, so nothing spins forever
- Resume position, captions, playlists, 360° video, watch analytics
- No state management package, no Material dependency
- Flutter 3.29 or newer

**What no player on the official API can do:** choose 720p or 1080p from code
(viewers can, with YouTube's own controls), remove ads or the logo, download, or
play in the background.

## Start

```yaml
dependencies:
  tubekit: ^0.1.0-dev.2
```

Android needs the internet permission in release builds, and macOS needs the
`com.apple.security.network.client` entitlement.

If an Android build asks for a newer Kotlin version, as it does in projects made
with Flutter 3.29, either update Kotlin in `android/settings.gradle.kts` to 2.2
or newer, or add `package_info_plus: ^8.3.1` to your dependencies.

```dart
class _PageState extends State<Page> {
  final controller = TubekitController(
    source: TubekitSource.url('https://youtu.be/M7lc1UVf-VE'),
    options: const TubekitOptions(autoPlay: true, mute: true),
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TubekitPlayer(controller: controller);
}
```

## Control it

```dart
controller.play();
controller.seekTo(const Duration(seconds: 30));
controller.setSpeed(1.5);
controller.setCaptions('en'); // null hides them
controller.load(TubekitSource.url(link));

controller.value;    // status, title, duration, error, ...
controller.progress; // position, updated while playing
controller.events.listen((e) {
  if (e is TubekitEnded) showNext();
});
```

Commands can be called at any time. They wait until the player is ready and do
nothing after `dispose`.

## Controls

| `TubekitControls` | |
|---|---|
| `.youtube` | YouTube's own. The default |
| `.below` | A bar under the video. Themeable, and leaves the video uncovered |
| `.overlay` | On top of the video, with double tap to seek |
| `.none` | Your own, with the controller |

YouTube's
[terms](https://developers.google.com/youtube/terms/required-minimum-functionality)
forbid visual elements in front of the player. Check them before you publish an
app with `.overlay`.

## Fullscreen

Flutter can't tell which orientations your app allows. If you limit them, pass
them so they are set again afterwards:

```dart
TubekitPlayer(
  controller: controller,
  orientationsAfterFullscreen: const [DeviceOrientation.portraitUp],
)
```

## Lists and feeds

```dart
// A thumbnail that becomes a player when tapped.
ListView.builder(
  itemBuilder: (_, i) => TubekitLazyPlayer(source: sources[i]),
)

// Swipe between videos. At most three players exist at a time.
TubekitFeed(itemCount: sources.length, sourceAt: (i) => sources[i])
```

## Errors

```dart
TubekitPlayer(
  controller: controller,
  errorBuilder: (context, error, retry) => switch (error.type) {
    TubekitErrorType.network => OfflineMessage(onRetry: retry),
    _ => Text(controller.value.error.toString()),
  },
)
```

`embeddingDisabled` means the owner doesn't allow the video in other apps.
YouTube often reports it for videos that don't exist, too.

`identityMissing` (code 153) means YouTube could not tell which app is asking.
tubekit sends your application id; set `TubekitOptions.appId` to change it.

## Resume

Implement `TubekitResumeStore` with the storage you use, and pass it as
`resumeStore`. `MemoryResumeStore` lasts until the app closes.

## Tests

```dart
import 'package:tubekit/testing.dart';

final engine = FakePlayerEngine();
final controller = TubekitController(source: source, engine: engine);
engine.emit(const EngineErrorCode(150));
```

Not affiliated with YouTube or Google.
