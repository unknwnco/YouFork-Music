import 'dart:async';
import 'dart:math' as math;

import '../../ui/language.dart';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/account.dart';

import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../innertube/models.dart';
import '../../player/audio_handler.dart';
import '../../player/cast.dart';
import '../../providers.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/ytm_theme.dart';
import '../../ui/widgets/cast_button.dart';
import '../../ui/widgets/collection_header.dart';
import '../../ui/widgets/item_menu.dart';
import '../../ui/widgets/thumbnail.dart';
import 'queue_sheet.dart';
import 'video_fullscreen.dart';

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

/// The full-screen "Now playing" view.
class PlayerScreen extends ConsumerWidget {
  const PlayerScreen({super.key, required this.song, required this.onCollapse});

  final SongItem song;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final video = ref.watch(videoModeProvider);
    return ArtworkTint(
      url: song.thumbnails.best(120),
      builder: (context, tint) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tint, Color.lerp(tint, YtmColors.background, 0.75)!],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final landscape = bounds.maxWidth >= 540 && bounds.maxWidth > bounds.maxHeight;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.keyboard_arrow_down, size: 30),
                          tooltip: context.ym('Collapse player'),
                          onPressed: onCollapse,
                        ),
                        // Balances the Cast button so the toggle stays centred.
                        if (ref.watch(castStatusProvider).state != CastState.none) const SizedBox(width: 48),
                        const Spacer(),
                        _SongVideoToggle(song: song),
                        const Spacer(),
                        const CastButton(),
                        IconButton(
                          icon: const Icon(Icons.more_vert),
                          tooltip: context.ym('More options'),
                          onPressed: () => showItemMenu(context, ref, song, inPlayer: true),
                        ),
                      ],
                    ),
                  ),
                  const CastingLabel(),
                  Expanded(
                    child: landscape
                        ? _LandscapePlayer(song: song, video: video)
                        : _PortraitPlayer(song: song, video: video),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PortraitPlayer extends StatelessWidget {
  const _PortraitPlayer({required this.song, required this.video});

  final SongItem song;
  final bool video;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // Keep the original vertical spacing when the content fits. On a short screen or with
      // large text, let the whole panel scroll instead of pushing its controls off-screen.
      final naturalHeight = video
          ? (bounds.maxWidth - 32) * 9 / 16
          : math.min(bounds.maxWidth - 48, MediaQuery.sizeOf(context).height * 0.42);
      return CustomScrollView(
        primary: false,
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              children: [
                const Spacer(),
                SizedBox(
                  height: math.max(0, math.min(naturalHeight, bounds.maxHeight * 0.58)),
                  child: _PlayerArtwork(song: song, video: video),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      _TrackHeading(song: song),
                      const SizedBox(height: 16),
                      _TrackActions(song: song),
                      const SizedBox(height: 12),
                      SeekBar(song: song),
                      const _Controls(),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const QueueTabsBar(),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _LandscapePlayer extends StatelessWidget {
  const _LandscapePlayer({required this.song, required this.video});

  final SongItem song;
  final bool video;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1120),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
        child: Row(
          children: [
            Expanded(
              flex: video ? 6 : 5,
              child: _PlayerArtwork(song: song, video: video),
            ),
            const SizedBox(width: 24),
            Expanded(
              flex: 5,
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final showActions = bounds.maxHeight >= 216;
                        return SingleChildScrollView(
                          primary: false,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: bounds.maxHeight),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _TrackHeading(song: song, roomy: showActions),
                                if (showActions) ...[const SizedBox(height: 10), _TrackActions(song: song)],
                                const SizedBox(height: 4),
                                SeekBar(song: song, compact: true),
                                const _Controls(compact: true),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const QueueTabsBar(compact: true),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PlayerArtwork extends StatelessWidget {
  const _PlayerArtwork({required this.song, required this.video});

  final SongItem song;
  final bool video;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final aspectRatio = video ? 16 / 9 : 1.0;
      final width = math.min(bounds.maxWidth, bounds.maxHeight * aspectRatio);
      if (width <= 0) return const SizedBox.shrink();
      return Center(
        child: video
            ? _VideoView(song: song, width: width)
            : _SwipeArtwork(key: ValueKey(song.videoId), song: song, width: width),
      );
    },
  );
}

class _SwipeArtwork extends ConsumerStatefulWidget {
  const _SwipeArtwork({super.key, required this.song, required this.width});

  final SongItem song;
  final double width;

  @override
  ConsumerState<_SwipeArtwork> createState() => _SwipeArtworkState();
}

class _SwipeArtworkState extends ConsumerState<_SwipeArtwork> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController.unbounded(vsync: this);
  bool _settling = false;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  Future<void> _settle(double target, {int? index, QueueState? queue}) async {
    if (_settling) return;
    _settling = true;
    try {
      await _slide.animateTo(target, duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic).orCancel;
      if (index != null && mounted) {
        final handler = ref.read(audioHandlerProvider);
        final current = handler.queueState.value;
        if (identical(current, queue)) await handler.skipToQueueItem(index);
      }
    } on TickerCanceled {
      // The player closed or switched songs before the animation finished.
    } finally {
      if (mounted) {
        _slide.value = 0;
        _settling = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(queueStateProvider).value ?? const QueueState();
    final next = queue.index + 1 < queue.songs.length
        ? queue.index + 1
        : queue.repeat == QueueRepeatMode.all && queue.songs.length > 1
        ? 0
        : null;
    final previous = queue.index > 0 ? queue.index - 1 : null;
    Widget cover(SongItem song) => YtImage(thumbnails: song.thumbnails, size: widget.width, radius: 8);
    final currentCover = Hero(
      tag: 'player-art',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: cover(widget.song),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (details) {
        if (_settling || queue.current?.videoId != widget.song.videoId) return;
        _slide.value = (_slide.value + details.delta.dx / widget.width).clamp(
              next == null ? 0.0 : -1.0,
              previous == null ? 0.0 : 1.0,
        );
      },
      onHorizontalDragCancel: () => unawaited(_settle(0)),
      onHorizontalDragEnd: (details) {
        final offset = _slide.value;
        final velocity = details.primaryVelocity ?? 0;
        final commit = offset.abs() >= 0.25 || (offset.abs() >= 0.05 && velocity * offset.sign >= 650);
        final index = commit ? (offset > 0 ? previous : next) : null;
        unawaited(_settle(index == null ? 0 : offset.sign, index: index, queue: queue));
      },
      child: AnimatedBuilder(
        animation: _slide,
        child: currentCover,
        builder: (context, child) {
          final offset = _slide.value;
          if (offset == 0) return child!;
          final neighbor = offset > 0 ? previous : next;
          return ClipRect(
            child: Stack(
              children: [
                if (neighbor != null)
                  Transform.translate(
                    offset: Offset((offset - offset.sign) * widget.width, 0),
                    child: cover(queue.songs[neighbor]),
                  ),
                Transform.translate(offset: Offset(offset * widget.width, 0), child: child),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TrackHeading extends ConsumerWidget {
  const _TrackHeading({required this.song, this.roomy = false});

  final SongItem song;
  final bool roomy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final artistStyle = text.bodyLarge?.copyWith(color: YtmColors.textSecondary);
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            song.title,
            maxLines: roomy ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: roomy ? text.headlineSmall : text.titleLarge,
          ),
          const SizedBox(height: 2),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < song.artists.length; i++) ...[
                  if (i > 0) Text(', ', style: artistStyle),
                  InkWell(
                    onTap: song.artists[i].id == null ? null : () => openArtist(context, ref, song.artists[i].id!),
                    child: Text(song.artists[i].name, style: artistStyle),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackActions extends ConsumerWidget {
  const _TrackActions({required this.song});

  final SongItem song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liked = ref.watch(isLikedProvider(song.videoId)).value ?? false;
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _Pill(
              icon: liked ? Icons.thumb_up : Icons.thumb_up_outlined,
              label: liked ? 'Liked' : 'Like',
              onTap: () => ref.read(accountActionsProvider).setLiked(song, !liked),
            ),
            _Pill(
              icon: Icons.playlist_add,
              label: context.ym('Save'),
              onTap: () => showSaveToPlaylist(context, ref, [song]),
            ),
            _Pill(
              icon: Icons.share_outlined,
              label: context.ym('Share'),
              onTap: () => SharePlus.instance.share(ShareParams(text: shareUrl(song))),
            ),
            if (song.album != null)
              _Pill(
                icon: Icons.album_outlined,
                label: context.ym('Album'),
                onTap: () => openAlbum(context, ref, song.album!.id),
              ),
          ],
        ),
      ),
    );
  }
}

/// Song / Video, as in YouTube Music. Video is offered when the song has a music video that plays
/// and nothing is being cast (docs/playback.md).
class _SongVideoToggle extends ConsumerWidget {
  const _SongVideoToggle({required this.song});

  final SongItem song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.read(audioHandlerProvider);
    final videoMode = ref.watch(videoModeProvider);
    final casting = ref.watch(castStatusProvider).connected;
    final videoId = ref.watch(musicVideoProvider(song.videoId)).value;
    final videoUnavailable = ref.watch(videoUnavailableProvider).contains(song.videoId);
    final phoneReady = ref.watch(
      playbackStateProvider.select((state) => state.value?.processingState == AudioProcessingState.ready),
    );
    final canVideo = videoMode || (videoId != null && !casting && !videoUnavailable);
    if (videoId != null && canVideo && !videoMode && phoneReady) {
      ref.listen(videoWarmupProvider(videoId), (_, _) {});
    }

    Widget seg(String label, {required bool selected, required bool enabled, required VoidCallback onTap}) => InkWell(
      onTap: enabled && !selected ? onTap : null,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0x33FFFFFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: selected
                ? YtmColors.textPrimary
                : enabled
                ? YtmColors.textSecondary
                : YtmColors.textSecondary.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(20)),
      child: ValueListenableBuilder<bool>(
        valueListenable: handler.videoPreparing,
        builder: (context, preparing, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            seg(
              context.ym('Song'),
              selected: !videoMode && !preparing,
              enabled: true,
              onTap: () => handler.setVideoMode(false),
            ),
            if (preparing)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 27, vertical: 7),
                child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              seg(context.ym('Video'), selected: videoMode, enabled: canVideo, onTap: () => handler.setVideoMode(true)),
          ],
        ),
      ),
    );
  }
}

/// The music video in place of the artwork (16:9), with the artwork and a spinner until it's ready.
/// Tapping it shows the full screen button for a few seconds (it also shows when a video starts).
class _VideoView extends ConsumerStatefulWidget {
  const _VideoView({required this.song, required this.width});

  final SongItem song;
  final double width;

  @override
  ConsumerState<_VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends ConsumerState<_VideoView> {
  bool _overlay = false;
  Timer? _hide;
  VideoPlayerController? _shownFor;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _showOverlay() {
    _hide?.cancel();
    setState(() => _overlay = true);
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _overlay = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = width * 9 / 16;
    return ValueListenableBuilder(
      valueListenable: ref.watch(videoOutputProvider).controller,
      builder: (context, controller, _) {
        final ready = controller != null && controller.value.isInitialized;
        if (ready && !identical(controller, _shownFor)) {
          _shownFor = controller;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showOverlay();
          });
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: width,
            height: height,
            child: ColoredBox(
              color: Colors.black,
              child: !ready
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Opacity(
                          opacity: 0.35,
                          child: YtImage(thumbnails: widget.song.thumbnails, size: width),
                        ),
                        const Center(child: CircularProgressIndicator()),
                      ],
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _overlay ? setState(() => _overlay = false) : _showOverlay(),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Center(
                            child: AspectRatio(
                              aspectRatio: controller.value.aspectRatio,
                              child: VideoPlayer(controller),
                            ),
                          ),
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: IgnorePointer(
                              ignoring: !_overlay,
                              child: AnimatedOpacity(
                                opacity: _overlay ? 1 : 0,
                                duration: const Duration(milliseconds: 200),
                                child: IconButton(
                                  icon: const Icon(Icons.fullscreen, size: 28),
                                  tooltip: context.ym('Full screen'),
                                  style: IconButton.styleFrom(backgroundColor: const Color(0x66000000)),
                                  onPressed: () {
                                    setState(() => _overlay = false);
                                    openVideoFullscreen(context);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Material(
      color: const Color(0x1AFFFFFF),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The player's seek bar with elapsed and total time; also used by the full-screen video.
class SeekBar extends ConsumerStatefulWidget {
  const SeekBar({super.key, required this.song, this.compact = false});

  final SongItem song;
  final bool compact;

  @override
  ConsumerState<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<SeekBar> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final handler = ref.read(audioHandlerProvider);
    final pos = ref.watch(positionProvider).value ?? Duration.zero;
    final total = handler.duration ?? widget.song.duration ?? Duration.zero;
    final max = total.inMilliseconds.toDouble();
    final value = (_dragValue ?? pos.inMilliseconds.toDouble()).clamp(0.0, max <= 0 ? 1.0 : max);
    final style = Theme.of(context).textTheme.bodySmall;
    final elapsed = Text(formatDuration(Duration(milliseconds: value.round())), style: style);
    final duration = Text(formatDuration(total), style: style);
    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(trackHeight: 3),
      child: Slider(
        value: value,
        max: max <= 0 ? 1 : max,
        padding: EdgeInsets.zero,
        onChanged: max <= 0 ? null : (v) => setState(() => _dragValue = v),
        onChangeEnd: (v) {
          handler.seek(Duration(milliseconds: v.round()));
          setState(() => _dragValue = null);
        },
      ),
    );
    if (widget.compact) {
      return Row(
        children: [
          elapsed,
          const SizedBox(width: 10),
          Expanded(child: slider),
          const SizedBox(width: 10),
          duration,
        ],
      );
    }
    return Column(
      children: [
        slider,
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [elapsed, duration]),
      ],
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.read(audioHandlerProvider);
    final queue = ref.watch(queueStateProvider).value ?? const QueueState();
    final state = ref.watch(playbackStateProvider).value;
    final playing = state?.playing ?? false;
    final busy =
        state?.processingState == AudioProcessingState.loading ||
        state?.processingState == AudioProcessingState.buffering;
    // After a failure Play reloads the song, so it shows as Reload.
    final failed = state?.processingState == AudioProcessingState.error;
    final playSize = compact ? 58.0 : 76.0;
    final skipSize = compact ? 32.0 : 40.0;
    final secondaryStyle = compact ? IconButton.styleFrom(padding: EdgeInsets.zero) : null;
    Widget fit(Widget button) => compact ? Expanded(child: button) : button;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        fit(
          IconButton(
            style: secondaryStyle,
            icon: Icon(Icons.shuffle, color: queue.shuffle ? YtmColors.textPrimary : YtmColors.textSecondary),
            onPressed: handler.toggleShuffle,
          ),
        ),
        fit(
          IconButton(
            style: secondaryStyle,
            iconSize: skipSize,
            icon: const Icon(Icons.skip_previous),
            onPressed: handler.skipToPrevious,
          ),
        ),
        SizedBox(
          width: playSize,
          height: playSize,
          child: FilledButton(
            onPressed: playing ? handler.pause : handler.play,
            style: FilledButton.styleFrom(
              backgroundColor: YtmColors.textPrimary,
              foregroundColor: Colors.black,
              shape: const CircleBorder(),
              padding: EdgeInsets.zero,
            ),
            child: busy
                ? const SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator(color: Colors.black, strokeWidth: 3),
                  )
                : Icon(
                    failed
                        ? Icons.refresh
                        : playing
                        ? Icons.pause
                        : Icons.play_arrow,
                    size: compact ? 36 : 44,
                  ),
          ),
        ),
        fit(
          IconButton(
            style: secondaryStyle,
            iconSize: skipSize,
            icon: const Icon(Icons.skip_next),
            onPressed: handler.skipToNext,
          ),
        ),
        fit(
          IconButton(
            style: secondaryStyle,
            icon: Icon(
              queue.repeat == QueueRepeatMode.one ? Icons.repeat_one : Icons.repeat,
              color: queue.repeat == QueueRepeatMode.off ? YtmColors.textSecondary : YtmColors.textPrimary,
            ),
            onPressed: handler.cycleRepeat,
          ),
        ),
      ],
    );
  }
}
