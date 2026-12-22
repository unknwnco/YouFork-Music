import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../data/error_log.dart';
import '../data/playback_proxy.dart';
import '../data/stream_resolver.dart';
import 'cast.dart';

/// The song has no music video to show.
class NoVideoException implements Exception {
  const NoVideoException(this.videoId);

  final String videoId;

  @override
  String toString() => 'NoVideoException($videoId)';
}

class PreparedVideo {
  const PreparedVideo(this.id, this.controller, this._manifestFile);

  final String id;
  final VideoPlayerController controller;
  final File? _manifestFile;

  Future<void> dispose() async {
    try {
      await controller.dispose();
    } finally {
      await _deleteManifest(_manifestFile);
    }
  }
}

Future<void> _deleteManifest(File? file) async {
  if (file == null) return;
  try {
    if (await file.exists()) await file.delete();
    await file.parent.delete();
  } on FileSystemException catch (e) {
    debugPrint('YouPipe: failed to remove the temporary video manifest: $e');
  }
}

/// Video mode's output (docs/playback.md): plays the song's music video with `video_player`
/// (ExoPlayer) on the full player, as the audio handler's active output. In HD it plays a local DASH
/// manifest that joins the video-only streams with the audio (docs/streaming.md); in data saver mode,
/// or when there's no HD, it plays YouTube's muxed 360p stream.
///
/// Both play through the loopback proxy (docs/streaming.md), so the video is fetched over the same
/// address family (IPv4/IPv6) as its extraction after a bot check.
///
/// It keeps playing (as sound) in the background, so the notification and the lock screen player
/// carry on through the handler.
class VideoOutput implements RemotePlayback {
  VideoOutput({required this.findVideo, required this.resolve, required this.quality});

  /// The music video for a song in the queue, or null when there's none.
  final Future<String?> Function(MediaItem song) findVideo;

  /// The preferred stream for the selected quality.
  final Future<VideoStreamInfo> Function(String videoId, VideoQuality quality) resolve;

  /// The video quality setting.
  final VideoQuality Function() quality;

  /// The player for the full player's video area; null until a video is ready.
  final controller = ValueNotifier<VideoPlayerController?>(null);

  /// The id of the video being played (for SponsorBlock).
  String? currentVideoId;

  final _status = ValueNotifier(const CastStatus(state: CastState.connected));
  final _player = StreamController<RemotePlayer>.broadcast();
  PreparedVideo? _active;
  String? _key;
  int _loads = 0;

  @override
  ValueListenable<CastStatus> get status => _status;

  @override
  Stream<RemotePlayer> get player => _player.stream;

  @override
  Future<String?> load({
    required MediaItem item,
    String? localPath,
    Duration position = Duration.zero,
    bool autoplay = true,
    PreparedVideo? prepared,
  }) async {
    final key = 'video:${++_loads}';
    _key = key;
    final video = prepared ?? await prepare(item, isCurrent: () => _key == key);
    if (video == null) return key;
    final c = video.controller;
    var published = false;
    try {
      if (_key == key && position > Duration.zero) await c.seekTo(position);
      if (_key != key) return key;
      final old = _active;
      _active = video;
      currentVideoId = video.id;
      published = true;
      controller.value = c;
      unawaited(old?.dispose());
      c.addListener(() => _emit(c, key));
      if (autoplay) await c.play();
      return key;
    } finally {
      // Once published, release() or a later load owns the controller.
      if (!published) await video.dispose();
    }
  }

  /// Starts a paused player without taking over the audio output.
  Future<PreparedVideo?> prepare(MediaItem item, {required bool Function() isCurrent}) async {
    final id = await findVideo(item);
    if (!isCurrent()) return null;
    if (id == null) throw NoVideoException(item.id);
    final stream = await resolve(id, quality());
    if (!isCurrent()) return null;
    var candidate = stream;
    if (stream.manifest != null) {
      try {
        return await _open(id, stream, isCurrent);
      } catch (e) {
        if (!isCurrent()) return null;
        errorLog.add('video', 'No HD, using 360p: $e', detail: id);
        candidate = await resolve(id, VideoQuality.dataSaver);
      }
    }
    return _open(id, candidate, isCurrent);
  }

  Future<PreparedVideo?> _open(String id, VideoStreamInfo stream, bool Function() isCurrent) async {
    if (!isCurrent()) return null;
    final mpd = stream.manifest;
    File? file;
    PreparedVideo? video;
    var ready = false;
    try {
      if (mpd != null) {
        final dir = await (await getTemporaryDirectory()).createTemp('youfork-video-');
        file = File('${dir.path}/stream.mpd');
        await file.writeAsString(await _relayedManifest(mpd));
      }
      final uri = file == null ? await _relayed(stream.url) : file.uri;
      if (!isCurrent()) return null;
      final c = VideoPlayerController.networkUrl(
        uri,
        formatHint: mpd == null ? null : VideoFormat.dash,
        httpHeaders: {'User-Agent': stream.userAgent},
        videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true, mixWithOthers: true),
      );
      video = PreparedVideo(id, c, file);
      await c.initialize();
      ready = isCurrent();
      return ready ? video : null;
    } finally {
      if (!ready) {
        if (video != null) {
          await video.dispose();
        } else {
          await _deleteManifest(file);
        }
      }
    }
  }

  /// The muxed stream through the loopback proxy; straight from googlevideo if the proxy can't start.
  Future<Uri> _relayed(String url) async {
    try {
      return await PlaybackProxy.uri(url, mimeType: 'video/mp4');
    } catch (e) {
      errorLog.add('video', 'Playback proxy unavailable: $e');
      return Uri.parse(url);
    }
  }

  /// Register loopback URLs for this load, or use the original manifest if the proxy can't start.
  Future<String> _relayedManifest(String mpd) async {
    try {
      return await PlaybackProxy.relayManifest(mpd);
    } catch (e) {
      errorLog.add('video', 'Playback proxy unavailable: $e');
      return mpd;
    }
  }

  /// Send the initial state after the audio handler has registered this load's key.
  void publishState() {
    final c = controller.value;
    final key = _key;
    if (c != null && key != null) _emit(c, key);
  }

  void _emit(VideoPlayerController c, String key) {
    if (_key != key) return;
    final v = c.value;
    final RemoteState state;
    String? reason;
    if (v.hasError) {
      state = RemoteState.idle;
      reason = 'error';
    } else if (v.isCompleted) {
      state = RemoteState.idle;
      reason = 'finished';
    } else if (v.isBuffering) {
      state = RemoteState.buffering;
    } else {
      state = v.isPlaying ? RemoteState.playing : RemoteState.paused;
    }
    _player.add(
      RemotePlayer(
        state: state,
        idleReason: reason,
        position: v.position,
        duration: v.duration > Duration.zero ? v.duration : null,
        url: key,
      ),
    );
  }

  @override
  Future<void> play() async => controller.value?.play();

  @override
  Future<void> pause() async => controller.value?.pause();

  @override
  Future<void> seek(Duration position) async => controller.value?.seekTo(position);

  @override
  Future<void> setVolume(double volume) async => controller.value?.setVolume(volume);

  /// Leaving video mode: stop and free the player.
  Future<void> release() async {
    _key = null;
    currentVideoId = null;
    final old = _active;
    _active = null;
    controller.value = null;
    await old?.dispose();
  }
}
