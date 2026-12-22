# Playback (`lib/player/`)

YouFork Music adds an opt-in floating bubble in Settings → Playback. Enable Android's overlay permission to show it while YouFork Music is in the background. The condensed panel is the default and the compact layout is optional. Both use the existing audio_service session for playback state, artwork and transport controls. Drag the bubble to the dismiss target to hide it without stopping audio.

## YouPipeAudioHandler

`BaseAudioHandler with SeekHandler` wrapping one `just_audio` `AudioPlayer`. It provides background playback, the notification, lockscreen and headset controls, and Android Auto.

- **The queue lives in the handler** as `ValueNotifier<QueueState>` (songs, index, shuffle, repeat, title). audio_service's `queue`/`mediaItem` are kept in sync for the system UI. `_publish` sends `queue` to the media session only when the song list changed, not when only the index moved: radio queues only grow, and each send crosses the platform channel. The UI reads it through `queueStateProvider`, `currentSongProvider`, `playbackStateProvider` and `positionProvider`.
- **The current song plus the next one** are loaded, not the whole queue, because stream URLs expire and are resolved lazily. `_loadIndex` loads a song:
  1. If `localFile(videoId)` finds a download, play that file.
  2. Otherwise resolve the stream URL.
  3. Call `setAudioSource`, play, and preload the next song (`_syncPreloaded`).
- **Preloading the next song (gapless):** on the phone's own player, just_audio's playlist is `[current, upcoming]`. ExoPlayer buffers the upcoming song before the current one ends and moves on with no gap.
  - `_upcomingIndex()` is the next queue index, or `0` with repeat-all at the end. It's null with repeat-one, with sleep-at-end-of-song, or at the end of the queue; then nothing is preloaded and `_onCompleted` handles the end as before.
  - `_syncPreloaded()` rebuilds the second slot. It runs after every queue edit, shuffle, repeat or sleep-at-end change. The work is serialized on `_preloadOp` and guarded by `_loadGeneration`.
  - **Playlist edits go through `_edit` (fixed 2026-10-01).** Each `removeAudioSourceRange`/`addAudioSource` runs after the previous edit, and only while the same load is current and the player is settled: not loading, not idle or failed, not switching or recovering. `_loadIndex` waits for an in-flight edit (`_edits`) before `setAudioSource`.
    - **Why:** an edit that landed while a failed song was being reloaded left just_audio 0.10.6's Android player with a stale load reply. Its `sendError` throws "Reply already submitted" before clearing `prepareResult`, so every later load failed until the app restarted. Seen once in a scripted run of rapid skips, after a `Source error`.
    - **Safety net:** a retry starts with `_player.stop()`, which releases the native player, so the next load gets a fresh one even if it wedges anyway.
  - **When preloading fails** (changed 2026-10-03), it's logged in the Error log (`preload`) but never shown to the user.
    - An unavailable song is given up at once, since its music video was already tried.
    - Anything else (no signal, for example) is tried again every 20 s, at most 4 attempts in all, then a "Gave up preloading" entry is logged.
    - A song given up on isn't preloaded again while the current song plays. When it's reached, `_onCompleted` loads it fresh (`_loadNext`), and only that load reports a failure.
    - **Why:** before this, an unavailable next song was logged and re-extracted every 20 s for the whole current song (17 entries for one song).
  - `_onPlayerIndex` (on `currentIndexStream`) handles the automatic move: it publishes the new queue index, media item and SponsorBlock segments, then preloads the one after.
    - **just_audio repeats the index with every playback event** (about every 500 ms), not only when it changes. So the move is handled once per playlist entry (`_movedTo`); repeats only run `_syncPreloaded` until the song moved from is dropped.
    - **SponsorBlock loads once per video id** (`_segmentsFor`), and `SponsorBlockService` shares an in-flight request. Before, a move to a preloaded song sent the same request three times.
  - Skipping to the preloaded song (Next, SponsorBlock ending a song, tapping it in Up next) uses `seekToNext()` in place of a reload.
  - Cast and video mode don't preload; their `_loadIndex` path is unchanged.
- **Stale-load guard:** `_loadGeneration` makes sure a slow load can't override a newer choice.
- **Switching songs (fixed 2026-10-01):** resolving a new URL takes 1–3 s or more. Before this fix, nothing paused the old song during that time. It kept playing under the new song's title, with a loading spinner and a moving progress bar. If it ended first, `_onCompleted` skipped the song the user had picked.
  - Now `_loadIndex` sets `_switching` when the phone player changes to a different song (not a retry, not the preloaded shortcut). It pauses the old song at once.
  - **Until the new song is loaded,** the session reports `loading` at 0:00 (`_switchPosition`), and `playing` follows `_switchAutoplay`. Position and duration come from the new song, and the old song's positions are held back.
  - **Failed loads:** if the new song fails to load and is retried, the player still holds the old song. `_holdsOtherSong` keeps the position at `_switchPosition` (shown as buffering) until a retry loads it.
  - **Tested 2026-10-01:** Wi-Fi was turned off right after picking a new song. The old song paused at once; the UI showed the new song buffering at 0:00 while the retries ran; it played from 0:00 once the phone was back online.
  - **Play and Pause** only change `_switchAutoplay`, so they never resume the old song.
  - **Ignored while switching:** `_onCompleted`, `_onPlayerIndex` and `_onPlayerError`.
