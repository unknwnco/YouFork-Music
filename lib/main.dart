import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/db/app_database.dart';
import 'data/error_log.dart';
import 'data/stream_resolver.dart';
import 'innertube/innertube.dart';
import 'features/update/update_sheet.dart';
import 'player/audio_handler.dart';
import 'player/lock_screen.dart';
import 'providers.dart';
import 'ui/router.dart';
import 'ui/theme/ytm_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Uncaught errors also go to the hidden Error log page (Settings → About: tap the version 3 times).
  final flutterOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    errorLog.add('flutter', details.exceptionAsString(), stack: details.stack);
    flutterOnError?.call(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    errorLog.add('uncaught', error, stack: stack);
    return false;
  };

  final prefs = await SharedPreferences.getInstance();
  final innerTube = InnerTube(visitorData: prefs.getString('visitorData'));
  final resolver = StreamResolver();
  final audioHandler = await AudioService.init<YouPipeAudioHandler>(
    builder: () => YouPipeAudioHandler(resolver),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.unknwnco.youforkmusic.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationIcon: 'drawable/youfork_music_mark',
      androidStopForegroundOnPause: false,
      androidResumeOnClick: false,
      androidBrowsableRootExtras: {
        AndroidContentStyle.supportedKey: true,
        AndroidContentStyle.browsableHintKey: AndroidContentStyle.listItemHintValue,
        AndroidContentStyle.playableHintKey: AndroidContentStyle.listItemHintValue,
      },
    ),
  );

  // Keep the anonymous session stable across launches.
  innerTube.ensureVisitorData().then((v) {
    if (v != null) prefs.setString('visitorData', v);
  }, onError: (_) {});

  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        innerTubeProvider.overrideWithValue(innerTube),
        streamResolverProvider.overrideWithValue(resolver),
        audioHandlerProvider.overrideWithValue(audioHandler),
        databaseProvider.overrideWithValue(AppDatabase()),
      ],
      child: const YouPipeApp(),
    ),
  );
}

class YouPipeApp extends ConsumerStatefulWidget {
  const YouPipeApp({super.key});

  @override
  ConsumerState<YouPipeApp> createState() => _YouPipeAppState();
}

class _YouPipeAppState extends ConsumerState<YouPipeApp> with WidgetsBindingObserver {
  final _router = buildRouter();
  DateTime? _lastUpdateCheck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(downloadManagerProvider).resumePending();
    _syncLockScreenPermission();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVersion());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _syncLockScreenPermission();
    if (ref.read(updateProvider) is UpdateIdle) _checkVersion();
  }

  void _checkVersion() {
    if (!mounted) return;
    final now = DateTime.now();
    final last = _lastUpdateCheck;
    if (last != null && now.difference(last) < const Duration(minutes: 15)) return;
    _lastUpdateCheck = now;
    unawaited(ref.read(updateProvider.notifier).checkRequired());
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (locales != null) ref.read(settingsProvider.notifier).updateDeviceLocales(locales);
  }

  /// Turns "Lock screen player" off when "Display over other apps" is missing. Auto Backup brings the
  /// setting back after a reinstall but not the grant, and the user can revoke it at any time.
  Future<void> _syncLockScreenPermission() async {
    if (!ref.read(settingsProvider).lockScreenPlayer) return;
    try {
      if (await LockScreenPlayer.canShow() || !mounted) return;
      final settings = ref.read(settingsProvider);
      if (settings.lockScreenPlayer) {
        await ref.read(settingsProvider.notifier).update(settings.copyWith(lockScreenPlayer: false));
      }
    } catch (e, st) {
      errorLog.add('lockscreen', e, stack: st);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Applies saved region/language/quality to the services on startup.
    final settings = ref.watch(settingsProvider);
    ref.listen(updateProvider, (previous, current) {
      if (current is UpdateAvailable && previous is! UpdateDownloading && previous is! UpdateInstalling) {
        unawaited(ref.read(audioHandlerProvider).stop());
      }
    });
    final update = ref.watch(updateProvider);
    ref.watch(audioEffectsProvider);
    ref.watch(downloadManagerProvider);
    ref.watch(autoBrowserProvider);
    ref.watch(lockScreenLikeProvider);
    ref.watch(castControllerProvider);
    ref.watch(videoOutputProvider);
    return MaterialApp.router(
      title: 'YouFork Music',
      locale: Locale(settings.hl),
      supportedLocales: const [Locale('en'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: buildYtmTheme(),
      darkTheme: buildYtmTheme(),
      themeMode: ThemeMode.dark,
      routerConfig: _router,
      builder: (context, child) {
        final blocked = update is! UpdateIdle;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: blocked,
              child: ExcludeFocus(excluding: blocked, child: child!),
            ),
            if (blocked) const RequiredUpdateScreen(),
          ],
        );
      },
    );
  }
}
