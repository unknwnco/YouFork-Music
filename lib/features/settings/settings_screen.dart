import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/language.dart';

import '../../data/account.dart';
import '../../data/stream_resolver.dart';
import '../../player/lock_screen.dart';
import 'bubble_settings.dart';
import 'account_switch_sheet.dart';
import 'error_log_screen.dart';
import 'login_screen.dart';
import '../../ui/widgets/thumbnail.dart';
import '../../providers.dart';
import '../../ui/theme/ytm_theme.dart';
import '../../ui/widgets/item_menu.dart';

const _regions = {
  'US': 'United States',
  'GB': 'United Kingdom',
  'IN': 'India',
  'IE': 'Ireland',
  'CA': 'Canada',
  'AU': 'Australia',
  'DE': 'Germany',
  'FR': 'France',
  'ES': 'Spain',
  'IT': 'Italy',
  'BR': 'Brazil',
  'MX': 'Mexico',
  'JP': 'Japan',
  'KR': 'South Korea',
  'ID': 'Indonesia',
  'PH': 'Philippines',
  'NG': 'Nigeria',
  'ZA': 'South Africa',
  'AE': 'United Arab Emirates',
  'TR': 'Türkiye',
  'RU': 'Russia',
  'VN': 'Vietnam',
};

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final languages = {
      AppLanguage.system: context.ym('Use device language'),
      AppLanguage.en: 'English',
      AppLanguage.es: 'Español',
    };

    Future<void> pick<T>(String title, Map<T, String> options, T current, void Function(T) onPick) async {
      final value = await showModalBottomSheet<T>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(title, style: Theme.of(sheet).textTheme.titleLarge),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final e in options.entries)
                        ListTile(
                          title: Text(context.ym(e.value)),
                          trailing: e.key == current ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.of(sheet).pop(e.key),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (value != null) onPick(value);
    }

    const audioQualities = {
      AudioQuality.high: 'High',
      AudioQuality.normal: 'Normal',
      AudioQuality.low: 'Low (saves data)',
    };
    const videoQualities = {
      VideoQuality.auto: 'Auto (recommended)',
      VideoQuality.high: 'Higher picture quality',
      VideoQuality.dataSaver: 'Data saver',
    };

    return Scaffold(
      appBar: AppBar(title: Text(context.ym('Settings'))),
      body: ListView(
        children: [
          _Header(context.ym('Account')),
          const _AccountTile(),
          _Header(context.ym('Playback')),
          const BubbleSettings(),
          ListTile(
            leading: const Icon(Icons.high_quality_outlined, color: YtmColors.textPrimary),
            title: Text(context.ym('Audio quality')),
            subtitle: Text(context.ym(audioQualities[s.quality]!)),
            onTap: () => pick(
              context.ym('Audio quality'),
              audioQualities,
              s.quality,
              (v) => controller.update(s.copyWith(quality: v)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.hd_outlined, color: YtmColors.textPrimary),
            title: Text(context.ym('Video quality')),
            subtitle: Text(context.ym(videoQualities[s.videoQuality]!)),
            onTap: () => pick(
              context.ym('Video quality'),
              videoQualities,
              s.videoQuality,
              (v) => controller.update(s.copyWith(videoQuality: v)),
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.content_cut, color: YtmColors.textPrimary),
            title: Text(context.ym('Skip non-music sections')),
            subtitle: Text(context.ym('Skips intros, skits and outros in music videos (SponsorBlock)')),
            value: s.skipNonMusic,
            activeTrackColor: YtmColors.brandRed,
            onChanged: (v) => controller.update(s.copyWith(skipNonMusic: v)),
          ),
          const _LockScreenTile(),
          _Header(context.ym('Content')),
          ListTile(
            leading: const Icon(Icons.public, color: YtmColors.textPrimary),
            title: Text(context.ym('Location')),
            subtitle: Text(context.ym(_regions[s.gl] ?? s.gl)),
            onTap: () => pick(context.ym('Location'), _regions, s.gl, (v) => controller.update(s.copyWith(gl: v))),
          ),
          ListTile(
            leading: const Icon(Icons.translate, color: YtmColors.textPrimary),
            title: Text(context.ym('Language')),
            subtitle: Text(languages[s.language]!),
            onTap: () => pick(context.ym('Language'), languages, s.language, controller.setLanguage),
          ),
          _Header(context.ym('Privacy & storage')),
          SwitchListTile(
            secondary: const Icon(Icons.history, color: YtmColors.textPrimary),
            title: Text(context.ym('Save listening history')),
            value: s.saveHistory,
            activeTrackColor: YtmColors.brandRed,
            onChanged: (v) => controller.update(s.copyWith(saveHistory: v)),
          ),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined, color: YtmColors.textPrimary),
            title: Text(context.ym('Clear listening history')),
            onTap: () async {
              await ref.read(libraryProvider).clearHistory();
              if (context.mounted) showSnack(context, context.ym('History cleared'));
            },
          ),
          ListTile(
            leading: const Icon(Icons.image_not_supported_outlined, color: YtmColors.textPrimary),
            title: Text(context.ym('Clear image cache')),
            onTap: () async {
              await DefaultCacheManager().emptyCache();
              PaintingBinding.instance.imageCache.clear();
              if (context.mounted) showSnack(context, context.ym('Image cache cleared'));
            },
          ),
          _Header(context.ym('About')),
          const _VersionTile(),
        ],
      ),
    );
  }
}

