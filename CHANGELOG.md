## 0.1.0

First stable release.

- Play YouTube videos, Shorts, live streams, playlists and 360° video.
- Control bar, overlay or your own controls, with captions, speed, chapters,
  gestures and keyboard shortcuts.
- Fullscreen, floating mini-player, Shorts-style feed, lists and playlists.
- Resume, sleep timer, repeat a range, watch analytics and typed errors.
- pub.dev now lists Android, iOS and macOS next to web.

## 0.1.0-dev.3

Fixed:

- YouTube playlists (`TubekitSource.playlist`) never loaded.
- A player that YouTube refuses to create is now an error at once.

Changed:

- **Breaking:** `TubekitControlBar` takes a `TubekitControlsConfig` instead of
  `speeds` and `showFullscreen`.
- The speed button opens a list of speeds instead of stepping through them.
- `TubekitPlaylist` skips videos that can't be played. Turn it off with
  `skipUnplayable: false`.
- In a `TubekitFeed` without controls, a tap pauses. Turn it off with
  `tapToPause: false`.

New:

- Controls: captions and speed menus, skip, next and previous buttons, chapters on
  the seek bar, the time while dragging, hold for 2x, mouse hover, a volume slider,
  your own buttons and the keyboard shortcuts of youtube.com.
- Floating mini-player (`floatWhenScrolledAway`) on Android, iOS and macOS, and
  `resumeWhenVisible`.
- Controller: repeat a range, sleep timer, `waitUntilReady`, `goToLive`,
  `shareUrl`, `toggleCaptions`, `changeVolumeBy`, `availableSpeeds`, playlist
  details, and the caption language and quality in `value`.
- Options: `speed`, `volume`, `showAnnotations` and any other player `parameters`.
- Playlists: `shuffle`, `insert` and `current`. Feeds: `autoAdvance` and
  `onNearEnd`. Thumbnails fall back when a size does not exist.
- `TubekitChapter.parse` reads chapters from a description.
- A clear error on Windows and Linux.
- A full guide, answers to common problems, and migration tables.

## 0.1.0-dev.2

- **Changed:** players use `www.youtube.com` by default. With
  `youtube-nocookie.com` the first video after installing an app could take very
  long or never load on iOS. Set `privacyEnhanced: true` to keep using it.
- A load that hangs is tried once more by itself. The default `loadTimeout` is now
  40 seconds.

## 0.1.0-dev.1

- First preview: player, controls, fullscreen, lists, feeds, playlists, resume,
  captions, typed errors and watch analytics.
