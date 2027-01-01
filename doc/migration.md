# Moving from another package

Names of other packages differ between their versions. Check yours.

## youtube_player_flutter

| youtube_player_flutter | tubekit |
|---|---|
| `YoutubePlayer.convertUrlToId(url)` | `TubekitSource.tryParse(url)` |
| `YoutubePlayerController(initialVideoId: id)` | `TubekitController(source: TubekitSource.video(id))` |
| `YoutubePlayerFlags(autoPlay, mute, loop)` | `TubekitOptions(autoPlay, mute, loop)` |
| `YoutubePlayerFlags(startAt, endAt)` | `TubekitSource.video(id, startAt: ..., endAt: ...)` |
| `YoutubePlayerFlags(enableCaption, captionLanguage)` | `TubekitOptions(captionLanguage: ...)` |
| `YoutubePlayerBuilder` | Not needed |
| `onReady` | `await controller.waitUntilReady()` |
| `onEnded` | `controller.events`, `TubekitEnded` |
| `controller.value.position` | `controller.progress.value.position` |
| `controller.load(id)` | `controller.load(TubekitSource.video(id))` |
| `controller.cue(id)` | `controller.load(source, autoPlay: false)` |
| `controller.setPlaybackRate(r)` | `controller.setSpeed(r)` |
| `controller.toggleFullScreenMode()` | `controller.toggleFullscreen()` |
| `bottomActions`, `topActions` | `TubekitControlsConfig(leading, trailing)` |

## youtube_player_iframe

| youtube_player_iframe | tubekit |
|---|---|
| `YoutubePlayerController.fromVideoId(videoId: id)` | `TubekitController(source: TubekitSource.video(id))` |
| `YoutubePlayerParams(mute, loop)` | `TubekitOptions(mute, loop)` |
| `YoutubePlayerParams(showControls: false)` | `TubekitPlayer(controls: TubekitControls.none)` |
| `YoutubePlayerScaffold` | Not needed |
| `controller.loadVideoById(videoId: id)` | `controller.load(TubekitSource.video(id))` |
| `controller.playVideo()`, `pauseVideo()` | `controller.play()`, `pause()` |
| `controller.videoStateStream` | `controller.progress` |
| `controller.close()` | `controller.dispose()` |

## pod_player

| pod_player | tubekit |
|---|---|
| `PlayVideoFrom.youtube(url)` | `TubekitSource.url(url)` |
| `PodPlayerController(...)..initialise()` | `TubekitController(source: ...)` |
| `PodVideoPlayer(controller: c)` | `TubekitPlayer(controller: c)` |
| `PodPlayerConfig(autoPlay, isLooping)` | `TubekitOptions(autoPlay, loop)` |
| `videoQualityPriority` | Not possible with the official player |
| `controller.videoSeekTo(d)` | `controller.seekTo(d)` |
| `controller.enableFullScreen()` | `controller.enterFullscreen()` |

pod_player reads the video files directly, which YouTube's terms do not allow.
tubekit uses the official player, so YouTube's logo and ads are shown, and Vimeo or
other files are not supported.
