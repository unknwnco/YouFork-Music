import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youpipe_music/features/player/player_screen.dart';
import 'package:youpipe_music/innertube/models.dart';
import 'package:youpipe_music/player/audio_handler.dart';
import 'package:youpipe_music/player/cast.dart';
import 'package:youpipe_music/player/video_output.dart';
import 'package:youpipe_music/data/stream_resolver.dart';
import 'package:youpipe_music/providers.dart';
import 'package:youpipe_music/ui/theme/ytm_theme.dart';
import 'package:youpipe_music/ui/widgets/thumbnail.dart';

const _song = SongItem(
  videoId: 'song',
  title: 'Canción de prueba',
  artists: [ArtistRef(name: 'Artista')],
  duration: Duration(minutes: 3),
);

class _Handler implements YouPipeAudioHandler {
  @override
  final videoPreparing = ValueNotifier(false);

  @override
  Duration get duration => const Duration(minutes: 3);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openPlayer(WidgetTester tester, {bool video = false}) async {
  final handler = _Handler();
  addTearDown(handler.videoPreparing.dispose);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final output = VideoOutput(
    findVideo: (_) async => null,
    resolve: (_, _) async => throw StateError('Unexpected video extraction'),
    quality: () => VideoQuality.auto,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        audioHandlerProvider.overrideWithValue(handler),
        musicVideoProvider.overrideWith((ref, id) async => 'video'),
        videoModeProvider.overrideWithValue(video),
        videoOutputProvider.overrideWithValue(output),
        videoUnavailableProvider.overrideWithValue(const {}),
        castStatusProvider.overrideWithValue(const CastStatus()),
        positionProvider.overrideWith((ref) => Stream.value(const Duration(seconds: 12))),
        queueStateProvider.overrideWith((ref) => Stream.value(const QueueState())),
        playbackStateProvider.overrideWith((ref) => Stream.value(PlaybackState())),
        isLikedProvider.overrideWith((ref, id) => Stream.value(false)),
      ],
      child: MaterialApp(
        theme: buildYtmTheme(),
        home: Scaffold(
          body: PlayerScreen(song: _song, onCollapse: () {}),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('rotating lays out the cover and controls side by side without clipping', (tester) async {
    await tester.binding.setSurfaceSize(const Size(432, 900));
    await _openPlayer(tester);
    final cover = find.byType(YtImage);
    final play = find.byIcon(Icons.play_arrow);
    final queue = find.text('UP NEXT');
    expect(tester.getRect(cover).bottom, lessThan(tester.getRect(play).top));

    for (final size in [const Size(900, 432), const Size(600, 320)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(cover).right, lessThan(tester.getRect(play).left));
      expect(tester.getRect(play).bottom, lessThan(tester.getRect(queue).top));
      expect(play.hitTestable(), findsOneWidget);
      expect(queue.hitTestable(), findsOneWidget);
      expect(tester.getRect(queue).bottom, lessThan(size.height));
    }

    await tester.binding.setSurfaceSize(const Size(432, 900));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(cover).bottom, lessThan(tester.getRect(play).top));
  });

  testWidgets('landscape video stays in its column while the player is loading', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 320));
    await _openPlayer(tester, video: true);
    final loading = find.byType(CircularProgressIndicator);
    final controls = find.byIcon(Icons.play_arrow);
    expect(tester.takeException(), isNull);
    expect(tester.getCenter(loading).dx, lessThan(tester.getRect(controls).left));
    expect(find.byType(Slider).hitTestable(), findsOneWidget);
  });
}