/// The About tile. Tapping it three times opens the hidden Error log page (docs/ui.md).
class _VersionTile extends ConsumerStatefulWidget {
  const _VersionTile();

  @override
  ConsumerState<_VersionTile> createState() => _VersionTileState();
}

class _VersionTileState extends ConsumerState<_VersionTile> {
  final _taps = <DateTime>[];

  void _onTap() {
    final now = DateTime.now();
    _taps
      ..removeWhere((t) => now.difference(t) > const Duration(milliseconds: 1500))
      ..add(now);
    if (_taps.length < 3) return;
    _taps.clear();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ErrorLogScreen()));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: _onTap,
    child: ListTile(
      leading: const Icon(Icons.info_outline, color: YtmColors.textPrimary),
      title: const Text('YouFork Music'),
      subtitle: Text(
        'Version ${ref.watch(appInfoProvider).value?.versionName ?? '…'}\n'
        'Based on YouPipe Music. Streams via NewPipeExtractor.',
      ),
      isThreeLine: true,
    ),
  );
}

/// "Lock screen player" needs "Display over other apps", granted on a system page; the setting is
/// only saved once the user comes back with it granted. The switch never shows on without the grant
/// (the app root also turns the setting off when the grant is gone, see YouPipeApp).
class _LockScreenTile extends ConsumerStatefulWidget {
  const _LockScreenTile();

  @override
  ConsumerState<_LockScreenTile> createState() => _LockScreenTileState();
}

class _LockScreenTileState extends ConsumerState<_LockScreenTile> with WidgetsBindingObserver {
  bool _granted = true;
  bool _awaitingPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final granted = await LockScreenPlayer.canShow();
    if (!mounted) return;
    setState(() => _granted = granted);
    if (_awaitingPermission && granted) {
      final controller = ref.read(settingsProvider.notifier);
      await controller.update(ref.read(settingsProvider).copyWith(lockScreenPlayer: true));
    }
    _awaitingPermission = false;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    return SwitchListTile(
      secondary: const Icon(Icons.screen_lock_portrait_outlined, color: YtmColors.textPrimary),
      title: Text(context.ym('Lock screen player')),
      subtitle: Text(
        context.ym(
          _granted ? 'Full-screen artwork and controls on the lock screen' : 'Needs "Display over other apps"',
        ),
      ),
      value: s.lockScreenPlayer && _granted,
      activeTrackColor: YtmColors.brandRed,
      onChanged: (v) {
        if (!v || _granted) {
          controller.update(s.copyWith(lockScreenPlayer: v));
        } else {
          _awaitingPermission = true;
          LockScreenPlayer.requestPermission();
        }
      },
    );
  }
}

class _AccountTile extends ConsumerWidget {
  const _AccountTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider).value ?? const AuthState();
    if (!auth.signedIn) {
      return ListTile(
        leading: const Icon(Icons.account_circle_outlined, color: YtmColors.textPrimary),
        title: Text(context.ym('Sign in to YouTube Music')),
        subtitle: Text(context.ym('Your library, likes and personalised recommendations')),
        onTap: () async {
          final ok = await showSignInSheet(context);
          if (ok == true && context.mounted) showSnack(context, context.ym('Signed in'));
        },
      );
    }
    final account = auth.account;
    return Column(
      children: [
        ListTile(
          leading: IconButton(
            tooltip: context.ym('Switch account'),
            padding: EdgeInsets.zero,
            onPressed: () => showAccountSwitchSheet(context, account),
            icon: account == null || account.photos.isEmpty
                ? const Icon(Icons.account_circle, color: YtmColors.textPrimary, size: 40)
                : YtImage(thumbnails: account.photos, size: 40, circle: true),
          ),
          title: Text(account?.name ?? 'Signed in'),
          subtitle: Text(account?.email ?? account?.handle ?? 'YouTube Music account'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFCC0029), foregroundColor: Colors.white),
              onPressed: () => showAccountSwitchSheet(context, account),
              child: Text(context.ym('Switch account')),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.logout, color: YtmColors.textPrimary),
          title: Text(context.ym('Sign out')),
          onTap: () async {
            await ref.read(authProvider.notifier).signOut();
            if (context.mounted) showSnack(context, context.ym('Signed out'));
          },
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: YtmColors.brandRed)),
  );
}
