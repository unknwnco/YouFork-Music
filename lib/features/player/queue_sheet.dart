import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/language.dart';

import 'lyrics_view.dart';

import '../../player/audio_handler.dart';
import '../../providers.dart';
import '../../ui/theme/ytm_theme.dart';
import '../../ui/widgets/item_menu.dart';
import '../../ui/widgets/shelves.dart';
import '../../ui/widgets/states.dart';
import '../../ui/widgets/thumbnail.dart';

const _tabs = ['Up next', 'Lyrics', 'Related'];

/// The UP NEXT | LYRICS | RELATED strip at the bottom of the full player.
class QueueTabsBar extends StatefulWidget {
  const QueueTabsBar({super.key, this.compact = false});

  final bool compact;

  @override
  State<QueueTabsBar> createState() => _QueueTabsBarState();
}

class _QueueTabsBarState extends State<QueueTabsBar> {
  double _dragDistance = 0;

  @override
  Widget build(BuildContext context) {
    void openQueue() => showQueueSheet(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final (i, label) in _tabs.indexed)
              Expanded(
                child: InkWell(
                  onTap: () => showQueueSheet(context, initialTab: i),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: widget.compact ? 10 : 14),
                    child: Text(
                      context.ym(label).toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: widget.compact ? 1 : null,
                      overflow: widget.compact ? TextOverflow.ellipsis : null,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        fontSize: widget.compact ? 11 : 13,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Semantics(
          button: true,
          label: context.ym('Open Up next'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: openQueue,
            onVerticalDragStart: (_) => _dragDistance = 0,
            onVerticalDragUpdate: (details) => _dragDistance += details.delta.dy,
            onVerticalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (_dragDistance < -24 || (_dragDistance <= 0 && velocity < -350)) openQueue();
            },
            child: SizedBox(
              width: 144,
              height: widget.compact ? 18 : 25,
              child: Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: YtmColors.textSecondary.withValues(alpha: .7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> showQueueSheet(BuildContext context, {int initialTab = 0}) {
  final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: landscape,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * (landscape ? 0.94 : 0.88),
      child: DefaultTabController(
        length: _tabs.length,
        initialIndex: initialTab,
        child: Column(
          children: [
            TabBar(
              tabs: [for (final t in _tabs) Tab(text: context.ym(t).toUpperCase())],
              indicatorColor: YtmColors.textPrimary,
              labelColor: YtmColors.textPrimary,
              unselectedLabelColor: YtmColors.textSecondary,
              dividerColor: YtmColors.divider,
              labelStyle: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.6),
            ),
            const Expanded(child: TabBarView(children: [_UpNextTab(), LyricsView(), _RelatedTab()])),
          ],
        ),
      ),
    ),
  );
}

class _UpNextTab extends ConsumerWidget {
  const _UpNextTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(queueStateProvider).value ?? const QueueState();
    final handler = ref.read(audioHandlerProvider);
    final theme = Theme.of(context);
    if (q.songs.isEmpty) return EmptyView(icon: Icons.queue_music, title: context.ym('Queue is empty'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Playing from', style: theme.textTheme.bodySmall),
                    Text(q.title ?? 'Queue', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.ym('Shuffle'),
                icon: Icon(Icons.shuffle, color: q.shuffle ? YtmColors.textPrimary : YtmColors.textSecondary),
                onPressed: handler.toggleShuffle,
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: q.songs.length,
            onReorderItem: (from, to) => handler.moveInQueue(from, to),
            itemBuilder: (context, i) {
              final song = q.songs[i];
              final current = i == q.index;
              return Dismissible(
                key: ValueKey('${song.videoId}-$i'),
                direction: current ? DismissDirection.none : DismissDirection.endToStart,
                onDismissed: (_) => handler.removeFromQueue(i),
                background: Container(
                  color: YtmColors.brandRed,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: const Icon(Icons.delete_outline),
                ),
                child: Material(
                  color: current ? const Color(0x1AFFFFFF) : Colors.transparent,
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 16, right: 4),
                    leading: Stack(
                      alignment: Alignment.center,
                      children: [
                        YtImage(thumbnails: song.thumbnails, size: 48),
                        if (current)
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                            child: const Icon(Icons.graphic_eq),
                          ),
                      ],
                    ),
                    title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(song.artistNames, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => handler.skipToQueueItem(i),
                    onLongPress: () => showItemMenu(context, ref, song),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle)),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RelatedTab extends ConsumerWidget {
  const _RelatedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song = ref.watch(currentSongProvider);
    if (song == null) return const SizedBox.shrink();
    final related = ref.watch(relatedProvider(song.videoId));
    return switch (related) {
      AsyncData(:final value) when value.isEmpty => EmptyView(
        icon: Icons.explore_outlined,
        title: context.ym('Nothing related'),
      ),
      AsyncData(:final value) => ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [for (final s in value) SectionView(section: s)],
      ),
      AsyncError(:final error) => ErrorView(error: error, onRetry: () => ref.invalidate(relatedProvider(song.videoId))),
      _ => const LoadingView(),
    };
  }
}