- **just_audio's position is calculated, not measured:** while `ready && playing` it is `updatePosition + elapsed × speed`. If the audio output stalls without a state change (a Bluetooth or route change, OEM audio effects), the bar keeps moving with no sound until the next native event. When a user reports "the bar moves but nothing plays", ask for the phone model, the output used, whether the equalizer and loudness are on, and the Error log.
- **Error recovery (tested 2026-09-30 by turning Wi-Fi off and on while playing):**
  - **Where errors arrive:** just_audio 0.10 reports player errors on `errorStream`, not as errors on `playbackEventStream`. The old `onError` hook never fired, so nothing recovered.
  - **Retrying:** a player error, or a failed load that can be retried, calls `_recover`. It clears **every** cached stream URL (they're bound to the phone's IP, which usually changes after a loss of signal), then reloads the song with a fresh URL from `_lastPosition`. The first retry is immediate, then after 2, 5, 10, 20 and 30 s (`_retryDelays`, about 3.5 minutes in all). After that it shows the error state ("Can't play this song").
  - **While retrying,** the session reports `buffering` and playing, so the car and notification don't look stopped. Pause cancels the retries; Play (also from the error or idle state) retries at once.
  - **Not retried:** `AGE_RESTRICTED`, `GEO_RESTRICTED`, `UNAVAILABLE` and `NO_STREAMS` (`PlayableSource.isUnavailable`) aren't retried; see "Unavailable songs" below.
  - **The retry count** resets after 20 s of playback past the recovery point.
  - **No double counting:** `_settingSource` and the pending retry timer stop one failure being handled twice (by `_loadIndex`'s catch and by `errorStream`).
  - **A preloaded next song that fails** as the player reaches it is recovered as that song, from 0:00.
- **Unavailable songs (added 2026-10-03):**
  - **Why:** YouTube blocks some "song" (ATV) uploads for anonymous clients, for example several Malayalam film songs. Every client returns `UNPLAYABLE` "This video is not available" (see streaming.md), while a video upload of the same song plays.
  - **Fallback to the video's audio:** `PlayableSource` (`lib/player/playable_source.dart`, unit-tested) resolves the stream for both `_loadIndex` and preloading.
    - When the song is unavailable, it looks up the music video (`findMusicVideo`, which is `MusicVideoFinder.find`, the same search video mode uses; see innertube.md) and plays that video's audio in Song mode.
    - The fallback is remembered per song for the session. The player's tag stays the song's id, so the queue logic is unchanged. SponsorBlock loads the video's segments.
    - One `play` (or `preload`) entry in the Error log names the video used.
  - **Neither plays:**
    - The `songUnavailable` notice shows the toast "This song isn't available".
    - The session reports `error` ("This song isn't available") and stays there while `_unplayableId` is the current song. That holds even when the player still holds the previous song, which is released with `stop()`, so Play can never resume the old song under the new title.
    - The play buttons show as **Reload**. Play in the error state forgets the song's fallback and its unavailable video, then loads it again from scratch.
    - An automatic advance stops on such a song too; it isn't skipped.
  - **The error message is cleared** (`errorMessage: null`) once the session leaves the error state. audio_service's `copyWith` keeps it otherwise, and the media session went on reporting "isn't available" while the next song played.
- **Buffer:** `AndroidLoadControl` buffers 3–5 minutes ahead instead of ExoPlayer's 50 s. That's a few MB at 160 kbps, and short losses of signal pass unnoticed.
  - **It only fills since the playback proxy (fixed 2026-10-03).** Before, googlevideo throttled the player's request and the buffer stayed about 50 s ahead (see streaming.md). Now a song is buffered within seconds, up to about 5.5 minutes ahead.
  - **Tested 2026-10-03:** seeking 49 minutes into a long track with no network failed with the proxy's 502. The retries resumed at the same position once Wi-Fi was back.
- **Swiping the app away** from recent apps stops playback, the notification and the service (`onTaskRemoved` → `stop()`). audio_service's default does nothing, so before this the music kept playing with the app gone. Reopening the app and pressing play starts the song again.
- **Completion:** repeat-one replays; otherwise the next song plays; with repeat-all at the end it wraps; otherwise it stops at 0. When the next song wasn't preloaded (for example because preloading failed), it's loaded with a fresh URL (`_loadNext`).
- **Error log:** failures (player, load, preload, radio, video, download, cast, uncaught) go to the in-memory `errorLog` (`lib/data/error_log.dart`, last 200 entries), which the hidden Error log page shows (see ui.md).
- **Shuffle works like YouTube Music:** turning it on *reorders the upcoming songs in the visible queue*. It isn't a hidden shuffle order. Turning it off doesn't restore the old order.
- **Queue edits:** `playNext`, `addToQueue`, `removeFromQueue` (the current song can't be removed) and `moveInQueue` (keeps `index` pointing at the current song; the arguments use `ReorderableListView.onReorderItem` semantics).
- **Our enum is `QueueRepeatMode`,** not `RepeatMode`, which now clashes with a Flutter widgets type.

## Radio and autoplay (`PlayerActions` in `providers.dart`)

- **Tapping a single song** plays it immediately, then adds its radio (`next` with `playlistId: RDAMVM<videoId>`, first item skipped) through a `QueueExtender`. YouTube Music does the same.
- **Topping up:** the handler calls the extender when 5 or fewer songs remain, following `next` continuations. An empty result ends the radio.
- **Other entry points:**
  - `playList(songs, index, shuffle, title)` plays albums, playlists and library lists (no extender).
  - `playEndpoint(WatchEndpoint)` plays the artist Shuffle/Mix buttons and radio cards.
- The queue `title` ("Radio", the album name…) is shown as "Playing from" in Up next.

## Extras

- **SponsorBlock:**
  - When the `skipNonMusic` setting is on, `segmentLoader` fetches the `music_offtopic` segments (`lib/data/sponsorblock.dart`). It uses the privacy-preserving hash-prefix endpoint, sending only the first 4 hex chars of sha256(videoId).
  - The position stream seeks past a segment; a segment that reaches the end counts as song completion.
  - Skips are silent: no toast.
- **Sleep timer:** `setSleepTimer(duration)` fades out over about 5 s and then pauses. `sleepAtEndOfSong()` pauses on completion instead of advancing. State is in `sleepTimer` (`sleepTimerProvider`).
- **Speed:** `setSpeed` (overrides BaseAudioHandler) with `speedProvider`.
- **Equalizer and loudness:**
  - **Attached natively, best-effort:** `AudioEffectsChannel.kt` (`youpipe/effects`) creates an `Equalizer` and a `LoudnessEnhancer` on just_audio's audio session. `handler.effects` (`lib/player/audio_effects.dart`) attaches them whenever `androidAudioSessionIdStream` changes; each `stop()` rebuilds the native player with a new session. Each effect is in its own try/catch. When the system refuses one, it's logged (`[effects]`), the sheet says the equalizer isn't available, and the song still plays.
  - **Why not just_audio's `AudioPipeline`** (changed 2026-09-30): when `new Equalizer()` failed inside just_audio's player setup, the native player was left without its equalizer. Every `load()` then failed with an NPE on `getNumberOfBands()`, so the song never played; the retries ran out and it showed "Can't play this song". Don't move the effects back into the pipeline.
  - The native side keeps the wanted settings (enabled, gains in dB by band index, loudness dB) and applies them on every attach. The sheet gets the bands (`EqInfo`: min/max dB, center Hz) from `effects.status`.
  - `AudioEffectsController` persists `eqEnabled`, `eqGains`, `loudnessDb` and `eqPreset`, and restores them at startup.
  - Presets are **gain curves over frequency** (`eqPresets`), so they fit any device's band layout.
- **History:** the app shell records each new current song in the local history when `saveHistory` is on.
- **Lyrics:**
  - `LyricsService` tries LRCLIB first (`/api/get` with the duration, then `/api/search` with ±4 s duration matching, preferring synced results). Titles are cleaned with `cleanTitle`/`cleanArtist`.
  - It falls back to YouTube Music's plain lyrics.
  - LRC is parsed by `lrc.dart`; the active line is found with a binary search (`activeLineIndex`) plus a 250 ms lead.

- **Lock screen player:** an opt-in activity over the keyguard, driven by the media session. Its Like and Repeat buttons are the custom actions `toggleLike`/`cycleRepeat` (`customAction`). See [lockscreen.md](lockscreen.md).

- **Casting (Chromecast, DLNA):** while a device is connected, `_loadIndex` loads songs on it and the transport follows it (`handler.cast`). See [cast.md](cast.md).

## Outputs and video mode

- **Outputs:** songs play on one output at a time. It's picked in `_syncOutput`:
  1. the **Cast device** while casting;
  2. otherwise the **video output** in video mode;
  3. otherwise the phone's own just_audio player.
- **Shared routing:** the Cast device and the video output are both `RemotePlayback`s on the same path.
  - `_loadIndex` loads on them.
  - `play`, `pause`, `seek`, position, completion and `playbackState` follow them.
  - Switching outputs pauses the old one and continues on the new one from the same position, keeping it playing if it was. The one exception: when casting ends, the phone is left paused, as YTM does.
- **Video mode** (the full player's Song/Video toggle, `handler.setVideoMode`, `videoModeProvider`):
  - `VideoOutput` (`lib/player/video_output.dart`) plays the song's music video (see innertube.md, "Music videos") with `video_player` (ExoPlayer).
  - While the full player shows a ready song, it pre-resolves the current video's stream metadata. Tapping Video initializes a paused ExoPlayer while the song continues. The handoff seeks to the song's position at that moment and preserves Play/Pause. Tapping Song during preparation cancels it. Changing tracks, starting Cast or stopping playback also cancels it.
  - Returning to Song can seek the still-ready phone player when it holds the same song. If Video mode advanced to another track or the audio player needs reloading, it uses the normal audio load path.
  - **Quality** (setting `videoQuality`): `auto` plays a local DASH manifest of the 360p–1080p video-only streams (it starts low and steps up) plus the audio, and ExoPlayer picks the height by bandwidth. `high` keeps only the tallest one up to 1080p. `dataSaver` plays the muxed 360p stream. When there's no HD (`NO_HD`, or the manifest fails to initialize) it falls back to 360p. See streaming.md.
  - Options: `allowBackgroundPlayback: true` (the video keeps playing as sound in the background, so the notification and lock screen player carry on) and `mixWithOthers: true` (no audio-focus fight with just_audio).
  - **Next / auto-advance** stay in video mode.
  - **Lost stream (added 2026-10-03):** when the video player fails (no signal, an expired URL), the handler recovers it like the phone's player. It uses the same `_recover` retries and delays, shows buffering meanwhile, and resumes from the last position. Pause cancels the retries.
    - Before this, the session went to the error state, and Reload restarted the video from 0:00, because a failed player reports position 0. Failed remote updates no longer overwrite the position, so casting keeps it too.
      - During active video playback, extraction errors other than `NO_HD` reach the handler's recovery path. If the initial switch fails during preparation, the song continues and the app shows the video notice.
    - **Tested 2026-10-03:** with Wi-Fi off, the video failed after about 50 s at 50:25 and kept retrying. Once Wi-Fi was back, it resumed in HD at 50:25.
  - **A song without a video** falls back to the song (`PlayerNotice.noVideo`, toast "No video for this song").
  - **A music video that can't be played** (unavailable, age- or region-restricted) also falls back to the song (`PlayerNotice.videoUnavailable`, toast "Video isn't available. Playing the song").
    - The song goes into `handler.videoUnavailable`, which dims the Video toggle for it this session; Reload clears it.
    - `VideoOutput._open` doesn't try 360p after an unavailable HD manifest.
  - **Casting** turns video mode off.
  - **Full screen:** see ui.md.
  - **SponsorBlock** loads segments for the video's own id.
  - **Downloads** don't apply: video mode always streams.
  - Planned next: song↔video position alignment (music videos often have a longer intro than the song).

## Android Auto (`auto_browser.dart`)

- The handler's `getChildren`, `playFromMediaId`, `search` and `playFromSearch` delegate to `AutoBrowser`, which `autoBrowserProvider` sets up.
- **Media ids:**
  - Browsable: `folder:home|liked|downloads|playlists|history`, `home:<n>`, `playlist:<id>`, `album:<id>`, `local:<id>`.
  - Playable: `<parentId>|<index>` plays the whole list from that index; `song:<videoId>` (search results) starts a radio.
- Manifest: `com.google.android.gms.car.application` → `res/xml/automotive_app_desc.xml`.
- **Volume:** the phone's volume keys don't change the car's volume. Android Auto sends media to the head unit at a fixed level and the car's own volume control sets the loudness (YTM and Spotify behave the same). The app only takes over the volume keys while casting.
- Covered by `test/auto_browser_test.dart`. Tested on a real car on 2026-09-30: playback, and the app in the car's launcher.
- **Sideloaded builds are hidden from the car's launcher.** Android Auto only lists apps installed from the Play Store until the user turns on **Unknown sources**: open Android Auto's settings, tap **Version** about 10 times, then go to ⋮ → **Developer settings** → **Unknown sources**. The app may also need adding with **Customize launcher**. Without this, playback still shows in the car, because Android Auto displays any active media session as "now playing". The app can't change this, so the step is in the README and the website FAQ.
