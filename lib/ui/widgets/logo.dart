import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../language.dart';

import '../../data/account.dart';
import '../navigation.dart';
import 'cast_button.dart';
import 'thumbnail.dart';
import '../theme/ytm_theme.dart';

/// YouFork Music badge and wordmark.
class YouPipeWordmark extends StatelessWidget {
  const YouPipeWordmark({super.key, this.height = 26});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/branding/youfork_music.svg',
          height: height,
          width: height,
          colorFilter: const ColorFilter.mode(YtmColors.textPrimary, BlendMode.srcIn),
        ),
        const SizedBox(width: 6),
        Text(
          'YouFork Music',
          style: TextStyle(
            fontSize: height * 0.78,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: YtmColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// Cast, search and settings buttons shown on the top bar of every tab.
class TopBarActions extends ConsumerWidget {
  const TopBarActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider).value;
    final photos = auth?.account?.photos ?? const [];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CastButton(),
        IconButton(
          icon: const Icon(Icons.search),
          tooltip: context.ym('Search'),
          onPressed: () => openSearch(context, ref),
        ),
        IconButton(
          tooltip: context.ym('Settings'),
          onPressed: () => openSettings(context, ref),
          icon: photos.isNotEmpty
              ? YtImage(thumbnails: photos, size: 28, circle: true)
              : const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFF5E35B1),
                  child: Icon(Icons.person, size: 18, color: Colors.white),
                ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}
