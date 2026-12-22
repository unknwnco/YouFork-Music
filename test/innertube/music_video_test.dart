import 'package:flutter_test/flutter_test.dart';
import 'package:youpipe_music/innertube/innertube.dart';
import 'package:youpipe_music/innertube/music_video.dart';
import 'package:youpipe_music/innertube/parsers/items.dart';

SongItem song(
  String id,
  String title,
  List<String> artists, {
  bool video = false,
  bool official = false,
  int? seconds,
  String? artistId,
}) => SongItem(
  videoId: id,
  title: title,
  artists: [for (final a in artists) ArtistRef(name: a, id: artistId)],
  isVideo: video,
  isOfficialMusicVideo: official,
  duration: seconds == null ? null : Duration(seconds: seconds),
);

class _VideoSearch extends InnerTube {
  _VideoSearch(this.first, {this.focused});

  final List<SongItem> first;
  final List<SongItem>? focused;
  final queries = <String>[];

  @override
  Future<SearchPage> search(String query, {SearchFilter? filter}) async {
    expect(filter, SearchFilter.videos);
    queries.add(query);
    if (queries.length == 1) return SearchPage(items: first);
    if (focused == null) throw InnerTubeException('Offline');
    return SearchPage(items: focused!);
  }
}

void main() {
  final zoo = song('atv', 'Zoo (From "Zootropolis 2")', ['Disney', 'Shakira']);

  test('matches the soundtracked song to its official video', () {
    final pick = pickMusicVideo(zoo, [
      song('lyric', 'Zoo lyrics fan edit', ['Some Channel'], video: true),
      song('omv', 'Shakira - Zoo (Official Video)', ['Shakira'], video: true),
      song('live', 'Zoo (Live)', ['Shakira'], video: true),
    ]);
    expect(pick?.videoId, 'omv');
  });

  test('accepts the artist named in the video title', () {
    final pick = pickMusicVideo(song('a', 'Touch', ['KATSEYE']), [
      song('v', 'KATSEYE - Touch', ['HYBE LABELS'], video: true, official: true),
    ]);
    expect(pick?.videoId, 'v');
  });

  test('strips nested brackets from the song title', () {
    final waka = song(
      'atv',
      'Waka Waka (This Time for Africa) [The Official 2010 FIFA World Cup (TM) Song] (feat. Freshlyground)',
      ['Shakira'],
    );
    expect(
      pickMusicVideo(waka, [
        song('omv', 'Waka Waka', ['Shakira'], video: true),
      ])?.videoId,
      'omv',
    );
  });

  test('ignores songs and unrelated videos', () {
    expect(
      pickMusicVideo(zoo, [
        song('s', 'Zoo', ['Shakira']),
        song('x', 'Waka Waka', ['Shakira'], video: true),
      ]),
      isNull,
    );
  });

  test('rejects a longer or similar title even for the same artist', () {
    final track = song('atv', 'Touch', ['KATSEYE']);
    final wrong = [
      song('substring', 'Touchdown (Official Video)', ['KATSEYE'], video: true),
      song('longer', 'One More Touch (Official Video)', ['KATSEYE'], video: true),
    ];
    expect(pickMusicVideo(track, wrong), isNull);
    expect(
      pickMusicVideo(track, [
        ...wrong,
        song('right', 'KATSEYE — Touch [Official MV]', ['KATSEYE'], video: true),
      ])?.videoId,
      'right',
    );
  });

  test('requires a matching artist or an explicit artist credit', () {
    expect(
      pickMusicVideo(song('atv', 'Mi canción', ['Sol']), [
        song('otherArtist', 'Solamente - Mi canción (Video Oficial)', ['Solamente'], video: true),
        song('wrongTitle', 'Mi canción para Sol', ['Sol'], video: true),
      ]),
      isNull,
    );
    expect(
      pickMusicVideo(song('unknown', 'Mi canción', []), [
        song('v', 'Mi canción', ['Sol'], video: true),
      ]),
      isNull,
    );
  });

  test('keeps alternate recordings distinct and rejects incompatible durations', () {
    final track = song('atv', 'Mi canción', ['Sol'], seconds: 200);
    final alternatives = [
      song('part2', 'Mi canción (Parte 2)', ['Sol'], video: true, seconds: 200),
      song('live', 'Mi canción [En vivo]', ['Sol'], video: true, seconds: 200),
      song('liveFeature', 'Sol - Mi canción ft. Luna (En vivo)', ['Sol'], video: true, seconds: 200),
      song('coverFeature', 'Sol - Mi canción ft. Luna - Cover', ['Sol'], video: true, seconds: 200),
      song('remix', 'Mi canción (Remix)', ['Sol'], video: true, seconds: 200),
      song('tooShort', 'Mi canción', ['Sol'], video: true, seconds: 100),
    ];
    expect(pickMusicVideo(track, alternatives), isNull);
    expect(
      pickMusicVideo(song('live', 'Mi canción (En vivo)', ['Sol']), [
        song('studio', 'Mi canción (Video oficial)', ['Sol'], video: true),
      ]),
      isNull,
    );
  });

  test('prefers the official video over an earlier lyric video for the same recording', () {
    expect(
      pickMusicVideo(song('atv', 'Mi canción (con Luna)', ['Sol', 'Luna'], seconds: 200), [
        song('lyrics', 'Mi canción (Letra / Lyrics)', ['Sol'], video: true, seconds: 200),
        song('official', 'Sol x Luna - Mi canción ft. Luna (Video Oficial)', ['Sol'], video: true, seconds: 215),
      ])?.videoId,
      'official',
    );
  });

  test('the artist channel beats fan uploads that claim to be official', () {
    final track = song('track', 'Diamante', ['Artista'], seconds: 200, artistId: 'UCArtist');
    final fan = song('fan', 'Artista - Diamante (Official Video)', ['Artista'], video: true, artistId: 'UCFan');
    final lyric = song('lyric', 'Diamante (Official Lyric Video)', ['Artista'], video: true, artistId: 'UCArtist');
    final clip = song('clip', 'Diamante', ['Artista'], video: true, artistId: 'UCArtist');
    expect(pickMusicVideo(track, [fan, lyric, clip])?.videoId, 'clip');
    expect(pickMusicVideo(track, [fan, lyric])?.videoId, 'lyric');
    expect(pickMusicVideo(track, [fan, lyric], officialOnly: true), isNull);
  });

  test('keeps a compatible subtitled version as a fallback for STORM II', () {
    final track = song('track', 'STORM II', ['GENER8ION', 'Yung Lean'], seconds: 174);
    final combined = song('both', 'STORM I & II', ['GENER8ION'], video: true, official: true, seconds: 455);
    final subtitles = song(
      'subs',
      'GENER8ION & Yung Lean - STORM II (sub español + MV)',
      ['Fan channel'],
      video: true,
      seconds: 184,
    );
    expect(pickMusicVideo(track, [combined, subtitles])?.videoId, 'subs');
    expect(pickMusicVideo(track, [combined, subtitles], officialOnly: true), isNull);
  });

  test('searches again for the official video before choosing lyrics', () async {
    final track = song('song', 'Touch', ['KATSEYE']);
    final lyric = song('lyric', 'KATSEYE - Touch (Lyrics)', ['Fan channel'], video: true);
    final official = song('clip', 'KATSEYE - Touch', ['HYBE LABELS'], video: true, official: true);
    final found = _VideoSearch([lyric], focused: [official]);
    expect(await found.musicVideoFor(track), 'clip');
    expect(found.queries, ['Touch KATSEYE', 'Touch KATSEYE official music video']);

    final firstPage = _VideoSearch([lyric, official]);
    expect(await firstPage.musicVideoFor(track), 'clip');
    expect(firstPage.queries, ['Touch KATSEYE']);

    final noOfficial = _VideoSearch([lyric]);
    expect(await noOfficial.musicVideoFor(track), 'lyric');
    expect(noOfficial.queries.length, 2);
  });

  test('preserves the official classification from the video play endpoint', () {
    final item = itemFromParts(
      endpoint: {
        'watchEndpoint': {'videoId': 'video'},
      },
      playEndpoint: {
        'watchEndpoint': {
          'videoId': 'video',
          'watchEndpointMusicSupportedConfigs': {
            'watchEndpointMusicConfig': {'musicVideoType': 'MUSIC_VIDEO_TYPE_OMV'},
          },
        },
      },
      title: 'Touch',
      sub: parseSubtitle(const []),
      thumbnails: const [],
      explicit: false,
      videoId: 'video',
    ) as SongItem;
    expect(item.isVideo, isTrue);
    expect(item.copyWith().isOfficialMusicVideo, isTrue);
  });
}
