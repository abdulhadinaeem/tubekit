## 0.1.0-dev.2

- **Changed:** players use `www.youtube.com` by default. With
  `youtube-nocookie.com` the first video after installing an app could take very
  long or never load on iOS. Set `privacyEnhanced: true` to keep using it.
- A load that hangs is tried once more by itself. The default `loadTimeout` is now
  40 seconds.

## 0.1.0-dev.1

- First preview: player, controls, fullscreen, lists, feeds, playlists, resume,
  captions, typed errors and watch analytics.
- Tested on web and on an Android emulator. iOS and macOS are not tested yet.
