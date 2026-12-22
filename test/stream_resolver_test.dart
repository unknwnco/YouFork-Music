import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youpipe_music/data/stream_resolver.dart';

AudioStreamInfo _stream(int itag, String codec, int kbps) => AudioStreamInfo(
  url: 'https://example.invalid/$itag',
  itag: itag,
  codec: codec,
  mimeType: codec == 'opus' ? 'audio/webm' : 'audio/mp4',
  bitrate: kbps,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final youtube = [
    _stream(140, 'mp4a.40.2', 129),
    _stream(251, 'opus', 135),
    _stream(249, 'opus', 51),
    _stream(250, 'opus', 67),
    _stream(139, 'mp4a.40.5', 48),
  ];

  test('prefers Opus and picks by quality', () {
    expect(StreamResolver.pick(youtube, AudioQuality.high).itag, 251);
    expect(StreamResolver.pick(youtube, AudioQuality.normal).itag, 250);
    expect(StreamResolver.pick(youtube, AudioQuality.low).itag, 249);
  });

  test('falls back to AAC when there is no Opus', () {
    final aac = youtube.where((s) => !s.isOpus).toList();
    expect(StreamResolver.pick(aac, AudioQuality.high).itag, 140);
    expect(StreamResolver.pick(aac, AudioQuality.normal).itag, 139);
    expect(StreamResolver.pick(aac, AudioQuality.low).itag, 139);
  });

  test('normal takes the lowest stream when all are above 100 kbps', () {
    final rich = [_stream(251, 'opus', 160), _stream(774, 'opus', 250)];
    expect(StreamResolver.pick(rich, AudioQuality.normal).itag, 251);
  });

  test('does not reorder the caller list', () {
    final aac = [_stream(140, 'mp4a.40.2', 129), _stream(139, 'mp4a.40.5', 48)];
    StreamResolver.pick(aac, AudioQuality.high);
    expect(aac.first.itag, 140);
  });

  group('video preparation', () {
    const channel = MethodChannel('youpipe/stream_extractor');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final expiry = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
    Map<String, Object> stream(String path) => {
      'url': 'https://example.invalid/$path?expire=$expiry',
      'userAgent': 'test',
      'height': 360,
    };

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('playback joins the warmup and reuses its fresh result', () async {
      var calls = 0;
      final response = Completer<Object>();
      messenger.setMockMethodCallHandler(channel, (_) {
        calls++;
        return response.future;
      });
      final resolver = StreamResolver();
      final warmup = resolver.resolveVideo('video', VideoQuality.dataSaver);
      final playback = resolver.resolveVideo('video', VideoQuality.dataSaver);
      response.complete(stream('ready'));
      expect(await playback, same(await warmup));
      expect(await resolver.resolveVideo('video', VideoQuality.dataSaver), same(await warmup));
      expect(calls, 1);
    });

    test('keeps the muxed fallback when the preferred quality has no HD', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'getVideoManifest') throw PlatformException(code: 'NO_HD');
        return stream('muxed');
      });
      final resolver = StreamResolver();
      final warm = await resolver.resolveVideo('video', VideoQuality.auto);
      expect(await resolver.resolveVideo('video', VideoQuality.auto), same(warm));
      expect(calls, ['getVideoManifest', 'getVideoStream']);
    });

    test('prewarms the HD manifest with the selected quality', () async {
      final mpd = '<MPD><BaseURL>https://example.invalid/hd?expire=$expiry&amp;clen=123</BaseURL></MPD>';
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return {'mpd': mpd, 'userAgent': 'test', 'height': 1080};
      });
      final resolver = StreamResolver();
      final warmed = await resolver.resolveVideo('video', VideoQuality.high);
      expect(await resolver.resolveVideo('video', VideoQuality.high), same(warmed));
      expect(warmed.manifest, mpd);
      expect(warmed.expiresAt, isNotNull);
      expect(calls.single.method, 'getVideoManifest');
      expect(calls.single.arguments['onlyBest'], isTrue);
    });

    test('an invalidated warmup cannot replace a newly resolved stream', () async {
      final old = Completer<Object>();
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (_) async {
        if (calls++ == 0) return old.future;
        return stream('fresh');
      });
      final resolver = StreamResolver();
      final warmup = resolver.resolveVideo('video', VideoQuality.dataSaver);
      resolver.clearCache();
      final fresh = await resolver.resolveVideo('video', VideoQuality.dataSaver);
      old.complete(stream('old'));
      await warmup;
      expect(await resolver.resolveVideo('video', VideoQuality.dataSaver), same(fresh));
      expect(calls, 2);
    });
  });
}
