import 'models.dart';

/// Picks a video only when the track title and an artist match.
SongItem? pickMusicVideo(SongItem song, List<SongItem> candidates, {bool officialOnly = false}) {
  final title = _norm(_stripLabels(song.title).title);
  if (title.isEmpty) return null;

  final artists = {for (final artist in song.artists) _artistName(artist.name)}..remove('');
  final artistIds = song.artists.map((artist) => artist.id).nonNulls.toSet();
  if (artists.isEmpty && artistIds.isEmpty) return null;

  // Soundtrack credits can accompany an alternate title, as with Waka Waka (This Time for Africa).
  final sourceTitle = _norm(song.title);
  final alternate = _officialSongCredit.hasMatch(sourceTitle) && !_alternateRecording.hasMatch(sourceTitle)
      ? _norm(song.title.split(_openingBracket).first)
      : null;
  SongItem? best;
  var bestScore = 0;
  for (final video in candidates) {
    if (!video.isVideo || !_compatibleDuration(song.duration, video.duration)) continue;

    final release = _stripLabels(video.title);
    final cleaned = release.title;
    final separator = _creditSeparator.firstMatch(cleaned);
    final credits = separator == null ? '' : cleaned.substring(0, separator.start);
    final creditedArtist =
        artists.contains(_artistName(credits)) || credits.split(_creditJoin).map(_artistName).any(artists.contains);
    final fullTitle = _norm(cleaned);
    var videoTitle = fullTitle == title || !creditedArtist ? fullTitle : _norm(cleaned.substring(separator!.end));
    var lyric = release.lyric;
    if (videoTitle != title && videoTitle != alternate && _trailingLyric.hasMatch(videoTitle)) {
      videoTitle = videoTitle.replaceFirst(_trailingLyric, '');
      lyric = true;
    }
    if (videoTitle != title && videoTitle != alternate) continue;

    final sameId = video.artists.map((artist) => artist.id).nonNulls.any(artistIds.contains);
    final sameName = video.artists.any((artist) => artists.contains(_artistName(artist.name)));
    if (!sameId && !sameName && !creditedArtist) continue;

    // An artist's lyric upload is still a fallback. A title claiming to be official is not proof.
    final sameArtistName = video.artists.any(
      (videoArtist) => song.artists.any(
        (artist) =>
            _artistName(artist.name).isNotEmpty &&
            _artistName(artist.name) == _artistName(videoArtist.name) &&
            (artist.id == null || videoArtist.id == null || artist.id == videoArtist.id),
      ),
    );
    final priority = switch ((lyric, video.isOfficialMusicVideo, sameId, sameArtistName)) {
      (true, _, _, _) => 1,
      (false, true, _, _) => 4,
      (false, false, true, _) => 3,
      (false, false, false, true) => 2,
      _ => 0,
    };
    if (priority == 0 || (officialOnly && priority < 3)) continue;
    final score = priority * 8 + (videoTitle == title ? 4 : 0) + (sameId ? 2 : (sameName ? 1 : 0));
    if (score > bestScore) {
      best = video;
      bestScore = score;
    }
  }
  return best;
}

final _openingBracket = RegExp(r'[\[(]');
final _bracketedLabel = RegExp(r'\(([^()\[\]]*)\)|\[([^\[\]()]+)\]');
final _creditSeparator = RegExp(r'\s+[-–—|]\s+|[–—]');
final _creditJoin = RegExp(r'\s+(?:x|and|feat\.?|ft\.?|with|y)\s+|\s*[,/&+]\s*', caseSensitive: false);
final _officialSongCredit = RegExp(r'\b(?:the )?official\b.+\bsong\b');
final _alternateRecording = RegExp(
  r'\b(?:live|en vivo|en directo|remix|acoustic|ac[uú]stic[oa]|part|parte|versi[oó]n'
  r'|cover|instrumental|karaoke|sped up|slowed)\b',
);
final _videoLabels = RegExp(
  r'^(?:(?:official )?(?:music video|video|mv|visuali[sz]er|audio)'
  r'|video (?:musical )?oficial|tm|hd|uhd|4k|1080p)'
  r'(?: (?:hd|4k|uhd|1080p))?$',
);
final _lyricLabel = RegExp(
  r'^(?:(?:official )?(?:lyrics?(?: video)?|video lyrics?)|video letra|letra(?: en espa[nñ]ol| lyrics)?'
  r'|lyrics letra|(?:sub|subtitulado) (?:en |al )?espa[nñ]ol(?: mv)?)(?: (?:hd|4k|uhd|1080p))?$',
);
final _trailingLyric = RegExp(r' (?:official )?(?:lyrics?(?: video)?|letra(?: en espa[nñ]ol)?)$');
final _creditLabel = RegExp(r'^(?:feat|ft|featuring|con|from) .+$');
final _trailingFeature = RegExp(r'\s+(?:feat\.?|ft\.?)\s+([^()\[\]]+)$', caseSensitive: false);

/// Drop release labels and credits, keeping title qualifiers such as Live, Remix and Part 2.
({String title, bool lyric}) _stripLabels(String title) {
  var text = title;
  var lyric = false;
  while (true) {
    final next = text.replaceAllMapped(_bracketedLabel, (match) {
      final label = _norm(match[1] ?? match[2] ?? '');
      final isCredit =
          (_creditLabel.hasMatch(label) || _officialSongCredit.hasMatch(label)) && !_alternateRecording.hasMatch(label);
      final lyricsLabel = _lyricLabel.hasMatch(label);
      lyric |= lyricsLabel;
      return _videoLabels.hasMatch(label) || lyricsLabel || isCredit ? ' ' : match[0]!;
    });
    if (next == text) break;
    text = next;
  }
  final suffix = _creditSeparator.allMatches(text).lastOrNull;
  if (suffix != null) {
    final label = _norm(text.substring(suffix.end));
    final lyricsLabel = _lyricLabel.hasMatch(label);
    lyric |= lyricsLabel;
    if (_videoLabels.hasMatch(label) || lyricsLabel) text = text.substring(0, suffix.start);
  }
  final feature = _trailingFeature.firstMatch(text);
  if (feature != null && !_alternateRecording.hasMatch(_norm(feature[1]!))) {
    text = text.substring(0, feature.start);
  }
  return (title: text, lyric: lyric);
}

bool _compatibleDuration(Duration? song, Duration? video) {
  if (song == null || video == null || song <= Duration.zero || video <= Duration.zero) return true;
  final tolerance = (song.inSeconds * 0.18).clamp(15, 45);
  return (song - video).inSeconds.abs() <= tolerance;
}

String _artistName(String name) => _norm(name).replaceFirst(RegExp(r' topic$'), '');

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
