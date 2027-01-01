# tubekit: YouTube player for Flutter

[![pub package](https://img.shields.io/pub/v/tubekit.svg)](https://pub.dev/packages/tubekit)
[![tests](https://github.com/abdulhadinaeem/tubekit/actions/workflows/test.yml/badge.svg)](https://github.com/abdulhadinaeem/tubekit/actions/workflows/test.yml)
[![license](https://img.shields.io/badge/license-BSD--3--Clause-blue.svg)](https://github.com/abdulhadinaeem/tubekit/blob/main/LICENSE)

Play YouTube videos, Shorts, live streams and playlists in your Flutter app, with
custom controls, fullscreen, captions, a Shorts-style feed and a floating
mini-player. Built on YouTube's official
[IFrame Player API](https://developers.google.com/youtube/iframe_api_reference),
with no API key needed.

![YouTube player in a Flutter app with custom controls](https://raw.githubusercontent.com/abdulhadinaeem/tubekit/main/screenshots/player.png)

| Android | iOS | macOS | Web |
|:---:|:---:|:---:|:---:|
| ✓ | ✓ | ✓ | ✓ |

## Why tubekit

- **Official player.** No video links are extracted, so it doesn't break when
  YouTube changes them.
- **Fullscreen without reloading.** The video moves to fullscreen and back and keeps
  playing, in landscape or portrait.
- **Your design.** YouTube's own controls, a bar below the video, controls over it,
  or your own widgets.
- **No endless spinner.** Typed errors, a load timeout and an automatic second
  attempt.
- **Made for lists.** Thumbnails that load a player on tap, and only one video
  playing at a time.
- **Works with any state management.** Provider, Riverpod, Bloc or plain `setState`.

## Features

| | |
|---|---|
| **Sources** | Videos, Shorts, live streams, playlists, 360° video, any YouTube link |
| **Playback** | Autoplay, mute, loop, speed, volume, start and end time, repeat a range, sleep timer, resume where the viewer stopped |
| **Controls** | Captions and speed menus, chapters, skip, next and previous, double tap to seek, hold for 2x, keyboard shortcuts |
| **Layouts** | Fullscreen, floating mini-player, Shorts-style feed, lists with thumbnails |
| **Data** | Title, author and thumbnails without an API key, watch analytics, events |
| **Quality** | Screen readers, right-to-left, translations, a fake player for your tests |

## Install the package

```sh
flutter pub add tubekit
```

Needs Flutter 3.29 or newer.

- **Android:** add `<uses-permission android:name="android.permission.INTERNET"/>`
  to `android/app/src/main/AndroidManifest.xml`. If the build asks for a newer
  Kotlin version, set Kotlin to 2.2 or newer in `android/settings.gradle.kts`, or
  add `package_info_plus: ^8.3.1` to your dependencies.
- **macOS:** add `com.apple.security.network.client` to both entitlements files.
- **iOS and web:** nothing to do.

## Play a YouTube video in Flutter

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

## Control playback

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

## Customize the controls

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

## Lists, Shorts feeds and the mini-player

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

## Questions

**Do I need a YouTube API key?** No. Playback, titles and thumbnails work without
one.

**How do I play YouTube Shorts?** Pass the Shorts link to `TubekitSource.url`, and
use `TubekitFeed` to swipe between videos.

**How do I fix YouTube error 153 in Flutter?** tubekit sends your app's id to
YouTube, which is what error 153 asks for. See
[problems and answers](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/problems.md).

**Can I hide YouTube's controls?** Yes, with `TubekitControls.below`, `.overlay` or
`.none`.

**What can't it do?** YouTube's official player does not allow choosing 720p or
1080p from code (viewers can, in YouTube's own controls), removing ads or the logo,
downloading, or playing in the background. Picture-in-picture, Windows and Linux are
not supported.

**Can I move from `youtube_player_flutter`, `youtube_player_iframe` or
`pod_player`?** Yes, the
[migration guide](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/migration.md)
lists what replaces what.

## Documentation

- [Guide](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/guide.md):
  every feature with an example
- [Problems and answers](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/problems.md):
  error 153, autoplay, slow loading, app review
- [Migration guide](https://github.com/abdulhadinaeem/tubekit/blob/main/doc/migration.md)
- [Example app](https://github.com/abdulhadinaeem/tubekit/tree/main/example)
- [Playing YouTube videos in Flutter: 6 problems and their fixes](https://medium.com/@abdulhadi4it/playing-youtube-videos-in-flutter-6-problems-i-hit-and-how-i-fixed-them-ebf36a2cd84e):
  the story behind the package
- [API reference](https://pub.dev/documentation/tubekit/latest/)

Found a bug or missing something?
[Open an issue](https://github.com/abdulhadinaeem/tubekit/issues).

Not affiliated with YouTube or Google. The screenshots show *Big Buck Bunny*,
© Blender Foundation, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
