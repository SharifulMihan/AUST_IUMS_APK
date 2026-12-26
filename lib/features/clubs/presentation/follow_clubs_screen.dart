import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/club_models.dart';
import 'club_widgets.dart';
import 'clubs_providers.dart';

/// Follow / unfollow AUST clubs (`28-find-clubs`).
class FollowClubsScreen extends ConsumerWidget {
  const FollowClubsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final clubs = ref.watch(clubsListProvider).valueOrNull ?? ClubInfo.defaults;
    final followedIds = ref.watch(followedClubIdsProvider);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        AmraustSpacing.pageSide,
        10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Follow your favourite club',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final club in clubs)
          AmraustRow(
            padding: const EdgeInsets.symmetric(vertical: 10),
            leading: ClubBrandIconTile(club: club),
            title: club.name,
            subtitle: club.fullName,
            trailing: ClubFollowPill(
              following: followedIds.contains(club.id),
              onTap: () => unawaited(
                ref.read(followedClubIdsProvider.notifier).toggle(club.id),
              ),
            ),
          ),
        const SizedBox(height: 18),
        AmraustCard(
          color: semantic.card,
          radius: AmraustRadii.card,
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              AmraustIcon('bell', size: 22, color: semantic.ink),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New posts reach you twice',
                      style: AmraustText.rowTitle(color: semantic.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'On your Home banner, and as a notification.',
                      style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AmraustSpacing.pageSide,
                  10,
                  AmraustSpacing.pageSide,
                  20,
                ),
                child: isLargeTablet
                    ? Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: content,
                        ),
                      )
                    : content,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                10,
                AmraustSpacing.pageSide,
                24,
              ),
              child: Align(
                alignment:
                    isLargeTablet ? Alignment.centerLeft : Alignment.center,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isLargeTablet ? 360 : double.infinity,
                  ),
                  child: AmraustButton(
                    label: 'See their posts',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
