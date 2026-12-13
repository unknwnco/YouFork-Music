import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../innertube/auth.dart';
import '../innertube/innertube.dart';
import '../providers.dart';

@immutable
class AuthState {
  const AuthState({this.signedIn = false, this.account});

  final bool signedIn;
  final AccountInfo? account;
}

const _cookieKey = 'ytm_cookie';
const _cookies = MethodChannel('youpipe/cookies');

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) => const FlutterSecureStorage());

/// Google sign-in state. The session cookie lives in encrypted storage and is handed to InnerTube.
final authProvider = AsyncNotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends AsyncNotifier<AuthState> {
  InnerTube get _yt => ref.read(innerTubeProvider);
  FlutterSecureStorage get _storage => ref.read(secureStorageProvider);

  @override
  Future<AuthState> build() async {
    final saved = await _storage.read(key: _cookieKey);
    if (saved != null && saved.startsWith('{')) {
      try {
        final session = jsonDecode(saved) as Map<String, dynamic>;
        _yt.cookie = session['cookie'] as String?;
        _yt.channelSession = (session['index'] as int? ?? 0, session['pageId'] as String?);
      } on FormatException {
        _yt.cookie = null;
      }
    } else {
      _yt.cookie = saved;
      _yt.channelSession = (0, null);
    }
    if (!_yt.signedIn) return const AuthState();
    try {
      return AuthState(signedIn: true, account: await _readActiveAccount());
    } catch (e) {
      // Offline or YouTube hiccup: stay signed in, show the account later.
      debugPrint('YouPipe: account info failed: $e');
      return const AuthState(signedIn: true);
    }
  }

  /// Reads the WebView cookie jar after the login page lands on music.youtube.com.
  /// Returns false if the session isn't signed in yet.
  Future<bool> completeSignIn() async {
    final cookie = await _cookies.invokeMethod<String>('get', {'url': 'https://music.youtube.com'});
    if (cookie == null || !isSignedInCookie(cookie)) return false;
    await _storage.write(key: _cookieKey, value: cookie);
    _yt.cookie = cookie;
    _yt.channelSession = (0, null);
    final account = await _yt.accountInfo().catchError((Object _) => null);
    state = AsyncData(AuthState(signedIn: true, account: account));
    return true;
  }

  Future<List<AccountChannel>> availableChannels() => _yt.accountChannels();

  Future<AccountInfo?> _readActiveAccount({(String, int, String?)? session, AccountChannel? expected}) async {
    final account = await _yt.accountInfo(accountOverride: session).catchError((Object _) => null);
    if (account != null && (expected == null || expected.matches(account))) return account;
    final channels = await _yt.accountChannels(accountOverride: session);
    final selected = channels.where((channel) => channel.selected).toList();
    if (selected.length != 1) return null;
    final channel = selected.single;
    if (expected != null && !expected.matches(channel.profile)) return null;
    return channel.profile;
  }

  Future<bool> switchChannel(AccountChannel target) async {
    final cookie = _yt.cookie;
    if (cookie == null || !isSignedInCookie(cookie)) return false;
    final index = target.accountIndex ?? _yt.channelSession.$1;
    final pageId = target.pageId;
    final original = (cookie, index, pageId);
    final activated = await _activateYouTubeChannel(target, index);
    var session = activated ?? original;
    var account = await _readActiveAccount(session: session, expected: target);
    if (account == null && activated != null && activated.$3 != pageId) {
      session = (activated.$1, activated.$2, pageId);
      account = await _readActiveAccount(session: session, expected: target);
    }
    if (account == null) return false;
    await _storage.write(
      key: _cookieKey,
      value: jsonEncode({'cookie': session.$1, 'index': session.$2, 'pageId': session.$3}),
    );
    _yt.cookie = session.$1;
    _yt.channelSession = (session.$2, session.$3);
    _yt.visitorData = null;
    state = AsyncData(AuthState(signedIn: true, account: account));
    ref.invalidate(homeProvider);
    ref.invalidate(exploreProvider);
    ref.invalidate(accountLibraryProvider);
    return true;
  }

  Future<(String, int, String?)?> _activateYouTubeChannel(AccountChannel target, int index) async {
    final url =
        target.switchUrl ??
        Uri.https('www.youtube.com', '/signin', {
          'action_handle_signin': 'true',
          'feature': 'channel_switcher',
          'authuser': index.toString(),
          'next': '/',
          'pageid': ?target.pageId,
        });
    final completion = Completer<(String, int, String?)?>();
    final web = WebViewController();
    bool trusted(Uri? uri) =>
        uri?.scheme == 'https' &&
        (uri?.host == 'www.youtube.com' || uri?.host == 'm.youtube.com' || uri?.host == 'music.youtube.com');
    await web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) {
          if (trusted(Uri.tryParse(request.url))) return NavigationDecision.navigate;
          if (request.isMainFrame && !completion.isCompleted) completion.complete(null);
          return NavigationDecision.prevent;
        },
        onPageFinished: (address) async {
          final page = Uri.tryParse(address);
          if (completion.isCompleted || !trusted(page) || page!.path == '/signin' || page.path == '/channel_switcher') {
            return;
          }
          try {
            final value = await web.runJavaScriptReturningResult('''
              (() => {
                if (!['https://www.youtube.com', 'https://m.youtube.com', 'https://music.youtube.com'].includes(location.origin)) return null;
                const get = (key) => window.ytcfg?.get?.(key);
                if (get('LOGGED_IN') !== true) return null;
                return JSON.stringify({index: String(get('SESSION_INDEX') ?? ''), id: get('DELEGATED_SESSION_ID') ?? null});
              })()
            ''');
            final decoded = jsonDecode(value.toString());
            final data = decoded is String ? jsonDecode(decoded) : decoded;
            if (data is! Map) return;
            final pageId = data['id']?.toString();
            if (pageId != null && !RegExp(r'^[0-9]+$').hasMatch(pageId)) return;
            final selectedIndex = int.tryParse(data['index'].toString()) ?? index;
            // The activation navigation runs on www, which can update cookies before Music sees them.
            final siteCookie = await _cookies.invokeMethod<String>('get', {'url': 'https://www.youtube.com'});
            final browserCookie = isSignedInCookie(siteCookie)
                ? siteCookie
                : await _cookies.invokeMethod<String>('get', {'url': 'https://music.youtube.com'});
            if (browserCookie != null && isSignedInCookie(browserCookie) && !completion.isCompleted) {
              completion.complete((browserCookie, selectedIndex, pageId));
            }
          } catch (_) {
            // A redirect can replace the document while its metadata is being read.
          }
        },
      ),
    );
    try {
      await web.loadRequest(url);
      return await completion.future.timeout(
        const Duration(seconds: 9),
        onTimeout: () {
          completion.complete(null);
          return null;
        },
      );
    } on PlatformException {
      return null;
    }
  }

  Future<void> signOut() async {
    await _storage.delete(key: _cookieKey);
    _yt.cookie = null;
    _yt.channelSession = (0, null);
    await _cookies.invokeMethod<bool>('clear');
    state = const AsyncData(AuthState());
  }
}

