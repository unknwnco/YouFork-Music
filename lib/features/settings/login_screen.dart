import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../ui/language.dart';

import '../../data/account.dart';
import '../../ui/theme/ytm_theme.dart';

/// Google's own sign-in page, landing on YouTube Music. The user types their credentials into
/// Google's page; the app only reads the resulting session cookie.
const _loginUrl =
    'https://accounts.google.com/ServiceLogin?ltmpl=music&service=youtube&uilel=3&passive=true'
    '&continue=https%3A%2F%2Fwww.youtube.com%2Fsignin%3Faction_handle_signin%3Dtrue%26app%3Ddesktop%26hl%3Den'
    '%26next%3Dhttps%253A%252F%252Fmusic.youtube.com%252F&hl=en';

Future<bool?> showSignInSheet(BuildContext context) => showModalBottomSheet<bool>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  isScrollControlled: true,
  enableDrag: false,
  showDragHandle: false,
  clipBehavior: Clip.antiAlias,
  builder: (_) => const _SignInSheet(),
);

class _SignInSheet extends ConsumerStatefulWidget {
  const _SignInSheet();

  @override
  ConsumerState<_SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends ConsumerState<_SignInSheet> {
  late final WebViewController _controller;
  Uri _page = Uri.parse(_loginUrl);
  int _progress = 0;
  bool _finishing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _page = Uri.tryParse(url) ?? _page;
              _progress = 0;
              _failed = false;
            });
          },
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) setState(() => _failed = true);
          },
          onPageFinished: _onPageFinished,
        ),
      )
      ..loadRequest(_page);
  }

  Future<void> _onPageFinished(String url) async {
    final page = Uri.tryParse(url);
    if (!mounted || _finishing || page?.scheme != 'https') return;
    if (page?.host != 'music.youtube.com') return;

    _finishing = true;
    try {
      final ok = await ref.read(authProvider.notifier).completeSignIn();
      if (mounted && ok && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      _finishing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: keyboard == 0 ? 0.9 : 1,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                title: Text(context.ym('Sign in')),
                subtitle: Text(
                  _page.scheme == 'https' ? _page.host : _page.scheme,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ),
              if (!_failed && _progress < 100)
                LinearProgressIndicator(value: _progress / 100, minHeight: 2, color: YtmColors.brandRed)
              else
                const Divider(height: 2),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WebViewWidget(controller: _controller),
                    if (_failed)
                      Material(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.cloud_off, size: 36),
                                const SizedBox(height: 12),
                                Text(context.ym('Could not open sign-in'), textAlign: TextAlign.center),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: () {
                                    setState(() {
                                      _failed = false;
                                      _progress = 0;
                                    });
                                    _controller.reload();
                                  },
                                  child: Text(context.ym('Retry')),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
