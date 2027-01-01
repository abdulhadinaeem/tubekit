# tubekit

A YouTube player for Flutter, built on YouTube's official
[IFrame Player API](https://developers.google.com/youtube/iframe_api_reference).

- **Playback:** videos, Shorts, live streams, playlists and 360° video, speed,
  volume, repeat one part, sleep timer, resume where the viewer stopped
- **Controls:** YouTube's own, a bar below the video, controls over it, or yours.
  Captions and speed menus, chapters, gestures, keyboard, screen readers
- **Fullscreen** that never reloads the video, in landscape or portrait
- **Lists and feeds:** thumbnails that load a player on tap, a Shorts-style feed,
  a floating mini-player, and only one video playing at a time
- **Typed errors**, a load timeout and an automatic second attempt, so nothing
  spins forever
- **Extras:** metadata without an API key, watch analytics, a fake player for tests
- No state management package and no Material dependency

| | Status |
|---|---|
| Web | Tested with real videos in a browser, except fullscreen |
| iOS | 0.1.0-dev.2 tested on an iPhone 11. Newer features, such as the floating player, only in automated tests |
| Android | Builds and plays on an emulator (0.1.0-dev.1), where fullscreen, resume and metadata could not be confirmed. Not tested on a phone yet |
| macOS | Should work, not tested |
| Windows, Linux | Not supported. Shows an error with a link to YouTube |

Needs Flutter 3.29 or newer.

**What no player on the official API can do:** choose 720p or 1080p from code
(viewers can, in YouTube's own controls), remove ads or the logo, download, or
play in the background. Picture-in-picture is not supported either.

## Install

```sh
flutter pub add tubekit
```

- **Android:** add `<uses-permission android:name="android.permission.INTERNET"/>`
  to `android/app/src/main/AndroidManifest.xml`. If the build asks for a newer
  Kotlin version, set Kotlin to 2.2 or newer in `android/settings.gradle.kts`, or
  add `package_info_plus: ^8.3.1` to your dependencies.
- **macOS:** add `com.apple.security.network.client` to both entitlements files.
- **iOS and web:** nothing to do.

## Start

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

Use `TubekitSource.tryParse(text)` for links typed by a user. It returns null for
anything that is not a YouTube link.

## Control it

```dart
controller.play();
controller.seekTo(const Duration(seconds: 30));
controller.setSpeed(1.5);
controller.toggleCaptions();
controller.setRepeatRange(const Duration(seconds: 10), const Duration(seconds: 20));
controller.setSleepTimer(const Duration(minutes: 30));
controller.load(TubekitSource.url(link));

controller.value;    // status, title, duration, error, ...
controller.progress; // position, updated while playing
controller.events.listen((e) {
  if (e is TubekitEnded) showNext();
});
```

Commands can be called at any time. They wait until the player is ready, and do
nothing after `dispose`.

## Choose the controls

```dart
TubekitPlayer(
  controller: controller,
  controls: TubekitControls.below,
  config: TubekitControlsConfig(
    showSkip: true,
    chapters: TubekitChapter.parse(description),
  ),
)
```

| `TubekitControls` | |
|---|---|
| `.youtube` | YouTube's own. The default |
| `.below` | A bar under the video, which stays uncovered |
| `.overlay` | On top of the video: double tap to seek, hold for 2x |
| `.none` | Your own, with the controller |

YouTube's
[terms](https://developers.google.com/youtube/terms/required-minimum-functionality)
forbid visual elements in front of the player. Check them before you publish an
app with `.overlay`.

## Lists and feeds

```dart
// A thumbnail that becomes a player when tapped.
ListView.builder(
  itemBuilder: (_, i) => TubekitLazyPlayer(source: sources[i]),
)

// Swipe between videos. At most three players exist at a time.
TubekitFeed(
  itemCount: sources.length,
  sourceAt: (i) => sources[i],
  onNearEnd: loadMore,
)

// Keeps playing in the corner when scrolled away.
TubekitPlayer(controller: controller, floatWhenScrolledAway: true)
```

## More

- [Guide](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/guide.md):
  every feature with an example
- [Problems and answers](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/problems.md):
  error 153, autoplay, black screens, app review
- [Moving from another package](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/migration.md):
  `youtube_player_flutter`, `youtube_player_iframe`, `pod_player`
- [Example app](https://github.com/abdulhadinaeem/tubekit/tree/main/example)

Not affiliated with YouTube or Google.