/// Keeps local library changes in sync with the YouTube Music account when signed in.
final accountActionsProvider = Provider<AccountActions>((ref) => AccountActions(ref));

class AccountActions {
  AccountActions(this._ref);

  final Ref _ref;

  bool get _signedIn => _ref.read(innerTubeProvider).signedIn;
  InnerTube get _yt => _ref.read(innerTubeProvider);

  /// Remote calls are best-effort: the local library is the source of truth for the UI.
  Future<void> _remote(Future<void> Function() call) async {
    if (!_signedIn) return;
    try {
      await call();
      _ref.invalidate(accountLibraryProvider);
    } catch (e) {
      debugPrint('YouPipe: account sync failed: $e');
    }
  }

  Future<void> setLiked(SongItem song, bool liked) async {
    await _ref.read(libraryProvider).setLiked(song, liked);
    await _remote(() => liked ? _yt.like(song.videoId) : _yt.removeLike(song.videoId));
  }

  /// YouTube Music's "Save to library" / "Remove from library" for a song (signed in only).
  Future<bool> setInLibrary(SongItem song, bool inLibrary) async {
    final token = inLibrary ? song.libraryAddToken : song.libraryRemoveToken;
    if (!_signedIn || token == null) return false;
    await _yt.feedback([token]);
    _ref.invalidate(accountLibraryProvider);
    return true;
  }

  Future<void> setSaved(YTItem item, bool saved, {String? channelId}) async {
    await _ref.read(libraryProvider).setSaved(item, saved);
    await _remote(() async {
      switch (item) {
        case SongItem():
          await (saved ? _yt.like(item.videoId) : _yt.removeLike(item.videoId));
        case AlbumItem(:final playlistId?):
          await _yt.savePlaylist(playlistId, save: saved);
        case AlbumItem():
          break;
        case PlaylistItem():
          await _yt.savePlaylist(item.id, save: saved);
        case ArtistItem():
          await _yt.subscribe(channelId ?? item.browseId, subscribe: saved);
      }
    });
  }
}

/// The signed-in account's library (empty when signed out).
final accountLibraryProvider = FutureProvider.autoDispose.family<List<YTItem>, LibraryPage>((ref, page) async {
  final auth = await ref.watch(authProvider.future);
  if (!auth.signedIn) return const [];
  final result = await ref.watch(innerTubeProvider).library(page);
  return result.sections
      .expand((s) => s.items)
      // SE = "Episodes for Later": podcasts aren't supported.
      .where((i) => !(i is PlaylistItem && i.id == 'SE'))
      .toList();
});
