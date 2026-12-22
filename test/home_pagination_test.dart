import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youpipe_music/data/account.dart';
import 'package:youpipe_music/features/home/home_screen.dart';
import 'package:youpipe_music/innertube/innertube.dart';
import 'package:youpipe_music/player/cast.dart';
import 'package:youpipe_music/providers.dart';

const _mixes = Section(title: 'Mixes de canciones', items: []);
const _albums = Section(title: 'Álbumes para ti', items: []);
const _relax = HomeChip(title: 'Relax', endpoint: BrowseEndpoint('relax'));

class _GuestAuth extends AuthController {
  @override
  Future<AuthState> build() async => const AuthState();
}

class _Feed extends InnerTube {
  _Feed() : super(visitorData: 'test');

  final continuation = Completer<SectionsPage>();
  int continuationCalls = 0;

  @override
  Future<HomePage> home({BrowseEndpoint? chip}) async => chip == null
      ? const HomePage(chips: [_relax], sections: [_mixes], continuation: 'next')
      : const HomePage(
          chips: [_relax],
          sections: [Section(title: 'Relax', items: [])],
        );

  @override
  Future<SectionsPage> sectionsContinuation(String token) {
    expect(token, 'next');
    continuationCalls++;
    return continuation.future;
  }
}

void main() {
  testWidgets('fills a short Home feed without waiting for a scroll gesture', (tester) async {
    final feed = _Feed();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          innerTubeProvider.overrideWithValue(feed),
          authProvider.overrideWith(_GuestAuth.new),
          castStatusProvider.overrideWithValue(const CastStatus()),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Mixes de canciones'), findsOneWidget);
    expect(feed.continuationCalls, 1);

    feed.continuation.complete(const SectionsPage(sections: [_albums]));
    await tester.pumpAndSettle();
    expect(find.text('Álbumes para ti'), findsOneWidget);
    expect(feed.continuationCalls, 1);
  });

  test('a late Home continuation cannot overwrite a selected mood', () async {
    final feed = _Feed();
    final container = ProviderContainer.test(
      overrides: [innerTubeProvider.overrideWithValue(feed), authProvider.overrideWith(_GuestAuth.new)],
    );
    await container.read(homeProvider.future);
    final controller = container.read(homeProvider.notifier);
    final pending = controller.loadMore();
    await controller.selectChip(_relax);
    await container.read(homeProvider.future);

    feed.continuation.complete(const SectionsPage(sections: [_albums]));
    await pending;
    final sections = container.read(homeProvider).requireValue.value.sections;
    expect(sections.map((section) => section.title), ['Relax']);
  });
}
