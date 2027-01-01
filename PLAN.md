# Plan: `tubekit`, a YouTube player package for Flutter

Status: approved 2026-12-31. Phases 0-4 are written and unit tested; section 11 has
the results on real players.

## 1. Goal

One package that gives a Flutter developer everything YouTube officially lets an
embedded player do, plus the app-side features they otherwise build themselves:
fullscreen, feeds, playlists, resume, thumbnails, error handling and analytics.

**Success means:**
- A video plays in under 10 lines of code, with no extra native setup in the common case.
- Every failure reaches the developer as a typed error. There is no endless spinner.
- Entering and leaving fullscreen never reloads the video.
- A feed of 100 videos never has more than the configured number of live players.
- It runs on Flutter 3.29 (your current version) as well as current stable.

## 2. Name

**Chosen: `tubekit`.** Repository: https://github.com/abdulhadinaeem/tubekit

It was free on pub.dev on 2026-12-31. A name is only reserved once something is
published. `flutter_yt_player`, `yt_player` and `yt_player_kit` are taken.

YouTube's [branding guidelines](https://developers.google.com/youtube/terms/branding-guidelines)
say not to use "YouTube", or a variant such as "YT", in an application's name.
`tubekit` contains neither, though "tube" is still an association with the brand.
No trademark search was done. We stay findable through the description ("YouTube
player for Flutter...") and the `youtube`, `video` and `player` topics.

## 3. What "full control" can mean

The [IFrame API](https://developers.google.com/youtube/iframe_api_reference) sets
the ceiling. This is what we can and can't promise:

| Capability | Possible? | How |
|---|---|---|
| Play, pause, stop, seek, volume, mute | Yes | API. On iOS, volume is limited to hardware buttons |
| Speed, playlists, loop, shuffle | Yes | API |
| Start and end time, captions, 360° view | Yes | API and player parameters |
| Own controls, theming, gestures | Yes, with a policy caveat | `controls=0` plus Flutter widgets (section 6) |
| Choose 720p/1080p from code | **No** | The API reference has no quality setter. Users can still use YouTube's own menu |
| Remove ads, logo or title | **No** | Prohibited by YouTube |
| Download or offline playback | **No** | Prohibited without YouTube's written approval |
| Background or audio-only playback | **No** | Prohibited by the developer policies |

**Extraction (what pod_player does) is not in this plan.** It would allow quality
selection and a fully native UI, but it relies on private endpoints, breaks
repeatedly (403s, rate limits, "sign in"), and one developer reported a
[Play Store rejection](https://github.com/Hexer10/youtube_explode_dart/issues/384).
The engine interface in section 5 is public, so a separate package could add
another engine without changing this one.

## 4. Gaps found in existing packages

Taken from the trackers of `youtube_player_flutter` (YPF), `pod_player` (POD) and
`omni_video_player` (OMNI). These come mostly from issue titles and activity, not
from reproducing each bug. Some may already be fixed, particularly in YPF 11.
We reproduce each one, or write a test for it, when we reach its phase.

| # | Problem | Evidence | Our answer |
|---|---|---|---|
| 1 | Errors 15, 152 and 153: "video unavailable" | YPF #1125, #1112, #1124 | Send app identity (Referer and origin) by default |
| 2 | Endless loading, controller never ready | YPF #169, #970, #1178 | Load timeout, typed error, `retry()` |
| 3 | "Controller is not ready" | YPF #120 | Queue commands until ready |
| 4 | Crash or "add after close" on dispose | YPF #864, #781, #782 | One lifecycle state machine; calls after dispose are safe |
| 5 | Error 150, owner blocked embedding | YPF #1118, #1149 | Typed error and an "Open in YouTube" fallback |
| 6 | Video IDs containing `-` break | YPF #981, #1060 | Own URL parser with a large test table |
| 7 | Live and Shorts URLs not recognised | YPF #789, POD #253, #210 | Same parser |
| 8 | Fullscreen restarts or stops the video | YPF #340, #507 | Move the same WebView; never recreate it |
| 9 | Fullscreen rotates the whole app or loses system bars | YPF #1071, #892, OMNI #75 | Save and restore orientation and system UI |
| 10 | No portrait fullscreen for vertical video | YPF #973, POD #157, #60 | Fullscreen follows the aspect ratio |
| 11 | Several videos play at once in a feed | POD #258, #34, YPF #904 | Playback coordinator: one active player |
| 12 | Slow start and heavy lists | OMNI #37, #48, POD #9 | Tap-to-load thumbnail, preconnect, player pool |
| 13 | Rounded corners don't clip the player | YPF #1169, #1191 | `borderRadius` option |
| 14 | Can't scroll a page over the player on web | YPF #434, #887 | Pointer interception control |
| 15 | Dialogs over the player don't get taps on web | YPF #338 | Same |
| 16 | Muted autoplay starts with sound | YPF #840, OMNI #73 | Pass mute before load; report blocked autoplay |
| 17 | Looping one video does nothing | YPF #1176 | Set `playlist=videoId` automatically |
| 18 | Captions on/off is unreliable | YPF #1174, #964 | Captions API with tests on real devices |
| 19 | Title only known after play | YPF #984, POD #221 | Metadata lookup through oEmbed |
| 20 | No "ended" callback, resume or start position | POD #63, #118, #128 | Event stream and `ResumeStore` |
| 21 | Hard-coded English labels | POD #172 | All strings replaceable |
| 22 | Keyboard needs a click first on web | YPF #1033 | Focus and shortcut handling |
| 23 | Forced dependencies (GetX) cause errors | POD #250, #168, #28 | No state-management dependency |
| 24 | iOS audio conflicts with other players | YPF #1058, #852 | Investigate; may be a WebKit limit |

**Where we stand out.** `youtube_player` 4 and `youtube_player_flutter` 11 already
solve several of these. They need Flutter 3.50+ and, on iOS, Swift Package Manager.
Our advantages would be **older Flutter support, feeds and Shorts, typed errors
with recovery, resume, metadata and analytics**. Matching their basics alone isn't
a good enough reason for a new package.

## 5. Architecture

```
TubekitPlayer (widget)      TubekitFeed / Thumbnail / controls
          \                      /
           TubekitController  <-- PlaybackCoordinator (one active player)
                    |
              PlayerEngine (public interface)
               /              \
   WebViewEngine            WebEngine
 (Android, iOS, macOS)   (dart:js_interop)
        webview_flutter       YT.Player
```

**Decisions**
- **`webview_flutter` rather than our own native code.** The Flutter team maintains
  it and it covers Android, iOS and macOS. We avoid native build problems such as
  YPF #1192 (black screen in App Store builds). The cost is asynchronous calls and
  less low-level control. The interface lets us replace it later.
- **State is a `ValueListenable<TubekitValue>`** plus an event stream. It works
  with Provider, Riverpod, Bloc or `setState`, and we depend on none of them.
- **Separate position updates** from other state, so a progress tick doesn't rebuild
  the whole player.
- **Controls use `package:flutter/widgets.dart` only**, with no Material dependency.
- **One package**, using conditional imports for web.
- **One message format** between Dart and JavaScript, with the origin and message
  shape checked (OMNI #24 reports unrelated window messages being picked up).

**Dependencies:** `webview_flutter` and its Android and WebKit packages, `web`,
`http` (metadata), `url_launcher` (open in YouTube).

**Minimum Flutter:** 3.29. `webview_flutter` 4.13.0 allows 3.27+, so this should
resolve; Phase 0 confirms it.

The API is in the README. Errors are a `TubekitError` with a `type`, YouTube's code
and `canRetry`.

## 6. Features

**Core**
- Sources: video ID, any YouTube URL (watch, short link, Shorts, live, embed, music), playlist
- All controls listed as possible in section 3, plus ready, state, position and buffered values
- Typed errors, load timeout, retry, "Open in YouTube"
- Privacy mode (`youtube-nocookie.com`), interface and caption language

**Player UI**
- Four control modes: YouTube's own, below the video, overlay, none
- Theme, replaceable labels, screen-reader support, right-to-left layout
- Double-tap seek, seek bar with buffered range, speed menu, live badge
- Fullscreen in landscape and portrait, with back-button handling and safe areas

**App features**
- Thumbnail that creates the player only when tapped
- `TubekitFeed` for lists and Shorts-style vertical paging
- Pause when scrolled away, covered by another route, or the app goes to background
- Playlist controller: next, previous, reorder, autoplay next
- Resume position through a `ResumeStore` you can back with any storage
- Metadata without an API key: title, author, thumbnail
- Watch analytics: started, 25/50/75/100%, watch time, completed

**Later, if the spike shows it works:** picture-in-picture, mini-player,
Windows and Linux.

**Policy defaults.** YouTube's
[required functionality](https://developers.google.com/youtube/terms/required-minimum-functionality)
drives these:
- YouTube's own controls are the default. The rules forbid overlays in front of the
  player, so `.overlay()` is opt-in and its docs say so. `.below()` is the custom
  option that avoids covering the video.
- Autoplay waits until more than half the player is visible, one player at a time.
- Debug warning when the player is smaller than 200 x 200.

## 7. Phases

Each phase ends with something that runs, and with its tests passing.

| Phase | Work | Done when |
|---|---|---|
| **0. Risk check** | Throwaway app: identity header, fullscreen without reload, muted autoplay, captions, picture-in-picture | Each is confirmed or dropped on an Android device, an iPhone release build and Chrome |
| **1. Core** | Package setup, URL parser, engine interface, WebView engine, controller, errors | Plays on Android and iOS; gaps 1-7 and 16-17 tested |
| **2. Web and macOS** | `js_interop` engine, pointer handling, keyboard | Same example runs on Chrome (JS and Wasm) and macOS; gaps 14, 15 and 22 |
| **3. UI and fullscreen** | Control modes, theme, gestures, fullscreen, clipping | Gaps 8-10, 13, 18 and 21; 50 fullscreen toggles without a reload |
| **4. App features** | Thumbnail, coordinator, feed, playlist, resume, metadata, analytics | Gaps 11, 12, 19 and 20; 100-item feed stays within the player limit |
| **5. Release** | README, example app, migration guides from pod_player and YPF, CI | Clean `dart pub publish --dry-run`, then **you** approve publishing 0.1.0 |

Version 1.0.0 comes after real apps have used it and the API has settled.

## 8. Testing

- **Unit:** URL parser table, message decoding, lifecycle, resume, analytics
- **Widget:** a `FakePlayerEngine`, shipped publicly so users can test their apps too
- **Integration:** real playback on Android, iOS and Chrome. Kept separate from the
  main CI run, because it depends on YouTube and the network
- **Release builds:** iPhone and Android release builds each phase, since several
  reported bugs appear only there
- **Versions:** Flutter 3.29 and current stable

## 9. Risks

| Risk | Response |
|---|---|
| YouTube changes the embedded player | Only use documented API; small bridge; weekly automated playback check |
| WebViews are heavy in lists | Thumbnails first, limited live players |
| Wide Flutter version range causes conflicts | Test both ends in CI; raise the minimum if it costs too much |
| `youtube_player_flutter` is already strong | Focus on the differences in section 4 |
| Developers expect 1080p selection | State the limit clearly at the top of the README |

## 10. Decisions made

1. **Name:** `tubekit`.
2. **Engine:** official IFrame player only.

Assumed unless you say otherwise: BSD-3-Clause licence, and Vimeo and other video
sources out of scope.

## 11. Results

| Finding | What we did |
|---|---|
| YouTube answers error 153 when the app doesn't identify itself | The application id is sent by default |
| A missing video gives error 150, not 100 | Documented; the message fits both |
| `setPlaybackQuality` exists but changed nothing | Not offered |
| Setting an empty caption track didn't visibly report "off" | Captions are switched off by unloading them; confirmed by eye on web |
| `package_info_plus` 9 needs Kotlin 2.2, newer than Flutter 3.29 projects have | README has the fix |
| On an iPhone 11, the first load after installing typically took 13 s with `youtube-nocookie.com` and 4 s with `www.youtube.com`; both sometimes hang | The standard address is the default, and a hanging load is tried once more |
| Creating a player with an empty `videoId` throws "Invalid video id", so playlists never loaded until dev.3 | The id is left out; the test player now throws too |
| Positions slip back slightly while buffering | The watch tracker doesn't count them twice |

**Changed from the plan:** menus replace the control bar, so they never cover the
video. The floating player is not on web, where moving the player reloads it. Loading is not limited by a pool of players: feeds keep one player per page
nearby, and lists create a player on tap.

**Not built:** picture-in-picture, Windows and Linux.
