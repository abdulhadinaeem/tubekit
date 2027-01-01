# Problems and answers

## Error 153

YouTube wants to know which app plays the video. tubekit sends your application
id, so this should not happen. If it does, set `TubekitOptions.appId` to your
application id, such as `com.example.app`. On web the browser sends the address of
your page; a `Referrer-Policy: no-referrer` header prevents that.

## "This video is not available in this app"

The owner turned off embedding, or the video does not exist. YouTube gives the
same code (150) for both. Nothing in the app can change it; the default message
offers to open YouTube.

## Autoplay does not start

- Browsers only start muted videos by themselves. Set `mute: true`, or listen for
  `TubekitAutoplayBlocked` and ask for a tap.
- More than half of the player must be visible.

## The first video is slow

The first video after installing the app downloads YouTube's player. With
`privacyEnhanced: true` we measured about 13 seconds on an iPhone 11, and about 4
without it. Show something meanwhile:

```dart
TubekitPlayer(
  controller: controller,
  loadingBuilder: (_) => TubekitThumbnail(videoId: videoId),
)
```

## Playback stops when I leave the page or the app

YouTube's terms do not allow background playback. See
[visibility](guide.md#visibility-and-the-mini-player).

## Choosing the quality

The official player decides by itself, and ignores requests from code.
`controller.value.quality` tells what it chose. Viewers can choose in YouTube's own
controls.

## The player flickers or restarts in a list

Keep the controller in a `State` or above it, not in `build`. Use
`TubekitLazyPlayer` for more than a few videos.

## The app rotates after fullscreen

Pass `orientationsAfterFullscreen`. See [fullscreen](guide.md#fullscreen).

## The Android build asks for a newer Kotlin

`package_info_plus` 9 needs Kotlin 2.2. Update it in `android/settings.gradle.kts`,
or add `package_info_plus: ^8.3.1` to your dependencies.

## App review

tubekit uses only the official player. Your app still has to follow the
[required functionality](https://developers.google.com/youtube/terms/required-minimum-functionality):
don't cover the player, keep it at least 200 by 200, and don't play what can't be
seen.
