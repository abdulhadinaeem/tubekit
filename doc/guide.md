# Guide

- [Sources](#sources)
- [Options](#options)
- [State and events](#state-and-events)
- [Commands](#commands)
- [Captions](#captions)
- [Controls](#controls)
- [Your own controls](#your-own-controls)
- [Fullscreen](#fullscreen)
- [Visibility and the mini-player](#visibility-and-the-mini-player)
- [Lists](#lists)
- [Feeds](#feeds)
- [Playlists](#playlists)
- [Resume](#resume)
- [Metadata and thumbnails](#metadata-and-thumbnails)
- [Chapters](#chapters)
- [Errors](#errors)
- [Analytics](#analytics)
- [Translation and accessibility](#translation-and-accessibility)
- [Tests](#tests)

## Sources

```dart
TubekitSource.video('M7lc1UVf-VE', startAt: const Duration(seconds: 30));
TubekitSource.playlist('PL...');
TubekitSource.url(link);      // throws a FormatException for anything else
TubekitSource.tryParse(text); // returns null instead
```

Links may be watch, `youtu.be`, Shorts, live, embed or music links, with `t=`,
`start=` and `end=`. A link with a video and a playlist gives the video.

## Options

`TubekitOptions` is fixed once the player is created.

| Option | Default | |
|---|---|---|
| `autoPlay` | `false` | Starts once more than half of the player is visible |
| `mute` | `false` | Browsers usually allow autoplay only when muted |
| `loop` | `false` | Starts again at the end |
| `speed`, `volume` | `1`, `100` | To start with |
| `captionLanguage` | | Shows captions from the start, such as `en` |
| `interfaceLanguage` | | The language of YouTube's own controls |
| `privacyEnhanced` | `false` | Uses `youtube-nocookie.com`. The first video can load much more slowly |
| `showAnnotations` | `true` | |
| `loadTimeout` | 40 s | Halfway, the player is loaded again once |
| `progressInterval` | 250 ms | How often the position updates |
| `appId` | your app's id | How the app identifies itself to YouTube |
| `parameters` | | Any other [player parameter](https://developers.google.com/youtube/player_parameters#Parameters) |
| `onLinkTap` | | Handles links tapped in the player |

## State and events

`TubekitController` is a `ValueListenable<TubekitValue>`, so it works with
`ValueListenableBuilder`, Provider, Riverpod, Bloc or plain `setState`.

```dart
ValueListenableBuilder(
  valueListenable: controller,
  builder: (_, v, __) => Text('${v.title} (${v.status.name})'),
)
```

The position is separate, as it changes several times a second:

```dart
ValueListenableBuilder(
  valueListenable: controller.progress,
  builder: (_, p, __) => LinearProgressIndicator(value: p.fraction),
)
```

`controller.events` reports `TubekitReady`, `TubekitPlaying`, `TubekitPaused`,
`TubekitEnded`, `TubekitVideoChanged`, `TubekitFullscreenChanged`,
`TubekitAutoplayBlocked` and `TubekitFailed`.

`await controller.waitUntilReady()` gives true when the player is ready, or false
when it failed.

## Commands

| | |
|---|---|
| Playback | `play`, `pause`, `togglePlay`, `stop`, `seekTo`, `seekBy`, `goToLive` |
| Loading | `load`, `retry` |
| Speed | `setSpeed`, `availableSpeeds` |
| Sound | `mute`, `unmute`, `setVolume`, `changeVolumeBy` |
| Repeat and sleep | `setRepeatRange`, `clearRepeatRange`, `setSleepTimer` |
| YouTube playlists | `nextVideo`, `previousVideo`, `playVideoAt`, `setShuffle`, `playlistVideoIds`, `playlistIndex` |
| 360° | `sphericalView`, `setSphericalView` |
| Sharing | `shareUrl`, `openInYoutube` |
| Anything else | `callIframeApi('functionName', [arguments])` |

iOS ignores the volume: only the hardware buttons change it there. Muting works.

Starting one player pauses the others. To let players play together, give each its
own `TubekitCoordinator()`. `TubekitCoordinator.instance.pauseActive()` pauses
whatever plays, for example before your app plays a sound.

## Captions

```dart
final tracks = await controller.captionTracks(); // once the video has started
await controller.setCaptions(tracks.first.languageCode);
await controller.setCaptions(null); // off
await controller.toggleCaptions();
await controller.setCaptionSize(2); // -1 to 3
controller.value.captionLanguage;   // null when off
```

YouTube does not document its captions functions, so they may change.

## Controls

`TubekitControlsConfig` sets up `.below` and `.overlay`:

```dart
TubekitControlsConfig(
  speeds: const [1, 1.5, 2],   // empty hides the button
  showCaptions: true,
  showMute: true,
  showTime: true,
  showFullscreen: true,
  showSkip: true,              // buttons that skip by skipStep
  skipStep: const Duration(seconds: 15),
  hideAfter: const Duration(seconds: 3),
  holdSpeed: 2,                // while a finger is held on the video
  chapters: chapters,
  playlist: playlist,          // adds next and previous
  trailing: [MyShareButton()],
)
```

Buttons that do not fit are left out. The speed and captions menus replace the
bar, so they never cover the video.

Colours and sizes:

```dart
TubekitPlayer(
  controller: controller,
  controls: TubekitControls.below,
  borderRadius: BorderRadius.circular(16),
  theme: const TubekitTheme(accent: Colors.blue, background: Colors.black87),
)
```

Keyboard, with `.below`, `.overlay` and `.none`: space or K plays, arrow left and
right or J and L seek, arrow up and down change the volume, 0 to 9 jump, M mutes,
C shows captions, < and > change the speed, F toggles fullscreen, Escape leaves it.
Set `autofocus: true` to use them without a click first.

## Your own controls

Use `TubekitControls.none` and place widgets around the player. The parts are
available on their own too: `TubekitControlBar`, `TubekitSeekBar` and
`TubekitVolumeSlider`.

```dart
Column(
  children: [
    TubekitPlayer(controller: controller, controls: TubekitControls.none),
    TubekitSeekBar(controller: controller),
    ValueListenableBuilder(
      valueListenable: controller,
      builder: (_, v, __) => IconButton(
        icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
        onPressed: controller.togglePlay,
      ),
    ),
  ],
)
```

## Fullscreen

`controller.enterFullscreen()`, `exitFullscreen()` and `toggleFullscreen()`. The
back button leaves it. Videos with an `aspectRatio` below 1 stay in portrait.

Flutter can't tell which orientations your app allows. If you limit them, pass
them so that they are set again afterwards:

```dart
TubekitPlayer(
  controller: controller,
  orientationsAfterFullscreen: const [DeviceOrientation.portraitUp],
)
```

Browsers allow fullscreen only right after a tap or key press.

## Visibility and the mini-player

A playing video pauses when it is scrolled away, covered by another page, or the
app goes to the background. YouTube does not allow playback that can't be seen.

```dart
TubekitPlayer(
  controller: controller,
  resumeWhenVisible: true,     // goes on when it is back
  floatWhenScrolledAway: true, // or keeps playing in the corner
)
```

The floating player can be dragged, paused, closed, and sent back to its place. It
works inside a scrollable, on Android, iOS and macOS. On web the video pauses, as
moving the player would reload it.

## Lists

Every player is a WebView, so don't put many on a page. `TubekitLazyPlayer` shows
a thumbnail and creates the player when tapped:

```dart
TubekitLazyPlayer(
  source: source,
  thumbnailFileName: 'maxresdefault', // falls back when it does not exist
  onCreated: (controller) => current = controller,
)
```

## Feeds

```dart
TubekitFeed(
  itemCount: sources.length,
  sourceAt: (i) => sources[i],
  onNearEnd: loadMore,   // when three pages are left
  autoAdvance: true,     // next page at the end of a video
  tapToPause: true,
  pageBuilder: (context, i, player, controller) => Column(
    children: [Expanded(child: player), Text(titles[i])],
  ),
)
```

The page on screen plays. Only it and its neighbours have a player.

## Playlists

For a playlist made on YouTube use `TubekitSource.playlist`. For your own list:

```dart
final playlist = TubekitPlaylist(
  controller: controller, // its source should be the first item
  items: sources,
  repeat: true,
);
playlist.next();
playlist.jumpTo(3);
playlist.shuffle();
playlist.add(source);
playlist.move(0, 2);
playlist.dispose();
```

It is a `ChangeNotifier`. It goes on when a video ends (`autoAdvance`) and skips
videos that were removed or can't be embedded (`skipUnplayable`).

## Resume

Implement `TubekitResumeStore` with the storage you use. With
`shared_preferences`:

```dart
class PrefsResumeStore implements TubekitResumeStore {
  PrefsResumeStore(this.prefs);
  final SharedPreferences prefs;

  @override
  Future<Duration?> read(String videoId) async {
    final seconds = prefs.getInt('resume_$videoId');
    return seconds == null ? null : Duration(seconds: seconds);
  }

  @override
  Future<void> write(String videoId, Duration position) =>
      prefs.setInt('resume_$videoId', position.inSeconds);

  @override
  Future<void> remove(String videoId) => prefs.remove('resume_$videoId');
}
```

Pass it as `resumeStore` to the controller. `MemoryResumeStore` lasts until the app
closes. A video is forgotten once 95% is watched.

## Metadata and thumbnails

```dart
final m = await TubekitMetadata.fetch(videoId); // null if it can't be embedded
m?.title;
m?.author;
m?.aspectRatio; // below 1 for vertical videos

TubekitMetadata.thumbnailOf(videoId, name: 'maxresdefault');
```

This needs no API key. Search, view counts and descriptions need the
[YouTube Data API](https://developers.google.com/youtube/v3).

## Chapters

```dart
final chapters = TubekitChapter.parse(description);
TubekitChapter.at(chapters, controller.progress.value.position)?.title;
```

The player does not give the description. Get it from your backend or the Data
API. Pass the chapters to `TubekitControlsConfig` to mark them on the seek bar.

## Errors

```dart
TubekitPlayer(
  controller: controller,
  errorBuilder: (context, error, retry) => switch (error.type) {
    TubekitErrorType.network => OfflineMessage(onRetry: retry),
    _ => Text(const TubekitLabels().errorText(error)),
  },
)
```

| Type | Meaning | `canRetry` |
|---|---|---|
| `network` | The player could not be downloaded | yes |
| `timeout` | The player was not ready in time | yes |
| `html5` | The WebView or browser could not play it | yes |
| `embeddingDisabled` | The owner does not allow embedding. Often also given for videos that don't exist | no |
| `notFound` | Removed or private | no |
| `invalidRequest` | A wrong id or parameter | no |
| `identityMissing` | Code 153. See [problems](problems.md#error-153) | no |
| `unsupportedPlatform` | Windows or Linux | no |
| `unknown` | Anything else, with its `code` | yes |

## Analytics

```dart
final tracker = TubekitWatchTracker(
  controller,
  onStarted: (r) => log('started', r.videoId),
  onMilestone: (r, percent) => log('$percent%', r.videoId),
  onFinished: (r) => log('watched', r.watched),
);
// Before the controller:
tracker.dispose();
```

`watched` leaves out what was skipped. Nothing is sent anywhere by tubekit.

## Translation and accessibility

Every text is in `TubekitLabels`:

```dart
TubekitPlayer(
  controller: controller,
  labels: TubekitLabels(
    play: 'Abspielen',
    pause: 'Pause',
    errorText: (e) => 'Das Video kann nicht abgespielt werden.',
  ),
)
```

Buttons are at least 44 by 44, work with the keyboard and are announced by screen
readers. Right-to-left layouts are supported.

## Tests

```dart
import 'package:tubekit/testing.dart';

final engine = FakePlayerEngine();
final controller = TubekitController(source: source, engine: engine);

await tester.pumpWidget(MaterialApp(home: TubekitPlayer(controller: controller)));
engine.emit(const EngineStateChanged(1)); // playing
engine.emitProgress(const Duration(seconds: 30));
engine.emit(const EngineErrorCode(150));
expect(engine.methods, ['playVideo']);
```
